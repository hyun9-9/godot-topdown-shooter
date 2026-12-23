"""Blender -b tools/blender_refs/Enemy_Salvage/Blender/ZZZ_Salvage.blend -P tools/bodykit/export_salvage.py
Follow with Godot --headless --script res://tools/bodykit/build_salvage.gd.
Freeze the outfit pose as the bind pose. Preserve joints, skin weights and the Base face UV.
"""
import json
from pathlib import Path
import bpy
import numpy as np

OUT = Path(__file__).resolve().parent / "out" / "salvage"
OUT.mkdir(parents=True, exist_ok=True)


def godot(v):
    return (v.x, v.z, -v.y)


def srgb(x):
    return x * 12.92 if x <= .0031308 else 1.055 * x ** (1 / 2.4) - .055


def influences(vertex, groups):
    pairs = [(g.weight, groups[g.group]) for g in vertex.groups if g.group in groups and g.weight > 0]
    top = sorted(pairs, reverse=True)[:4]
    total = sum(w for w, _ in top)
    assert total > 0
    top += [(0., 0)] * (4 - len(top))
    return tuple(i for _, i in top), tuple(w / total for w, _ in top)


class Surface:
    def __init__(self):
        self.indices = []
        self.vertices = {}

    def corner(self, data):
        self.indices.append(self.vertices.setdefault(data, len(self.vertices)))

    def write(self, out):
        # Planar arrays, in Godot Mesh.ARRAY_* order. Four binds per vertex.
        for slot, values in enumerate(zip(*self.vertices)):
            np.asarray(values, dtype="<i4" if slot == 4 else "<f4").tofile(out)
        np.asarray(self.indices, dtype="<i4").tofile(out)
        return [len(self.vertices), len(self.indices)]


def build(rig, graph):
    sex, variant = rig.name[:3].split()
    key = dict(A="cap", B="hood", C="shell")[variant] + "_" + dict(M="male", F="female")[sex]
    bones = rig.pose.bones
    ids = {b.name: i for i, b in enumerate(bones)}
    joints = [[b.name, ids[b.parent.name] if b.parent else -1, godot(b.head)] for b in bones]
    layers = {name: Surface() for name in ("clothes", "face", "lens")}
    for obj in rig.children:
        if obj.type != 'MESH' or obj.hide_render:
            continue
        body = 'Source' in obj
        groups = {g.index: ids[g.name] for g in obj.vertex_groups if g.name in ids}
        ev = obj.evaluated_get(graph)
        mesh = ev.to_mesh()
        mesh.calc_loop_triangles()
        coords = [godot(obj.matrix_local @ v.co) for v in mesh.vertices]
        weights = [influences(v, groups) for v in mesh.vertices]
        normal_matrix = obj.matrix_local.to_3x3().inverted().transposed()
        normals = [godot((normal_matrix @ n.vector).normalized()) for n in mesh.corner_normals]
        uv = mesh.uv_layers.active.data if body else None
        colors = [tuple(srgb(c) for c in mat.diffuse_color[:3]) + (1.,) for mat in mesh.materials]
        for tri in mesh.loop_triangles:
            # All six variants have full sleeves, gloves, trousers and boots.
            # Keep the face, neck and seam under the jacket collar.
            if body and max(coords[i][1] for i in tri.vertices) < 1.16:
                continue
            mat = mesh.materials[tri.material_index]
            surface = layers["face" if body else ("lens" if mat.name.endswith("· lens") else "clothes")]
            color = (1.,) * 4 if body else colors[tri.material_index]
            for i, loop in reversed(list(zip(tri.vertices, tri.loops))):
                tex = (uv[loop].uv.x, 1 - uv[loop].uv.y) if body else (0., 0.)
                surface.corner((coords[i], normals[loop], color, tex, *weights[i]))
        ev.to_mesh_clear()
    with (OUT / (key + ".bin")).open("wb") as out:
        surfaces = {k: s.write(out) for k, s in layers.items() if s.indices}
    data = dict(joints=joints, surfaces=surfaces)
    (OUT / (key + ".json")).write_text(json.dumps(data), encoding="utf8")
    print(key, surfaces)


scene = bpy.context.scene
scene.frame_set(scene.timeline_markers['Outfit'].frame)
graph = bpy.context.evaluated_depsgraph_get()
rigs = [obj for obj in scene.objects if obj.type == 'ARMATURE']
assert len(rigs) == 6
for rig in rigs:
    build(rig, graph)
