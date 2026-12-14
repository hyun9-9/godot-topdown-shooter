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
 4. 손을 잘라 내고 손가락이 갈라진 손을 Skin 모디파이어로 따로 만든다 (뼈 이름에 손가락이 있을 때)
 5. 뼈대를 세우고 몸에는 Blender의 자동 가중치(bone heat)를 준 뒤 꼭짓점마다 뼈 4개로 줄인다. 손은 가장 가까운 손가락 뼈를 따르게 한다
"""
import re
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector

CHILD = {  # 뼈의 끝점으로 쓸 관절
    "Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop_End",
    "Shoulder": "Arm", "Arm": "ForeArm", "ForeArm": "Hand", "Hand": "HandMiddle1", "UpLeg": "Leg", "Leg": "Foot", "Foot": "ToeBase",
}
PARENT = {
    "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
    "Shoulder": "Spine2", "Arm": "Shoulder", "ForeArm": "Arm", "Hand": "ForeArm", "UpLeg": "Hips", "Leg": "UpLeg", "Foot": "Leg",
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


FINGER = re.compile(r"Hand(Thumb|Index|Middle|Ring|Pinky)(\d)$")
FINGER_RADIUS = {"Thumb": 0.0115, "Index": 0.0100, "Middle": 0.0105, "Ring": 0.0100, "Pinky": 0.0090}   # 손가락 굵기(반지름, m)


def child_of(base):
    found = FINGER.match(base)
    return "Hand%s%d" % (found.group(1), int(found.group(2)) + 1) if found else CHILD[base]


def parent_of(base):
    found = FINGER.match(base)
    if found:
        return "Hand" if found.group(2) == "1" else "Hand%s%d" % (found.group(1), int(found.group(2)) - 1)
    return PARENT.get(base)


def cut_hands(body, joints):
    """몸에서 손목 바깥쪽(손)을 잘라 내고 구멍을 막는다. 손은 build_hand로 따로 만든다."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        limit = joints[side + "Hand"].x
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if sign * (v.co.x - limit) > 0.0], context="VERTS")
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.normal_update()
    bm.to_mesh(body.data)
    bm.free()


