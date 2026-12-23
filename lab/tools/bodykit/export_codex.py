"""Build the selectable Codex bodies from BodyKit's four-view bake and Hunyuan detail."""
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

import sheet_body as body
from charkit import bake_normals, rasterize_uv, vertex_tangents

PROJECT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(PROJECT / "tools/hunyuan"))
from rig import encode_skin, png_bytes


def export_body(sex):
    folder = Path(body.OUT) / sex
    source = Path(body.SRC) / sex
    meta = json.loads((folder / "mesh.json").read_text())
    if meta["shape_source"] != "Hunyuan3D-2mv":
        raise ValueError(f"Build the {sex} gameplay mesh from its 2mv shape first.")
    with (folder / "mesh.bin").open("rb") as stream:
        positions, normals, uv, joints, weights = [
            np.fromfile(stream, dtype, meta["vertex_count"] * width).reshape(-1, width)
            for dtype, width in [("<f4", 3), ("<f4", 3), ("<f4", 2), ("<i4", 4), ("<f4", 4)]
        ]
        faces = np.fromfile(stream, "<i4").reshape(meta["triangle_count"], 3)

    height = meta["reference_height"]
    views = {name: body.View(source / (name + ".png"), height) for name in ("left", "front")}
    body.landmarks(views["front"], views["left"], height)  # Sets each projection's centre.
    high, high_faces, _ = body.load_shape(source / "shape.glb", views, height)
    marks = meta["landmarks"]
    reference = body.reference_joints(marks, height)
    high_ids, high_weights = body.skin_weights(high, reference, marks, meta["bones"])
    high = body.to_design(high, high_ids, high_weights, body.bone_table(reference, marks), meta["bones"])

    tangents = vertex_tangents(positions, normals, uv, faces)
    bitangents = np.cross(normals, tangents[:, :3]) * tangents[:, 3:4]
    with Image.open(folder / "albedo.png") as image:
        albedo = np.asarray(image.convert("RGB"))
    texel_face, bary = rasterize_uv(uv, faces, albedo.shape[0])
    filled = texel_face >= 0
    indices = faces[texel_face[filled]]
    shares = bary[filled, :, None]
    points = (positions[indices] * shares).sum(axis=1)
    frame = []
    for field in (tangents[:, :3], bitangents, normals):
        direction = (field[indices] * shares).sum(axis=1)
        frame.append(direction / np.maximum(np.linalg.norm(direction, axis=1, keepdims=True), 1e-12))
    detail = bake_normals(points, frame, high, high_faces, lambda _, n: n, samples=900_000)
    normal_map = np.zeros_like(albedo)
    normal_map[filled] = np.rint((detail * 0.5 + 0.5).clip(0, 1) * 255)
    nearest = ndimage.distance_transform_edt(~filled, return_distances=False, return_indices=True)
    maps = dict(uv=uv, normals=normals, tangents=tangents,
                albedo=png_bytes(albedo), normal=png_bytes(normal_map[tuple(nearest)]))
    name = "Codex" + sex.title()
    data = encode_skin(positions, faces, np.zeros(len(faces), dtype=int), [name],
                       joints, weights, None, maps, joint_names=meta["bones"])
    target = PROJECT / "assets/character/codex_bodies" / (sex + ".glb")
    target.parent.mkdir(exist_ok=True)
    temp = target.with_suffix(".glb.part")
    temp.write_bytes(data)
    temp.replace(target)
    print(f"{name}: {len(faces)} triangles, {len(data)} bytes")


if __name__ == "__main__":
    for sex in sys.argv[1:] or ["male", "female"]:
        export_body(sex)
