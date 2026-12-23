"""Bind a tactical T-pose mesh to the same rest pose as the workshop's Scout."""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree
import trimesh

from foreground import front_drawing

PROJECT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(PROJECT / "tools/charkit"))
from charkit import (SKIN_BONES, bake_normals, clean, rasterize_uv, skin_weights, split_parts,
                     vertex_normals, vertex_tangents, where_mask)

TEXTURE_SIZE = 1024   # The drawing is at most 1024 px, so a larger atlas adds no detail.


def encode_skin(vertices, faces, face_ids, parts, joints, weights, colors, maps=None, joint_names=SKIN_BONES):
    # Reuse the authored joint transforms, order, and inverse bind matrices.
    source = (PROJECT / "assets/character/codex_scout/scout.glb").read_bytes()
    size = struct.unpack_from("<I", source, 12)[0]
    template = json.loads(source[20:20 + size])
    skin = template["skins"][0].copy()
    a = template["accessors"][skin["inverseBindMatrices"]]
    offset = 28 + size + template["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
    matrices = np.frombuffer(source, "<f4", count=a["count"] * 16, offset=offset).reshape(-1, 16)
    keep = [i for i, node in enumerate(template["nodes"]) if "mesh" not in node]
    remap = {old: new for new, old in enumerate(keep)}
    nodes = [template["nodes"][i].copy() for i in keep]
    for node in nodes:
        if "children" in node:
            node["children"] = [remap[c] for c in node["children"] if c in remap]
    skin["joints"] = [remap[j] for j in skin["joints"]]
    if "skeleton" in skin:
        skin["skeleton"] = remap[skin["skeleton"]]
    root = remap[template["scenes"][0]["nodes"][0]]
    binary, views, accessors, meshes = bytearray(), [], [], []

    def append(data, dtype, kind, component, bounds=False, normalized=False):
        array = np.ascontiguousarray(data, dtype=dtype)
        binary.extend(bytes(-len(binary) % 4))
        views.append(dict(buffer=0, byteOffset=len(binary), byteLength=array.nbytes))
        binary.extend(array.tobytes())
        acc = dict(bufferView=len(views) - 1, componentType=component, count=len(array), type=kind)
        if bounds:
            acc.update(min=array.min(axis=0).tolist(), max=array.max(axis=0).tolist())
        if normalized:
            acc["normalized"] = True
        accessors.append(acc)
        return len(accessors) - 1

    skin["inverseBindMatrices"] = append(matrices, "<f4", "MAT4", 5126)
    names = [nodes[i]["name"].removeprefix("mixamorig_") for i in skin["joints"]]
    mapped = np.asarray([names.index(k) for k in joint_names])[joints]
    for i, name in enumerate(parts):
        subset = faces[face_ids == i]
        if len(subset) == 0:
            continue
        used, indices = np.unique(subset, return_inverse=True)
        local = indices.reshape(-1, 3)
        mesh = trimesh.Trimesh(vertices[used], local, process=False)
        attributes = {
            "POSITION": append(vertices[used], "<f4", "VEC3", 5126, bounds=True),
            "JOINTS_0": append(mapped[used], "u1", "VEC4", 5121),
            "WEIGHTS_0": append(weights[used], "<f4", "VEC4", 5126),
        }
        if maps:
            # Baked maps use the normals and tangents they were baked against.
            attributes["NORMAL"] = append(maps["normals"][used], "<f4", "VEC3", 5126)
            attributes["TANGENT"] = append(maps["tangents"][used], "<f4", "VEC4", 5126)
            attributes["TEXCOORD_0"] = append(maps["uv"][used], "<f4", "VEC2", 5126)
        else:
            attributes["NORMAL"] = append(mesh.vertex_normals, "<f4", "VEC3", 5126)
            attributes["COLOR_0"] = append(colors[used], "u1", "VEC4", 5121, normalized=True)
        idx = append(local.ravel(), "<u4", "SCALAR", 5125)
        meshes.append(dict(name=name, primitives=[dict(attributes=attributes, indices=idx, material=0)]))
        nodes[root]["children"].append(len(nodes))
        nodes.append(dict(name=name, mesh=len(meshes) - 1, skin=0))
    material = dict(name="Draft", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=0.8))
    extra = {}
    if maps:
        images = []
        for key in ("albedo", "normal"):
            if maps.get(key) is None:
                continue
            binary.extend(bytes(-len(binary) % 4))
            views.append(dict(buffer=0, byteOffset=len(binary), byteLength=len(maps[key])))
            binary.extend(maps[key])
            images.append(dict(name=key, bufferView=len(views) - 1, mimeType="image/png"))
            if key == "albedo":
                material["pbrMetallicRoughness"]["baseColorTexture"] = dict(index=len(images) - 1)
            else:
                material["normalTexture"] = dict(index=len(images) - 1)
        extra = dict(images=images, samplers=[dict(magFilter=9729, minFilter=9987, wrapS=33071, wrapT=33071)],
                     textures=[dict(sampler=0, source=i) for i in range(len(images))])
    binary.extend(bytes(-len(binary) % 4))
    doc = dict(asset=dict(version="2.0", generator="zzz Character Workshop"), scene=0,
               scenes=[dict(nodes=[root])], nodes=nodes, skins=[skin], meshes=meshes,
               materials=[material],
               accessors=accessors, bufferViews=views, buffers=[dict(byteLength=len(binary))], **extra)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (struct.pack("<4s4I", b"glTF", 2, 28 + len(header) + len(binary), len(header), 0x4e4f534a)
            + header + struct.pack("<II", len(binary), 0x004e4942) + binary)