def build_hand(side, joints):
    """손가락이 갈라진 손을 만든다: 손목에서 다섯 손가락 마디를 잇는 뼈대에 Skin 모디파이어로 살을 입힌다."""
    wrist = joints[side + "Hand"]
    along = (joints[side + "HandMiddle1"] - wrist).normalized()
    points, edges, radii = [], [], []

    def add(point, radius, parent=None):
        points.append(point)
        radii.append(radius)
        if parent is not None:
            edges.append((parent, len(points) - 1))
        return len(points) - 1

    root = add(wrist - along * 0.035, 0.030)                    # 팔뚝 끝 안쪽에서 시작해 이음매를 가린다
    base = add(wrist + along * 0.010, 0.024, root)
    for finger, radius in FINGER_RADIUS.items():
        knuckle = joints["%sHand%s1" % (side, finger)]
        last = base
        if finger != "Thumb":                                   # 손바닥: 손가락마다 손목에서 첫 마디까지 굵은 대롱 (서로 겹쳐 손바닥이 된다)
            last = add(wrist.lerp(knuckle, 0.55), 0.0150, base)
        for k in range(1, 5):
            last = add(joints["%sHand%s%d" % (side, finger, k)], radius * (1.2, 1.05, 0.95, 0.8)[k - 1], last)
    mesh = bpy.data.meshes.new(side + "Hand")
    mesh.from_pydata([p[:] for p in points], edges, [])
    hand = bpy.data.objects.new(side + "Hand", mesh)
    bpy.context.scene.collection.objects.link(hand)
    activate(hand)
    bpy.ops.object.modifier_add(type="SKIN")
    for i, radius in enumerate(radii):
        mesh.skin_vertices[0].data[i].radius = (radius, radius)
        mesh.skin_vertices[0].data[i].use_root = i == 0
    bpy.ops.object.modifier_apply(modifier=hand.modifiers[0].name)
    bm = bmesh.new()
    bm.from_mesh(hand.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(hand.data)
    bm.free()
    return hand


def hand_weights(hand, side, joints, bone_names, falloff=0.002):
    """손의 가중치: 꼭짓점에서 가장 가까운 뼈(선분)를 따르고, 마디 근처에서는 이웃 뼈와 섞는다.

    자동 가중치(bone heat)는 대롱이 겹친 손에서 일부 손가락 뼈를 건너뛰는 일이 있어서 손에는 쓰지 않는다.
    Hand 뼈는 손목에서 네 손가락의 첫 마디로 가는 선분 넷으로 본다 (손바닥 전체).
    """
    points = np.array([v.co[:] for v in hand.data.vertices])
    used, distance = [], []
    for i, name in enumerate(bone_names):
        which, base = split(name)
        if which != side or not (base.startswith("Hand") or base == "ForeArm"):
            continue
        if base == "Hand":
            segments = [(joints[name], joints["%sHand%s1" % (side, finger)]) for finger in ("Index", "Middle", "Ring", "Pinky")]
        else:
            segments = [(joints[name], joints[side + child_of(base)])]
        best = np.full(len(points), np.inf)
        for a, b in segments:
            a, b = np.array(a[:]), np.array(b[:])
            t = np.clip(((points - a) @ (b - a)) / max(float((b - a) @ (b - a)), 1e-12), 0.0, 1.0)
            best = np.minimum(best, np.linalg.norm(points - (a + t[:, None] * (b - a)), axis=1))
        used.append(i)
        distance.append(best)
    distance = np.array(distance).T
    share = np.exp(-(distance - distance.min(axis=1, keepdims=True)) / falloff)
    pick = np.argsort(-share, axis=1)[:, :4]
    top = np.take_along_axis(share, pick, axis=1)
    top[top < 0.02] = 0.0
    top /= top.sum(axis=1, keepdims=True)
    return np.array(used)[pick], top


def read_weights(obj, bone_names):
    """자동 가중치 결과를 꼭짓점마다 뼈 4개로 줄여서 읽는다."""
    count = len(obj.data.vertices)
    index = {g.index: bone_names.index(g.name) for g in obj.vertex_groups if g.name in bone_names}
    full = np.zeros((count, len(bone_names)), dtype=np.float64)
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group in index:
                full[v.index, index[g.group]] = g.weight
    empty = int((full.sum(axis=1) < 1e-6).sum())
    if empty:
        raise RuntimeError("%s: 자동 가중치가 꼭짓점 %d개에 들어가지 않았다 (뼈가 몸 밖에 있는지 확인)" % (obj.name, empty))
    order = np.argsort(-full, axis=1)[:, :4]
    top = np.take_along_axis(full, order, axis=1)
    top[top < 0.02] = 0.0
    top /= top.sum(axis=1, keepdims=True)
    return order, top


def triangles_of(obj):
    triangles = []
    for polygon in obj.data.polygons:
        ring = list(polygon.vertices)
        if len(ring) == 4:                                      # 짧은 대각선으로 나눈다
            p = [obj.data.vertices[i].co for i in ring]
            if (p[0] - p[2]).length <= (p[1] - p[3]).length:
                triangles += [(ring[0], ring[1], ring[2]), (ring[0], ring[2], ring[3])]
            else:
                triangles += [(ring[0], ring[1], ring[3]), (ring[1], ring[2], ring[3])]
        else:
            triangles += [(ring[0], ring[i], ring[i + 1]) for i in range(1, len(ring) - 1)]
    return triangles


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

    # 4. 손: 몸의 손(벙어리장갑 모양)을 잘라 내고 손가락이 갈라진 손을 따로 만든다
    fingers = any(FINGER.search(name) for name in bone_names)
    parts = [body]
    if fingers:
        cut_hands(body, joints)
        parts += [build_hand(side, joints) for side in ("Left", "Right")]

    # 5. 뼈대와 자동 가중치
    armature = bpy.data.objects.new("rig", bpy.data.armatures.new("rig"))
    bpy.context.scene.collection.objects.link(armature)
    activate(armature)
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name in bone_names:
        side, base = split(name)
        bone = armature.data.edit_bones.new(name)
        bone.head = joints[name]
        tip = joints[side + child_of(base)]
        if base == "Foot" or (base == "Hand" and not fingers):   # 발끝(손가락 뼈가 없으면 손끝)까지 닿게 늘인다
            tip = joints[name] + (tip - joints[name]) * (2.0 if base == "Hand" else 1.6)
        bone.tail = tip
        made[name] = bone
    for name, bone in made.items():
        side, base = split(name)
        parent = parent_of(base)
        if parent:
            bone.parent = made[parent if parent in made else side + parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    all_verts, all_faces, all_bones, all_weights, offset = [], [], [], [], 0
    for part in parts:
        if part is body:
            bpy.ops.object.select_all(action="DESELECT")
            part.select_set(True)
            armature.select_set(True)
            bpy.context.view_layer.objects.active = armature
            bpy.ops.object.parent_set(type="ARMATURE_AUTO")
            order, top = read_weights(part, bone_names)
        else:
            order, top = hand_weights(part, split(part.name)[0], joints, bone_names)
        all_verts.append(np.array([v.co[:] for v in part.data.vertices]))
        all_faces.append(np.array(triangles_of(part), dtype=np.int64) + offset)
        all_bones.append(order)
        all_weights.append(top)
        offset += len(part.data.vertices)
        if part is not body:
            print("  [Blender] %s: 꼭짓점 %d, 삼각형 %d" % (part.name, len(part.data.vertices), len(all_faces[-1])))
    verts = from_blender(np.concatenate(all_verts))
    faces = np.concatenate(all_faces)
    np.savez(target, verts=verts, faces=faces, bones=np.concatenate(all_bones).astype(np.int32),
             weights=np.concatenate(all_weights).astype(np.float32), quads=np.int64(sizes.count(4)),
             hand_start=np.int64(len(all_verts[0])))
    print("  [Blender %s] 꼭짓점 %d, 삼각형 %d" % (bpy.app.version_string, len(verts), len(faces)))


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    main(arguments[0], arguments[1])
