"""Blender로 몸의 메시를 다듬는다: 면 정리(리토폴로지)와 가중치.

sheet_body.py가 부른다. 직접 돌릴 때:
    blender --background --python blender_body.py -- <입력.npz> <출력.npz>
    python blender_body.py <입력.npz> <출력.npz>          (pip install bpy 를 한 파이썬)

입력 (그림 좌표: Y가 위, +Z가 앞, 단위 m)
    verts, faces      촘촘한 원본 형상 (Hunyuan3D-2mv 또는 윤곽으로 쌓은 것)
    joint_names, joint_positions   관절 위치 (Mixamo 뼈 이름, 접두사 없이)
    bone_names        가중치를 줄 뼈의 순서
    faces_target      만들 사각형 면의 수
출력
    verts, faces(삼각형), bones(i32 x4), weights(f32 x4), quads(사각형 면 수)

하는 일
 1. 원본을 복셀로 다시 떠서 구멍과 겹친 면을 없앤다
 2. 좌우 대칭으로 만든다 (+X 쪽을 기준으로)
 3. QuadriFlow로 사각형 면을 새로 깐다. 팔다리를 고리 모양으로 감는 면이 되어 관절이 접힐 때 덜 찌그러진다
    (QuadriFlow가 메시를 거절하면 1의 복셀 크기를 바꿔 다시 한다)
 4. 뼈대를 세우고 Blender의 자동 가중치(bone heat)를 준 뒤, 꼭짓점마다 뼈 4개로 줄인다
"""
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector

CHILD = {  # 뼈의 끝점으로 쓸 관절
    "Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop_End",
    "Shoulder": "Arm", "Arm": "ForeArm", "ForeArm": "Hand", "Hand": "HandMiddle1", "UpLeg": "Leg", "Leg": "Foot", "Foot": "ToeBase",
    "HandMiddle1": "HandMiddle2", "HandMiddle2": "HandMiddle3", "HandMiddle3": "HandMiddle4",
    "HandThumb1": "HandThumb2", "HandThumb2": "HandThumb3", "HandThumb3": "HandThumb4",
}
PARENT = {
    "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
    "Shoulder": "Spine2", "Arm": "Shoulder", "ForeArm": "Arm", "Hand": "ForeArm", "UpLeg": "Hips", "Leg": "UpLeg", "Foot": "Leg",
    "HandMiddle1": "Hand", "HandMiddle2": "HandMiddle1", "HandMiddle3": "HandMiddle2",
    "HandThumb1": "Hand", "HandThumb2": "HandThumb1", "HandThumb3": "HandThumb2",
}


def to_blender(p):
    p = np.asarray(p, dtype=np.float64)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], axis=-1)


def from_blender(p):
    p = np.asarray(p, dtype=np.float64)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], axis=-1)