def project_colors(v, tip, front):
    colors = np.full((len(v), 4), [150, 155, 160, 255], dtype=np.uint8)
    if front and front.exists():
        with Image.open(front) as image:
            cut = front_drawing(image)
        cut = cut.crop(cut.getchannel("A").getbbox())
        pixels = np.asarray(cut)
        x = np.rint((v[:, 0] / (2 * tip) + 0.5) * (cut.width - 1)).astype(int).clip(0, cut.width - 1)
        y = np.rint((1 - v[:, 1] / 1.625) * (cut.height - 1)).astype(int).clip(0, cut.height - 1)
        # Extend the drawing to silhouette mismatches without projecting the
        # backdrop onto the skin. Filter details smaller than a typical face.
        mask = pixels[:, :, 3] >= 128
        if mask.any():
            nearest = ndimage.distance_transform_edt(~mask, return_distances=False, return_indices=True)
            extended = pixels[nearest[0], nearest[1], :3].astype(float)
            sigma = max(0.5, cut.width / 150)
            filtered = ndimage.gaussian_filter(extended, (sigma, sigma, 0))
            colors[:, :3] = np.rint(filtered[y, x]).astype(np.uint8)
    srgb = colors[:, :3] / 255.0
    colors[:, :3] = np.rint(np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4) * 255)
    return colors


def png_bytes(array):
    import io
    out = io.BytesIO()
    Image.fromarray(array).save(out, format="PNG", optimize=True)
    return out.getvalue()


