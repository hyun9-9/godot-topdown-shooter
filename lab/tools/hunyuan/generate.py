"""Run a local Tencent Hunyuan3D checkpoint for one workshop job.

One drawing uses 2mini Turbo (.hunyuan3d/model). A turnaround sheet (front,
left, back, right side by side in one image) uses 2mv Turbo
(.hunyuan3d/model_mv) when `setup.ps1 -MultiView` has installed it.
"""
import argparse
import json
import os
from pathlib import Path
import sys
import time
import traceback
import threading

RUNTIME = Path(__file__).resolve().parents[2] / ".hunyuan3d"
STEPS = 5
GRIDS = [(256, 8000), (192, 4000), (128, 1024)]   # (grid resolution, decoder chunk), finest first.
KEEP_TRIANGLES = 120000
ENGINES = {False: ("model", "Tencent Hunyuan3D-2mini Turbo"), True: ("model_mv", "Tencent Hunyuan3D-2mv Turbo")}
# View sets to try with the multi-view model, largest first, when the GPU runs out of memory.
VIEW_SETS = [("front", "left", "back", "right"), ("front", "left", "back"), ("front", "back"), ("front",)]


def status(job, state, message, **values):
    temporary = job / "status.tmp"
    temporary.write_text(json.dumps(dict(state=state, message=message, **values)), encoding="utf-8")
    os.replace(temporary, job / "status.json")


def load_shape_pipeline(torch, folder):
    from accelerate import init_empty_weights
    from safetensors import safe_open
    import yaml
    from hy3dgen.shapegen.pipelines import Hunyuan3DDiTFlowMatchingPipeline, instantiate_from_config

    config = yaml.safe_load((RUNTIME / folder / "config.yaml").read_text())
    components = {}
    with safe_open(str(RUNTIME / folder / "model.fp16.safetensors"), framework="pt") as checkpoint:
        for name in ("model", "vae", "conditioner"):
            with init_empty_weights():
                module = instantiate_from_config(config[name])
            if name == "vae":
                # The shape checkpoint only contains a decoder. Encoding an existing
                # 3D surface is a separate upstream operation that this app never runs.
                for unused in ("encoder", "pre_kl"):
                    if hasattr(module, unused):
                        delattr(module, unused)
            prefix = name + "."
            state = {key[len(prefix):]: checkpoint.get_tensor(key) for key in checkpoint.keys() if key.startswith(prefix)}
            module.load_state_dict(state, strict=True, assign=True)
            components[name] = module.eval()
    return Hunyuan3DDiTFlowMatchingPipeline(
        **components, scheduler=instantiate_from_config(config["scheduler"]),
        image_processor=instantiate_from_config(config["image_processor"]),
        device="cpu", dtype=torch.float16,
    )