def split(name):
    for side in ("Left", "Right"):
        if name.startswith(side):
            return side, name[len(side):]
    return "", name


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def main(source, target):
    data = np.load(source, allow_pickle=False)
    joints = {str(n): Vector(to_blender(p)) for n, p in zip(data["joint_names"], data["joint_positions"])}
    bone_names = [str(n) for n in data["bone_names"]]
    quads = int(data["faces_target"])

    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh = bpy.data.meshes.new("body")
    mesh.from_pydata(to_blender(data["verts"]).tolist(), [], data["faces"].tolist())
    mesh.update()
    body = bpy.data.objects.new("body", mesh)
    bpy.context.scene.collection.objects.link(body)
    activate(body)

    # 1~3. 복셀로 다시 뜨고, 좌우 대칭으로 만들고, QuadriFlow로 사각형 면을 깐다.
    # QuadriFlow는 매니폴드가 아닌 메시를 거절하는데, 복셀 결과가 그런 경우가 있어 복셀 크기를 바꿔 가며 받아 줄 때까지 해 본다.
    original = body.data.copy()
    for size in (0.006, 0.0065, 0.0055, 0.007, 0.005, 0.0075, 0.008):
        body.data = original.copy()
        body.data.remesh_voxel_size = size
        body.data.remesh_voxel_adaptivity = 0.0
        bpy.ops.object.voxel_remesh()
        bm = bmesh.new()
        bm.from_mesh(body.data)
        bmesh.ops.symmetrize(bm, input=bm.verts[:] + bm.edges[:] + bm.faces[:], direction="X", dist=0.0005)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0003)
        islands, seen = [], set()
        for start in bm.verts:
            if start in seen:
                continue
            island, stack = [], [start]
            seen.add(start)
            while stack:
                v = stack.pop()
                island.append(v)
                for e in v.link_edges:
                    o = e.other_vert(v)
                    if o not in seen:
                        seen.add(o)
                        stack.append(o)
            islands.append(island)
        islands.sort(key=len)
        for island in islands[:-1]:                             # 가장 큰 덩어리만 남긴다
            bmesh.ops.delete(bm, geom=island, context="VERTS")
        count = len(bm.verts)
        bm.to_mesh(body.data)
        bm.free()
        result = bpy.ops.object.quadriflow_remesh(mode="FACES", target_faces=quads, use_mesh_symmetry=True,
                                                  use_preserve_sharp=False, use_preserve_boundary=False, smooth_normals=False, seed=0)
        print("  [Blender] 복셀 %.4f m: 꼭짓점 %d, QuadriFlow %s" % (size, count, "성공" if "FINISHED" in result else "거절"))
        if "FINISHED" in result:
            break
    else:
        raise RuntimeError("QuadriFlow가 어느 복셀 크기에서도 메시를 받지 않았다")
    sizes = [len(p.vertices) for p in body.data.polygons]
    print("  [Blender] QuadriFlow: 꼭짓점 %d, 면 %d (사각형 %d)" % (len(body.data.vertices), len(sizes), sizes.count(4)))

    # 4. 뼈대와 자동 가중치
    armature = bpy.data.objects.new("rig", bpy.data.armatures.new("rig"))
    bpy.context.scene.collection.objects.link(armature)
    activate(armature)
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name in bone_names:
        side, base = split(name)
        bone = armature.data.edit_bones.new(name)
        bone.head = joints[name]
        tip = joints[side + CHILD[base]]
        if base == "Foot" or (base == "Hand" and side + "HandMiddle1" not in bone_names):   # 발끝(손가락 뼈가 없으면 손끝)까지 닿게 늘인다
            tip = joints[name] + (tip - joints[name]) * (2.0 if base == "Hand" else 1.6)
        bone.tail = tip
        made[name] = bone
    for name, bone in made.items():
        side, base = split(name)
        if base in PARENT:
            parent = PARENT[base]
            bone.parent = made[parent if parent in made else side + parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    count = len(body.data.vertices)
    index = {g.index: bone_names.index(g.name) for g in body.vertex_groups if g.name in bone_names}
    full = np.zeros((count, len(bone_names)), dtype=np.float64)
    for v in body.data.vertices:
        for g in v.groups:
            if g.group in index:
                full[v.index, index[g.group]] = g.weight
    empty = int((full.sum(axis=1) < 1e-6).sum())
    if empty:
        raise RuntimeError("자동 가중치가 꼭짓점 %d개에 들어가지 않았다 (뼈가 몸 밖에 있는지 확인)" % empty)
    order = np.argsort(-full, axis=1)[:, :4]
    top = np.take_along_axis(full, order, axis=1)
    top[top < 0.02] = 0.0
    top /= top.sum(axis=1, keepdims=True)

    triangles = []
    for polygon in body.data.polygons:
        ring = list(polygon.vertices)
        if len(ring) == 4:                                      # 짧은 대각선으로 나눈다
            p = [body.data.vertices[i].co for i in ring]
            if (p[0] - p[2]).length <= (p[1] - p[3]).length:
                triangles += [(ring[0], ring[1], ring[2]), (ring[0], ring[2], ring[3])]
            else:
                triangles += [(ring[0], ring[1], ring[3]), (ring[1], ring[2], ring[3])]
        else:
            triangles += [(ring[0], ring[i], ring[i + 1]) for i in range(1, len(ring) - 1)]
    verts = from_blender(np.array([v.co[:] for v in body.data.vertices]))
    np.savez(target, verts=verts, faces=np.array(triangles, dtype=np.int64), bones=order.astype(np.int32),
             weights=top.astype(np.float32), quads=np.int64(sizes.count(4)))
    print("  [Blender %s] 꼭짓점 %d, 삼각형 %d" % (bpy.app.version_string, count, len(triangles)))


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    main(arguments[0], arguments[1])