def bake_maps(v, faces, drawn, tip, front, detail, to_game_scale):
    """Unwrap the game mesh and bake the drawing (and the source relief) into textures.

    v, faces: the game mesh. drawn: the same vertices in the coordinates of the
    drawing (upright, 1.625 tall, centred). detail: (vertices, faces) of the
    undecimated source in those coordinates, or None. Returns None when xatlas
    is unavailable, so the caller keeps vertex colours.
    """
    try:
        import xatlas
    except ImportError:
        return None
    atlas = xatlas.Atlas()
    atlas.add_mesh(v.astype(np.float32), faces.astype(np.uint32))
    pack = xatlas.PackOptions()
    pack.padding = 3
    pack.resolution = TEXTURE_SIZE
    atlas.generate(pack_options=pack)
    mapping, uv_faces, uv = atlas[0]
    uv_faces = uv_faces.astype(np.int64)
    if not np.array_equal(mapping[uv_faces], faces):
        return None
    positions = v[mapping]
    normals = vertex_normals(v, faces)[mapping]
    tangents = vertex_tangents(positions, normals, uv, uv_faces)
    size = TEXTURE_SIZE
    tri_of, bary = rasterize_uv(uv, uv_faces, size)
    filled = tri_of >= 0
    corners = uv_faces[tri_of[filled]]
    weight = bary[filled][:, :, None]
    texel = (drawn[mapping][corners] * weight).sum(axis=1)
    frame = []
    for field in (tangents[:, :3], np.cross(normals, tangents[:, :3]) * tangents[:, 3:4], normals):
        value = (field[corners] * weight).sum(axis=1)
        frame.append(value / (np.linalg.norm(value, axis=1, keepdims=True) + 1e-20))
    _, nearest = ndimage.distance_transform_edt(~filled, return_indices=True)

    # Albedo: sample the drawing per texel. Surfaces turned away from the
    # viewer receive broad colour regions instead of mirrored front details.
    albedo = np.full((size, size, 3), 155, dtype=np.uint8)
    if front and front.exists():
        with Image.open(front) as image:
            cut = front_drawing(image)
        cut = cut.crop(cut.getchannel("A").getbbox())
        pixels = np.asarray(cut)
        mask = pixels[:, :, 3] >= 128
        if mask.any():
            mask = ndimage.binary_erosion(mask, iterations=1, border_value=1)   # Antialiased rims carry backdrop.
            index = ndimage.distance_transform_edt(~mask, return_distances=False, return_indices=True)
            sharp = pixels[index[0], index[1], :3].astype(np.float32)
            # A median keeps each region's own colour (a blur would turn black and white into grey).
            small = sharp[::2, ::2]
            reach = max(3, int(cut.width / 44) | 1)
            broad = np.stack([ndimage.median_filter(small[:, :, c], size=reach) for c in range(3)], axis=2)
            broad = np.repeat(np.repeat(broad, 2, axis=0), 2, axis=1)[:sharp.shape[0], :sharp.shape[1]]
            broad = ndimage.gaussian_filter(broad, (1.5, 1.5, 0))
            x = (texel[:, 0] / (2 * tip) + 0.5) * (cut.width - 1)
            y = (1 - texel[:, 1] / 1.625) * (cut.height - 1)
            away = np.clip(0.35 - frame[2][:, 2], 0, 0.5)[:, None] * 2      # 0 facing the viewer .. 1 side or back
            colour = np.stack([ndimage.map_coordinates(sharp[:, :, c], [y, x], order=1, mode="nearest") * (1 - away[:, 0])
                               + ndimage.map_coordinates(broad[:, :, c], [y, x], order=1, mode="nearest") * away[:, 0]
                               for c in range(3)], axis=1)
            albedo[filled] = np.rint(colour).clip(0, 255).astype(np.uint8)
            albedo = albedo[nearest[0], nearest[1]]

    # Normal map: only when the source has relief that decimation removed.
    normal = None
    if detail is not None and len(detail[1]) > 1.5 * len(faces):
        code = bake_normals(texel, frame, detail[0], detail[1],
                            lambda points, direction: direction / to_game_scale(points), samples=900_000)
        image = np.zeros((size, size, 3))
        image[filled] = code * 0.5 + 0.5
        normal = (image[nearest[0], nearest[1]] * 255 + 0.5).clip(0, 255).astype(np.uint8)
    return dict(mapping=mapping, faces=uv_faces, uv=uv.astype(np.float32), normals=normals, tangents=tangents,
                albedo=png_bytes(albedo), normal=png_bytes(normal) if normal is not None else None)


def rig_tactical(source, front=None):
    mesh = trimesh.load(source, force="mesh", process=True)
    if mesh.is_empty or len(mesh.faces) < 100:
        raise ValueError("Not enough usable geometry for a humanoid rig.")
    # Estimate limbs on the connected figure, excluding floating reconstruction noise.
    vertices, triangles, _ = clean(np.asarray(mesh.vertices), np.asarray(mesh.faces))
    mesh = trimesh.Trimesh(vertices, triangles, process=False)
    budget = min(len(mesh.faces), 9400)
    while budget >= 100:
        candidate = mesh.simplify_quadric_decimation(face_count=budget) if len(mesh.faces) > budget else mesh
        data, count = bind_t_pose(candidate, front, mesh)
        if count <= 10000:
            return data, count
        # Splitting gear adds caps. Leave room for them on detailed silhouettes.
        budget -= max(256, count - 10000 + 128)
    raise ValueError("Could not fit this figure and its detachable gear within 10000 triangles.")