def generate(job):
    from PIL import Image
    import torch
    from foreground import prepare_image, split_sheet

    started = time.monotonic()
    if not torch.cuda.is_available():
        raise RuntimeError("CUDA is unavailable in the workshop environment.")
    with Image.open(job / "front.png") as source:
        views = split_sheet(source)
        images = {name: prepare_image(view) for name, view in views.items()} if views else {"front": prepare_image(source)}
    multi = views is not None and (RUNTIME / "model_mv/model.fp16.safetensors").exists()
    folder, engine = ENGINES[multi]
    note = ""
    if views and not multi:
        note = " Sheet found, but the multi-view model is not installed (setup.ps1 -MultiView); used the front view only."
    gpu = torch.cuda.get_device_name(0)
    status(job, "running", f"Loading {engine.removeprefix('Tencent ')} on {gpu}...")
    os.environ["HF_HUB_OFFLINE"] = "1"
    sys.path.insert(0, str(RUNTIME / "upstream"))
    pipe = load_shape_pipeline(torch, folder)
    # The upstream shape pipeline is a plain class. Give Accelerate the three
    # modules in inference order, keeping only the current one on the GPU.
    from accelerate import cpu_offload_with_hook
    hook = None
    for module in (pipe.conditioner, pipe.model, pipe.vae):
        _, hook = cpu_offload_with_hook(module, torch.device("cuda:0"), prev_module_hook=hook)
    pipe.device = torch.device("cuda")
    if torch.cuda.get_device_capability(0)[0] < 7:
        # Pascal uses the SDPA math path. 518 is DINO's native input size.
        encoder = pipe.conditioner.main_image_encoder
        encoder.transform.transforms[0].size = 518
        encoder.transform.transforms[1].size = (518, 518)
        pipe.image_processor.size = 518

    def progress(step, *_):
        message = f"Generating shape ({step + 1}/{STEPS})..."
        if step + 1 == STEPS:
            message = "Decoding the 3D surface..."
        status(job, "running", message)

    from hy3dgen.shapegen.pipelines import export_to_trimesh
    with torch.inference_mode():
        # The multi-view model takes a dict of views; the single-view model takes one image.
        attempts = [names for names in VIEW_SETS if all(name in images for name in names)] if multi else [("front",)]
        attempts = [names for i, names in enumerate(attempts) if names not in attempts[:i]]
        for names in attempts:
            used = names
            status(job, "running", "Encoding the %s drawing%s..." % (", ".join(names), "s" if len(names) > 1 else ""))
            try:
                latent = pipe(image={name: images[name] for name in names} if multi else images["front"],
                              num_inference_steps=STEPS, guidance_scale=5.0,
                              generator=torch.Generator(device="cuda").manual_seed(42),
                              output_type="latent", enable_pbar=False, callback=progress, callback_steps=1)
                break
            except torch.cuda.OutOfMemoryError as error:
                print("Views", names, "ran out of GPU memory:", error)
                if names == attempts[-1]:
                    raise
                del error
                torch.cuda.empty_cache()
        if len(used) < len(images):
            note += " Used %s of %d views." % (", ".join(used), len(images))
        if not latent.isfinite().all():
            raise ValueError("Non-finite diffusion output on this GPU.")
        # Query the full grid. Sparse, unqueried NaN cells from hierarchical
        # decoding can obscure a valid zero crossing during marching cubes.
        features = pipe.vae(latent / pipe.vae.scale_factor)
        # Finer grids keep pouches, straps and helmet edges for the normal-map
        # bake in rig.py. Fall back to a coarser grid if this GPU runs out of memory.
        mesh = None
        for resolution, chunk in GRIDS:
            try:
                status(job, "running", f"Extracting the 3D surface ({resolution} grid)...")
                grid = pipe.vae.volume_decoder(features, pipe.vae.geo_decoder, bounds=1.01,
                                               octree_resolution=resolution, num_chunks=chunk, enable_pbar=False)
                print("Grid", resolution, "finite/min/max:", grid.isfinite().float().mean().item(), grid.amin().item(), grid.amax().item())
                if not grid.isfinite().all() or grid.amin() >= 0 or grid.amax() <= 0:
                    raise ValueError("The shape decoder did not produce a finite interior and exterior.")
                surface = pipe.vae.surface_extractor(grid.float(), bounds=1.01, mc_level=0.0, octree_resolution=resolution)
                mesh = export_to_trimesh(surface)[0]
                break
            except RuntimeError as error:               # CUDA out of memory is a RuntimeError.
                print("Grid", resolution, "failed:", error)
                if (resolution, chunk) == GRIDS[-1]:
                    raise
                del error
                grid = surface = None
                torch.cuda.empty_cache()
    if mesh is None or len(mesh.faces) < 4:
        raise ValueError("No surface detected. Try a clearer front drawing.")
    original_triangles = len(mesh.faces)
    # Keep the relief here. rig.py reduces the figure to the 10,000-triangle
    # gameplay budget and bakes what it removes into a normal map.
    if original_triangles > KEEP_TRIANGLES:
        mesh = mesh.simplify_quadric_decimation(face_count=KEEP_TRIANGLES)
    mesh.metadata.update(engine=engine, views=list(used), seed=42, steps=STEPS,
                         source_triangles=original_triangles, gpu=gpu)
    temporary = job / "shape.part"
    temporary.write_bytes(mesh.export(file_type="glb", include_normals=True))
    os.replace(temporary, job / "shape.glb")
    status(job, "done", f"Hunyuan mesh ready: {len(mesh.faces):,} triangles from {len(used)} view{'s' if len(used) > 1 else ''}.{note}",
           engine=engine, views=list(used), gpu=gpu, triangles=len(mesh.faces),
           original_triangles=original_triangles, seconds=round(time.monotonic() - started, 2))


def watch_cancel(job, parent_pid):
    import psutil
    # Windows venv's pythonw.exe launches a second Python process. Cancellation
    # targets the working process even during loading or a long CUDA operation.
    while True:
        time.sleep(0.4)
        if (job / "cancel").exists() or not psutil.pid_exists(parent_pid):
            try:
                sys.stderr.close()
                for name in ["front.png", "source.glb", "shape.glb", "shape.part", "worker.log", "status.tmp", "status.json", "cancel"]:
                    (job / name).unlink(missing_ok=True)
                job.rmdir()
            finally:
                os._exit(2)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("job", type=Path)
    parser.add_argument("--rig", action="store_true")
    parser.add_argument("--parent", type=int)
    args = parser.parse_args()
    job_dir = args.job.resolve()
    with (job_dir / "worker.log").open("w", encoding="utf-8", buffering=1) as log:
        sys.stdout = sys.stderr = log
        try:
            if args.parent:
                threading.Thread(target=watch_cancel, args=(job_dir, args.parent), daemon=True).start()
            status(job_dir, "running", "Starting the local shape engine...")
            if args.rig:
                from rig import rig_tactical
                status(job_dir, "running", "Fitting the tactical T-pose to the gameplay skeleton...")
                data, count = rig_tactical(job_dir / "source.glb", job_dir / "front.png")
                (job_dir / "shape.part").write_bytes(data)
                os.replace(job_dir / "shape.part", job_dir / "shape.glb")
                status(job_dir, "done", f"Gameplay rig ready: {count:,} triangles.", triangles=count)
            else:
                generate(job_dir)
        except Exception as error:
            traceback.print_exc()
            status(job_dir, "error", str(error) or type(error).__name__)
            sys.exit(1)