def bind_t_pose(mesh, front, detail=None):
    v = np.array(mesh.vertices, dtype=float)
    if len(v) < 100 or not np.isfinite(v).all():
        raise ValueError("Not enough usable geometry for a humanoid rig.")
    lo, hi = v.min(axis=0), v.max(axis=0)
    span = hi - lo
    if span[1] <= 0 or not 0.76 < span[0] / span[1] < 1.6:
        raise ValueError("Use an upright, front-facing T-pose with both arms extended.")
    origin, unit = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]), 1.625 / span[1]
    v -= origin
    v *= unit
    drawn = v.copy()                                   # Coordinates of the drawing, before fitting the skeleton.
    tip = abs(v[:, 0]).max()
    arms = v[abs(v[:, 0]) > tip * 0.64]
    shoulder = np.median(arms[:, 1])
    if not 0.78 < shoulder < 1.42 or np.ptp(arms[:, 1]) > 0.45:
        raise ValueError("Both arms must extend sideways at shoulder height.")
    colors = project_colors(v, tip, front)
    design = {b["name"]: np.asarray(b["design"]) for b in json.loads(
        (PROJECT / "tools/soldier_mesh/skeleton.json").read_text())["bones"]}
    v[:, 2] -= np.median(arms[:, 2]) - design["LeftArm"][2]
    target = design["LeftArm"][1]
    v[:, 1] = np.interp(v[:, 1], [0, shoulder, 1.625], [0, target, 1.625])
    v[:, 0] *= 0.715 / tip

    def fitted_scale(points):                          # Per-axis stretch of the fit above, for baked normals.
        rise = np.where(points[:, 1] < shoulder, target / shoulder, (1.625 - target) / (1.625 - shoulder))
        return np.stack([np.full(len(points), 0.715 / tip), rise, np.ones(len(points))], axis=1)

    foot = v[v[:, 1] < 0.16]
    if len(foot):
        widening = design["LeftFoot"][0] - np.median(abs(foot[:, 0]))
        v[:, 0] += np.sign(v[:, 0]) * np.clip((0.67 - v[:, 1]) / 0.57, 0, 1) * widening
    original = v.copy()
    original_faces = np.asarray(mesh.faces)
    specs = []
    back = {"z_max": -0.16, "y_min": 0.76, "y_max": 1.17, "ax_max": 0.21}
    if where_mask(v[original_faces].mean(axis=1), None, back).sum() > 20:
        specs.append(dict(name="Scout_Pack", where=back, bone="Spine2"))
    specs.append(dict(name="Scout_Helmet", where={"y_min": 1.39}, bone="Head", cap_axis=1))
    v, faces, face_ids, vertex_ids, _ = split_parts(v, original_faces, specs)
    match = cKDTree(original).query(v)[1]
    colors, drawn = colors[match], drawn[match]
    marks = dict(shoulder=design["LeftArm"], hip=design["Hips"][:2], head_y=1.27,
                 arm_radius=0.08, leg_radius=0.10)
    joints, weights = skin_weights(v, design, marks, [], v)
    for i, part in enumerate(specs, 1):
        pick = vertex_ids == i
        joints[pick] = SKIN_BONES.index(part["bone"])
        weights[pick] = [1, 0, 0, 0]
    source = None
    if detail is not None:
        source = ((np.asarray(detail.vertices, dtype=float) - origin) * unit, np.asarray(detail.faces))
    maps = bake_maps(v, faces, drawn, tip, front, source, fitted_scale)
    if maps:                                           # The atlas splits vertices along its seams.
        pick = maps["mapping"]
        v, joints, weights, colors, faces = v[pick], joints[pick], weights[pick], colors[pick], maps["faces"]
    return encode_skin(v, faces, face_ids, ["GeneratedBody"] + [s["name"] for s in specs],
                       joints, weights, colors, maps), len(faces)
