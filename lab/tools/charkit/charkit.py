#!/usr/bin/env python3
"""charkit: AI가 만든 T-포즈 메시를 게임용 캐릭터 데이터로 바꾼다.

입력  (characters/<이름>.json 에 적는다)
  - 메시 파일 1개 (GLB). 사람형, T-포즈, +Y가 위, +Z가 앞, 색 없음이어도 된다
  - 같은 캐릭터를 앞·뒤·왼쪽·오른쪽에서 본 그림 4장 (색을 여기서 가져온다)
하는 일
  1. 메시 정리(퇴화·중복 삼각형, 떠 있는 조각 제거) → 키에 맞춰 크기 조정 → 삼각형 줄이기
  2. 관절 위치 추정(가랑이, 어깨, 손목, 머리) → Mixamo 뼈대의 비율(뼈 크기·위치) 계산
  3. 꼭짓점마다 뼈 가중치 계산
  4. UV 펼치기 → 그림 4장을 표면에 투영해 텍스처 굽기 → 두 가지 색으로 정리 → 굴곡(틈·모서리) 음영 입히기
출력  out/<이름>/mesh.bin, mesh.json, albedo.png, preview.png
      (삼각형은 바깥에서 볼 때 반시계 방향. Godot용으로 뒤집는 일은 build_charkit.gd가 한다)
      (tools/charkit/build_charkit.gd 가 읽어서 게임용 씬을 만든다)

실행  python tools/charkit/charkit.py claude_trooper
필요  numpy, scipy, opencv-python, pillow, trimesh, fast-simplification, xatlas
"""
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy import optimize
from scipy import sparse
from scipy.sparse import csgraph
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))

SKIN_BONES = [
    "Hips", "Spine", "Spine1", "Spine2", "Head",
    "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
    "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot",
]
WEIGHT_SOFTNESS = 0.03   # 몸통과 팔다리의 경계에서 가중치가 섞이는 폭(m)
JOINT_BLEND = 0.04       # 팔꿈치·무릎 같은 관절 앞뒤로 두 마디가 섞이는 거리(m)

VIEWS = {  # 이름: (화면 오른쪽 축, 화면 위쪽 축, 카메라 쪽 축). 모델은 +Z를 보고 왼쪽이 +X
    "front": (np.array([1, 0, 0.0]), np.array([0, 1, 0.0]), np.array([0, 0, 1.0])),
    "back": (np.array([-1, 0, 0.0]), np.array([0, 1, 0.0]), np.array([0, 0, -1.0])),
    "left": (np.array([0, 0, -1.0]), np.array([0, 1, 0.0]), np.array([1, 0, 0.0])),
    "right": (np.array([0, 0, 1.0]), np.array([0, 1, 0.0]), np.array([-1, 0, 0.0])),
    "top": (np.array([1, 0, 0.0]), np.array([0, 0, -1.0]), np.array([0, 1, 0.0])),
}
TOE_SIDE = {"front": 0, "back": 0, "left": -1, "right": 1}   # 옆모습에서 발끝이 향하는 화면 방향


# ---------------------------------------------------------------- 메시 기본 도구

def clean(v, f):
    """퇴화 삼각형과 중복 삼각형을 지우고, 가장 큰 덩어리만 남긴다."""
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    f = f[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-12]
    _, first = np.unique(np.sort(f, axis=1), axis=0, return_index=True)
    f = f[np.sort(first)]
    parent = np.arange(len(v))

    def find(x):
        root = x
        while parent[root] != root:
            root = parent[root]
        while parent[x] != root:
            parent[x], x = root, parent[x]
        return root

    for e0, e1 in ((0, 1), (1, 2)):
        for p, q in zip(f[:, e0], f[:, e1]):
            rp, rq = find(p), find(q)
            if rp != rq:
                parent[rq] = rp
    roots = np.array([find(i) for i in f[:, 0]])
    values, counts = np.unique(roots, return_counts=True)
    f = f[roots == values[np.argmax(counts)]]
    used, inverse = np.unique(f, return_inverse=True)
    return v[used], inverse.reshape(-1, 3), len(values)


def vertex_normals(v, f):
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    fn = np.cross(b - a, c - a)
    n = np.zeros_like(v)
    for i in range(3):
        np.add.at(n, f[:, i], fn)
    return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-20)


def render(v, f, view, center, extent, size=512, uv=None, texture=None, vcolor=None, count=3_000_000, seed=0,
           normal_map=None, tangents=None, vnormals=None, rough_map=None):
    """정사영 점 뿌리기 렌더. 반환: (그림 HxWx3 uint8, 깊이 HxW).
    normal_map과 tangents를 주면 게임 재질처럼 노멀맵으로 빛을 계산한다 (미리보기 확인용)."""
    right, up, toward = VIEWS[view]
    rng = np.random.default_rng(seed)
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    pick = rng.choice(len(f), size=count, p=area / area.sum())
    r1, r2 = rng.random(count), rng.random(count)
    s = np.sqrt(r1)
    w = np.stack([1 - s, s * (1 - r2), s * r2], axis=1)
    tri = f[pick]
    p = (v[tri] * w[:, :, None]).sum(axis=1) - center
    n = vertex_normals(v, f) if vnormals is None else vnormals
    pn = (n[tri] * w[:, :, None]).sum(axis=1)
    pn /= np.linalg.norm(pn, axis=1, keepdims=True) + 1e-20
    gloss = None
    if normal_map is not None:
        st = (uv[tri] * w[:, :, None]).sum(axis=1)
        tx = np.clip((st[:, 0] * normal_map.shape[1]).astype(int), 0, normal_map.shape[1] - 1)
        ty = np.clip((st[:, 1] * normal_map.shape[0]).astype(int), 0, normal_map.shape[0] - 1)
        code = normal_map[ty, tx] * 2.0 - 1.0
        pt = (tangents[tri][:, :, :3] * w[:, :, None]).sum(axis=1)
        pt /= np.linalg.norm(pt, axis=1, keepdims=True) + 1e-20
        pb = np.cross(pn, pt) * tangents[tri[:, 0], 3:4]
        pn = pt * code[:, 0:1] + pb * code[:, 1:2] + pn * code[:, 2:3]
        pn /= np.linalg.norm(pn, axis=1, keepdims=True) + 1e-20
        if rough_map is not None:
            gloss = 1.0 - rough_map[ty, tx]
    ix = np.round(((p @ right) / extent * 0.5 + 0.5) * (size - 1)).astype(int)
    iy = np.round((0.5 - (p @ up) / extent * 0.5) * (size - 1)).astype(int)
    depth = p @ toward
    inside = (ix >= 0) & (ix < size) & (iy >= 0) & (iy < size)
    order = np.argsort(np.where(inside, depth, -np.inf))
    order = order[inside[order]]
    zbuf = np.full((size, size), -np.inf)
    zbuf[iy[order], ix[order]] = depth[order]
    key = toward * 0.8 + up * 0.5 + right * 0.3
    light = np.clip(pn @ key / np.linalg.norm(key), 0, 1) * 0.7 + 0.3
    if vcolor is not None:
        base = (vcolor[tri] * w[:, :, None]).sum(axis=1)
    elif texture is None:
        base = np.full((count, 3), 0.8)
    else:
        st = (uv[tri] * w[:, :, None]).sum(axis=1)
        tx = np.clip((st[:, 0] * texture.shape[1]).astype(int), 0, texture.shape[1] - 1)
        ty = np.clip((st[:, 1] * texture.shape[0]).astype(int), 0, texture.shape[0] - 1)
        base = texture[ty, tx]
    shaded = base * light[:, None]
    if gloss is not None:                                      # 매끈한 장비의 반사광
        half = key / np.linalg.norm(key) + toward
        half /= np.linalg.norm(half)
        shaded = shaded + (gloss * 0.22 * np.clip(pn @ half, 0, 1) ** 24)[:, None]
    img = np.full((size, size, 3), 0.35)
    img[iy[order], ix[order]] = shaded[order]
    return (np.clip(img, 0, 1) * 255).astype(np.uint8), zbuf


def draw_skeleton(img, design, parents, view, center, extent):
    """미리보기 그림 위에 뼈대를 선으로 그린다 (손가락 뼈는 뺀다)."""
    right, up, _ = VIEWS[view]
    size = img.shape[0]

    def pixel(point):
        q = point - center
        return (int(round(((q @ right) / extent * 0.5 + 0.5) * (size - 1))),
                int(round((0.5 - (q @ up) / extent * 0.5) * (size - 1))))

    for name, parent in parents.items():
        if not parent or "Hand" in parent:
            continue
        cv2.line(img, pixel(design[parent]), pixel(design[name]), (255, 60, 60), 2, cv2.LINE_AA)
        cv2.circle(img, pixel(design[name]), 3, (255, 220, 0), -1, cv2.LINE_AA)
    return img


# ---------------------------------------------------------------- 관절 추정과 뼈대 비율

def estimate_landmarks(v, height):
    """T-포즈 메시에서 관절 위치를 어림한다 (단위 m, 발바닥 y = 0, 좌우 중심 x = 0)."""
    ax = np.abs(v[:, 0])
    tip = ax.max()
    outer = v[ax > 0.6 * tip]
    arm_y, arm_z = np.median(outer[:, 1]), np.median(outer[:, 2])
    ring = v[np.abs(ax - 0.6 * tip) < 0.012]
    arm_r = 0.5 * (ring[:, 1].max() - ring[:, 1].min())
    torso_edge = 0.0
    for x in np.arange(0.6 * tip, 0.0, -0.005):          # 바깥에서 안으로: 단면이 갑자기 커지는 곳이 몸통
        ring = v[np.abs(ax - x) < 0.006]
        if len(ring) and ring[:, 1].max() - ring[:, 1].min() > 5.0 * arm_r:
            torso_edge = x
            break
    crotch = 0.0
    for y in np.arange(0.15 * height, 0.6 * height, 0.004):   # 아래에서 위로: 다리 사이 틈이 닫히는 높이
        slab = v[np.abs(v[:, 1] - y) < 0.006]
        if np.any(np.abs(slab[:, 0]) < 0.012):
            crotch = y
            break
    thigh = v[(v[:, 1] > crotch - 0.10 * height) & (v[:, 1] < crotch - 0.03 * height)]
    hip_x = 0.5 * (np.abs(thigh[:, 0]).min() + np.abs(thigh[:, 0]).max())
    leg_r = 0.5 * (np.abs(thigh[:, 0]).max() - np.abs(thigh[:, 0]).min())
    neck_y, narrowest = arm_y + arm_r, 1e9
    for y in np.arange(arm_y + arm_r, arm_y + 0.22 * height, 0.004):   # 어깨 위에서 가장 잘록한 높이가 목
        slab = v[(np.abs(v[:, 1] - y) < 0.006) & (ax < torso_edge)]
        if len(slab) and slab[:, 0].max() - slab[:, 0].min() < narrowest:
            narrowest, neck_y = slab[:, 0].max() - slab[:, 0].min(), y
    return {
        "hip": [round(float(hip_x), 3), round(float(crotch + 0.045 * height), 3)],
        "shoulder": [round(float(torso_edge - 0.5 * arm_r), 3), round(float(arm_y), 3), round(float(arm_z), 3)],
        "wrist_x": round(float(tip - 0.33 * (tip - torso_edge)), 3),
        "head_y": round(float(neck_y - 0.01 * height), 3),
        "arm_radius": round(float(arm_r), 3),
        "leg_radius": round(float(leg_r), 3),
    }


def build_rig(rest, parents, marks):
    """관절 위치에 맞춰 Mixamo 뼈대의 비율을 정한다. 척추 길이는 그대로 두고 다리·팔만 바꾼다.
    반환: (rig 설정, 설계 자세의 관절 위치 dict)"""
    hip_x, hip_y = marks["hip"]
    sh_x, sh_y, sh_z = marks["shoulder"]
    leg_scale = hip_y / rest["LeftUpLeg"][1]                       # 다리 길이 = 고관절 높이
    hips_y = hip_y + (rest["Hips"][1] - rest["LeftUpLeg"][1])       # 골반 뼈는 고관절보다 조금 위
    drop = rest["Hips"][1] - hips_y
    arm_len = rest["LeftHand"][0] - rest["LeftArm"][0]
    arm_scale = (marks["wrist_x"] - sh_x) / arm_len
    scale = {"LeftUpLeg": leg_scale, "RightUpLeg": leg_scale, "LeftArm": arm_scale, "RightArm": arm_scale}
    shift = {}
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        shift[side + "UpLeg"] = [sign * (hip_x - rest["LeftUpLeg"][0]), 0.0, 0.0]
        base = rest["LeftArm"] - np.array([0.0, drop, 0.0])
        shift[side + "Arm"] = [sign * (sh_x - base[0]), sh_y - base[1], sh_z - (base[2] - rest["Hips"][2])]
    # 설계 자세의 관절 위치: 부모에서 자식으로 내려가며 (부모 크기 × 원래 간격) + 옮긴 거리
    design, total = {}, {}
    for name in rest:                                               # 부모가 항상 먼저 나온다
        parent = parents[name]
        if not parent:
            design[name] = rest[name] - np.array([0.0, drop, rest["Hips"][2]])
            total[name] = scale.get(name, 1.0)
            continue
        design[name] = design[parent] + total[parent] * (rest[name] - rest[parent]) + np.array(shift.get(name, [0, 0, 0]))
        total[name] = total[parent] * scale.get(name, 1.0)
    rig = {
        "bone_scale": {k: round(float(s), 4) for k, s in scale.items()},
        "bone_shift": {k: [round(float(x), 4) for x in s] for k, s in shift.items()},
        "hips_offset": [0.0, round(float(-drop), 4), round(float(-rest["Hips"][2]), 4)],
        "hips_height_scale": round(float(hips_y / rest["Hips"][1]), 4),
        "stride_scale": round(float(leg_scale), 4),
    }
    return rig, design


# ---------------------------------------------------------------- 뼈 가중치

def smooth(x):
    """-1 → 0, +1 → 1 로 부드럽게 넘어가는 곡선."""
    t = np.clip(x * 0.5 + 0.5, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def limb(v, joints, radius):
    """관절 4개(마디 3개)로 된 팔이나 다리. 반환: (살 표면까지의 거리 N, 마디별 몫 N×3).
    마디별 몫은 '사슬을 따라 어디쯤인가'로 정한다. 관절 앞뒤 JOINT_BLEND 안에서만 두 마디가 섞인다."""
    lengths = [np.linalg.norm(joints[i + 1] - joints[i]) for i in range(3)]
    start = np.concatenate([[0.0], np.cumsum(lengths)])
    best, along = np.full(len(v), np.inf), np.zeros(len(v))
    for i in range(3):
        a, ab = joints[i], joints[i + 1] - joints[i]
        t = ((v - a) @ ab) / (ab @ ab)
        clipped = np.clip(t, 0.0, 1.0)
        d = np.linalg.norm(v - (a + clipped[:, None] * ab), axis=1)
        if i == 0:
            behind = np.maximum(-t, 0.0) * lengths[0]      # 첫 관절 뒤쪽(몸통 안쪽)으로는 급히 약해진다
        closer = d < best
        best, along = np.where(closer, d, best), np.where(closer, start[i] + clipped * lengths[i], along)
    second, third = smooth((along - start[1]) / JOINT_BLEND), smooth((along - start[2]) / JOINT_BLEND)
    return np.maximum(best - radius, 0.0) + 4.0 * behind, np.stack([1.0 - second, second * (1.0 - third), third], axis=1)


def skin_weights(v, design, marks, rigid_rules, rule_points):
    """꼭짓점마다 뼈 4개와 가중치.
    1) 몸통 뼈 5개와 팔다리 4개 중 어디에 속하는지: '그 부위의 살 표면까지 거리'가 가까운 쪽이 이긴다
    2) 팔다리 안에서는 사슬을 따라 마디(위팔-아래팔-손, 허벅지-정강이-발)로 나눈다"""
    groups = ["Hips", "Spine", "Spine1", "Spine2", "Head", "LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg"]
    dist = np.full((len(v), len(groups)), np.inf)
    x, y = v[:, 0], v[:, 1]
    lateral = np.maximum(np.abs(x) - marks["shoulder"][0], 0.0)     # 몸통 뼈는 어깨 폭 바깥으로는 힘이 약해진다
    levels = [marks["hip"][1] - 0.02, design["Spine"][1], design["Spine1"][1], design["Spine2"][1], marks["head_y"]]
    for i in range(4):
        dist[:, i] = np.hypot(np.maximum(np.maximum(levels[i] - y, y - levels[i + 1]), 0.0), lateral)
    dist[:, 4] = np.hypot(np.maximum(marks["head_y"] - y, 0.0), lateral)
    parts = {}
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        own = sign * x > -0.005
        tip = design[side + "Hand"] + (design[side + "Hand"] - design[side + "ForeArm"])
        toe = design[side + "ToeBase"] + (design[side + "ToeBase"] - design[side + "Foot"])
        d, share = limb(v, [design[side + "Arm"], design[side + "ForeArm"], design[side + "Hand"], tip], marks["arm_radius"])
        dist[:, groups.index(side + "Arm")] = np.where(own, d, np.inf)
        parts[side + "Arm"] = ([side + "Arm", side + "ForeArm", side + "Hand"], share)
        d, share = limb(v, [design[side + "UpLeg"], design[side + "Leg"], design[side + "Foot"], toe], marks["leg_radius"])
        # 군화는 휘면 안 된다: 발목 조금 위까지는 통째로 발 뼈를 따른다
        ankle = design[side + "Foot"][1]
        boot = 1.0 - smooth((y - (ankle + 0.07)) / 0.03)
        share[:, 2] = np.maximum(share[:, 2], boot)
        share[:, :2] *= ((1.0 - share[:, 2]) / np.maximum(share[:, :2].sum(axis=1), 1e-9))[:, None]
        dist[:, groups.index(side + "UpLeg")] = np.where(own, np.where(boot > 0.5, 0.0, d), np.inf)
        parts[side + "UpLeg"] = ([side + "UpLeg", side + "Leg", side + "Foot"], share)
    group_w = np.exp(-(dist - dist.min(axis=1, keepdims=True)) / WEIGHT_SOFTNESS)
    group_w /= group_w.sum(axis=1, keepdims=True)
    w = np.zeros((len(v), len(SKIN_BONES)))
    for i, group in enumerate(groups):
        if group in parts:
            names, share = parts[group]
            for k, bone in enumerate(names):
                w[:, SKIN_BONES.index(bone)] = group_w[:, i] * share[:, k]
        else:
            w[:, SKIN_BONES.index(group)] = group_w[:, i]
    for rule in rigid_rules:                               # 배낭처럼 휘면 안 되는 부분
        hit = where_mask(rule_points, None, rule["where"])       # 규칙의 좌표는 원본 모양 기준
        w[hit] = 0.0
        w[hit, SKIN_BONES.index(rule["bone"])] = 1.0
    order = np.argsort(-w, axis=1)[:, :4]
    top = np.take_along_axis(w, order, axis=1)
    top[top < 0.03] = 0.0
    top /= top.sum(axis=1, keepdims=True)
    return order.astype(np.int32), top.astype(np.float32)


def split_parts(v, f, parts, with_source=False):
    """떼었다 붙였다 할 부품(배낭 등)을 몸에서 잘라 낸다.
    부품이 붙어 있던 자리에는 구멍이 생기므로 가운데 점을 하나 찍어 부채꼴로 막는다.
    부품은 꼭짓점을 따로 가지게 해서, 크기를 바꿔도 몸이 따라 움직이지 않는다.
    반환: (꼭짓점, 삼각형, 삼각형마다 부품 번호(0 = 몸), 꼭짓점마다 부품 번호, 삼각형이 뚜껑인지)"""
    face_part = np.zeros(len(f), dtype=int)
    face_lid = np.zeros(len(f), dtype=bool)
    vertex_part = np.zeros(len(v), dtype=int)
    origin = v.copy()                                            # 부품 크기를 바꾸기 전의 좌표 (원본 메시와 겹친다)
    for number, part in enumerate(parts, start=1):
        count = len(v)
        taken = where_mask(v, None, part["where"])[f].all(axis=1) & (face_part == 0)
        if not taken.any():
            continue
        body = (face_part == 0) & ~taken
        cut = f[taken]
        cut_edges = np.concatenate([cut[:, [0, 1]], cut[:, [1, 2]], cut[:, [2, 0]]])
        body_edges = np.concatenate([f[body][:, [0, 1]], f[body][:, [1, 2]], f[body][:, [2, 0]]])
        rim = body_edges[np.isin(body_edges[:, 1] * count + body_edges[:, 0], cut_edges[:, 0] * count + cut_edges[:, 1])]
        graph = sparse.coo_matrix((np.ones(len(rim), dtype=bool), (rim[:, 0], rim[:, 1])), shape=(count, count))
        _, loop = csgraph.connected_components(graph, directed=False)
        new_v, new_f = [], []
        for label in np.unique(loop[rim[:, 0]]):                     # 구멍마다 뚜껑 하나
            edges = rim[loop[rim[:, 0]] == label]
            ring = np.unique(edges)
            # 뚜껑은 테두리 꼭짓점을 복사해서 쓴다. 몸과 꼭짓점을 같이 쓰면 법선이 섞여 부채꼴 줄무늬가 보인다
            lid = np.zeros(count, dtype=int)
            lid[ring] = count + len(new_v) + np.arange(len(ring))
            flat = v[ring].copy()
            axis = part.get("cap_axis", 2)
            flat[:, axis] = flat[:, axis].mean()                   # 절단면과 같은 방향으로 뚜껑을 편다.
            new_v.extend(flat)
            new_v.append(flat.mean(axis=0))
            new_f.append(np.stack([lid[edges[:, 1]], lid[edges[:, 0]], np.full(len(edges), count + len(new_v) - 1)], axis=1))
        used = np.unique(cut)                                         # 부품 꼭짓점 복사
        copy = v[used].copy()
        anchor = np.array(part.get("anchor", [0.0, copy[:, 1].mean(), copy[:, 2].max()]))
        copy = anchor + (copy - anchor) * np.array(part.get("scale", [1.0, 1.0, 1.0]))
        remap = np.zeros(count, dtype=int)
        remap[used] = count + len(new_v) + np.arange(len(used))
        f = f.copy()
        f[taken] = remap[cut]
        origin = np.concatenate([origin, np.array(new_v).reshape(-1, 3), v[used]])
        v = np.concatenate([v, np.array(new_v).reshape(-1, 3), copy])
        vertex_part = np.concatenate([vertex_part, np.zeros(len(new_v), dtype=int), np.full(len(used), number)])
        f = np.concatenate([f] + new_f)
        face_part = np.concatenate([np.where(taken, number, face_part)] + [np.zeros(len(x), dtype=int) for x in new_f])
        face_lid = np.concatenate([face_lid] + [np.ones(len(x), dtype=bool) for x in new_f])
        print("  부품 %s: 삼각형 %d개, 구멍 %d개를 막음" % (part["name"], int(taken.sum()), len(new_f)))
    used, inverse = np.unique(f, return_inverse=True)                # 안 쓰게 된 꼭짓점 정리
    if with_source:
        return v[used], inverse.reshape(-1, 3), face_part, vertex_part[used], face_lid, origin[used]
    return v[used], inverse.reshape(-1, 3), face_part, vertex_part[used], face_lid


def where_mask(p, normals, where):
    """조건 사전에 맞는 점을 고른다. 키는 '<값>_min' 또는 '<값>_max'.
    값: x, y, z = 위치(m) / ax = 좌우 대칭으로 본 |x| / nx, ny, nz = 표면이 향한 방향(-1 ~ 1)"""
    hit = np.ones(len(p), dtype=bool)
    for key, value in where.items():
        name, bound = key.rsplit("_", 1)
        if name.startswith("n"):
            data = normals[:, "xyz".index(name[1])]
        elif name.startswith("a"):
            data = np.abs(p[:, "xyz".index(name[1])])
        else:
            data = p[:, "xyz".index(name)]
        hit &= (data >= value) if bound == "min" else (data <= value)
    return hit


# ---------------------------------------------------------------- 그림에서 색 가져오기

def character_mask(path, view, edge_threshold=2.2):
    """스크린샷에서 캐릭터 영역을 뽑는다. 어두운 배경 + 검은 장비라 밝기만으로는 못 가른다.
    밝기 변화(가장자리)를 벽으로 삼아 테두리에서 배경을 채워 나가고, 남은 곳을 캐릭터로 본다."""
    rgb = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    g = cv2.GaussianBlur(rgb, (0, 0), 0.8)
    gx, gy = cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3)
    grad = np.sqrt((gx ** 2 + gy ** 2).sum(axis=2)) / 4.0
    wall = (grad > edge_threshold) | (rgb.mean(axis=2) > 60)
    wall = cv2.morphologyEx(wall.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)).astype(bool)
    lab, _ = ndi.label(~wall)
    border = set(lab[0, :]) | set(lab[-1, :]) | set(lab[:, 0]) | set(lab[:, -1])
    border.discard(0)
    fg = ndi.binary_fill_holes(~np.isin(lab, list(border)))
    fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)).astype(bool)
    fg = largest(fg)
    # 발밑 그림자와 바닥 선: 발 높이의 행은 정강이 폭(+발끝 여유)까지만 남긴다
    ys, xs = np.where(fg)
    y1, h = ys.max(), ys.max() - ys.min()
    cols = np.where(fg[int(y1 - 0.26 * h):int(y1 - 0.15 * h)].any(axis=0))[0]
    back, toe = 0.035 * h, 0.13 * h
    bottom = int(y1 - 0.14 * h)
    fg[bottom:, :max(0, int(cols.min() - (toe if TOE_SIDE[view] < 0 else back)))] = False
    fg[bottom:, int(cols.max() + (toe if TOE_SIDE[view] > 0 else back)) + 1:] = False
    return rgb / 255.0, largest(fg)


def largest(mask):
    lab, n = ndi.label(mask)
    return lab == (1 + int(np.argmax(ndi.sum(mask, lab, range(1, n + 1)))))


def fit_view(mask, silhouette, size):
    """그림 좌표 (u, v) → 정사영 화면 좌표 (sx*u + tx, sy*v + ty). 겹침(IoU)이 최대가 되게 맞춘다."""
    ys, xs = np.where(mask)
    u0, u1, v0, v1 = xs.min(), xs.max(), ys.min(), ys.max()
    ys, xs = np.where(silhouette)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    sx, sy = (x1 - x0) / (u1 - u0), (y1 - y0) / (v1 - v0)
    start = np.array([sx, sy, x0 - sx * u0, y0 - sy * v0])
    m8 = mask.astype(np.uint8) * 255

    def overlap(p):
        warped = cv2.warpAffine(m8, np.array([[p[0], 0, p[2]], [0, p[1], p[3]]]), (size, size)) > 127
        return (warped & silhouette).sum() / max((warped | silhouette).sum(), 1)

    simplex = start + np.vstack([np.zeros(4), np.diag([0.02, 0.02, 4, 4])])
    result = optimize.minimize(lambda p: -overlap(p), start, method="Nelder-Mead",
                               options={"xatol": 0.01, "fatol": 1e-5, "initial_simplex": simplex})
    return result.x, overlap(result.x)


def project_colors(points, normals, full_v, full_f, config, base_dir, center, extent):
    """표면의 점마다 네 방향 그림 중 정면으로 보이는 것에서 색을 가져온다. 반환: (색 Nx3, 색을 받았는지 N)"""
    size = 768
    acc, wsum = np.zeros((len(points), 3)), np.zeros(len(points))
    for view, rel in config["views"].items():
        rgb, mask = character_mask(os.path.join(base_dir, rel), view)
        _, zbuf = render(full_v, full_f, view, center, extent, size=size, count=6_000_000)
        silhouette = ndi.binary_closing(np.isfinite(zbuf), iterations=2)
        nearest = ndi.maximum_filter(np.where(np.isfinite(zbuf), zbuf, -9.0), size=5)
        p, score = fit_view(mask, silhouette, size)
        print("  %-5s 그림과 메시 윤곽의 겹침 %.3f" % (view, score))
        right, up, toward = VIEWS[view]
        q = points - center
        px = ((q @ right) / extent * 0.5 + 0.5) * (size - 1)
        py = (0.5 - (q @ up) / extent * 0.5) * (size - 1)
        ix = np.clip(np.round(px).astype(int), 0, size - 1)
        iy = np.clip(np.round(py).astype(int), 0, size - 1)
        visible = (q @ toward) >= nearest[iy, ix] - 0.03
        facing = normals @ toward
        u, w_ = (px - p[2]) / p[0], (py - p[3]) / p[1]
        inner = ndi.binary_erosion(mask, iterations=2).astype(np.float32)   # 배경이 묻지 않게 테두리는 버린다
        inside = ndi.map_coordinates(inner, [w_, u], order=1, mode="constant") > 0.99
        cols = np.stack([ndi.map_coordinates(rgb[:, :, c], [w_, u], order=1, mode="nearest") for c in range(3)], axis=1)
        weight = np.where(visible & inside & (facing > 0.30), np.clip(facing, 0, 1) ** 3, 0.0)
        acc += cols * weight[:, None]
        wsum += weight
    known = wsum > 0
    color = np.zeros((len(points), 3))
    color[known] = acc[known] / wsum[known][:, None]
    if not known.all():                                      # 어느 그림에서도 안 보인 곳은 가까운 표면의 색
        _, near = cKDTree(points[known]).query(points[~known])
        color[~known] = color[known][near]
    return color, known



def tone_field(full_v, full_f, color, known, threshold, stiffness=40.0, fidelity=0.15):
    """밝은 색일 가능성(0~1)을 줄이기 전 메시의 꼭짓점마다 구한다.
    그림과 메시는 윤곽이 몇 mm씩 어긋나서, 투영한 색을 그대로 쓰면 끈과 주머니의 테두리가 번진다.
    그래서 색을 표면을 따라 퍼뜨리되, 오목하게 꺾인 곳(장비와 옷이 만나는 틈)은 넘어가지 못하게 한다.
    그러면 틈으로 둘러싸인 조각(주머니 하나, 끈 하나)이 통째로 한 색이 되고, 색의 경계가 형상의 틈에 맞는다."""
    from scipy.sparse import linalg
    n = vertex_normals(full_v, full_f)
    edges = np.unique(np.sort(np.concatenate([full_f[:, [0, 1]], full_f[:, [1, 2]], full_f[:, [2, 0]]]), axis=1), axis=0)
    count = len(full_v)
    link = sparse.coo_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(count, count))
    link = (link + link.T).tocsr()
    degree = np.asarray(link.sum(axis=1)).ravel()
    for _ in range(2):                                           # 표면 추출이 남긴 잔물결을 눌러 준다
        n = n + link @ n / degree[:, None]
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-20
    span = full_v[edges[:, 1]] - full_v[edges[:, 0]]
    bend = ((n[edges[:, 1]] - n[edges[:, 0]]) * span).sum(axis=1) / ((span ** 2).sum(axis=1) + 1e-12)   # 음수 = 오목
    flow = np.exp(-(np.clip(-bend, 0, None) / stiffness) ** 2) + 1e-4
    lap = sparse.coo_matrix((flow, (edges[:, 0], edges[:, 1])), shape=(count, count))
    lap = (lap + lap.T).tocsr()
    lap = sparse.diags(np.asarray(lap.sum(axis=1)).ravel()) - lap
    seen = known.astype(float) * fidelity
    target = (color.mean(axis=1) > threshold).astype(float)
    value, _ = linalg.cg(lap + sparse.diags(seen + 1e-9), seen * target, x0=target, maxiter=600, rtol=1e-5)
    return np.clip(value, 0, 1)


def two_tone(points, normals, color, known, config, texel_area, forced=None, field=None):
    """투영한 색에는 그림의 그림자·반사광·번짐이 섞여 있다. 밝기로 두 가지 색으로 나누고 얼룩을 정리한다.
    반환: (밝은 색인지 N, 밝은 색 비율)"""
    palette = config["palette"]
    tree = cKDTree(points)
    _, near = tree.query(points, k=41, workers=-1)             # 가까운 칸 40개 = 반지름 약 6~7mm
    lum = color.mean(axis=1)
    lum = lum[near[:, :9]].mean(axis=1)                        # 점처럼 튄 값 누그러뜨리기
    light = lum > palette["threshold"] if field is None else field > 0.5
    for _ in range(2):                                         # 이웃 다수결: 가는 선과 점을 지운다
        share = light[near].mean(axis=1)
        light = np.where(share > 0.62, True, np.where(share < 0.38, False, light))
    # 작은 섬 지우기: 같은 색끼리 이어진 덩어리가 min_patch_cm2보다 작으면 주변 색으로 바꾼다
    limit = config.get("min_patch_cm2", 6.0) / (texel_area * 1e4)
    close = near[:, 1:9]
    same = (light[close] == light[:, None]).ravel()
    rows = np.repeat(np.arange(len(points)), 8)[same]
    graph = sparse.coo_matrix((np.ones(len(rows), dtype=bool), (rows, close.ravel()[same])), shape=(len(points),) * 2)
    _, label = csgraph.connected_components(graph, directed=False)
    small = np.bincount(label)[label] < limit
    light[small] = ~light[small]
    # 고리 규칙: 팔처럼 한 방향으로 뻗은 부위는 축을 따라 얇게 썰어, 조각마다 한 가지 색으로 칠한다.
    # 그림 4장에 안 찍힌 면(팔 위·아래)의 얼룩이 사라지고 띠가 한 바퀴 이어진다.
    for rule in config.get("rings", []):
        region = where_mask(points, normals, rule["where"])
        coord = points[:, "xyz".index(rule["axis"])]
        slot = np.floor(coord / rule.get("step", 0.008)).astype(int)
        for value in np.unique(slot[region]):
            ring = region & (slot == value)
            seen = ring & known
            if seen.sum() >= 5:
                light[ring] = light[seen].mean() > 0.5
    for rule in config.get("paint", []):                       # 손으로 정한 칠
        hit = where_mask(points, normals, rule["where"])
        light[hit] = rule["tone"] == "light"
    if forced is not None:                                     # 부품에 정해 둔 색
        light = np.where(forced >= 0, forced == 1, light)
    return light, float(light.mean())


def surface_relief(v, f, neighbours=48):
    """꼭짓점마다 (오목한 정도, 볼록한 정도), 각각 0~1. 이웃 점들이 접평면보다 위에 있으면 오목(가려진 곳),
    아래에 있으면 볼록(모서리)이다. 줄이기 전의 촘촘한 메시에서 재므로 로우폴리에서 사라진 굴곡이 남는다."""
    n = vertex_normals(v, f)
    dist, index = cKDTree(v).query(v, k=neighbours + 1, workers=-1)
    dist, index = dist[:, 1:], index[:, 1:]
    rise = ((v[index] - v[:, None, :]) * n[:, None, :]).sum(axis=2) / (dist + 1e-9)   # 올려다보는 각도의 sin
    return np.clip(rise, 0, None).mean(axis=1), np.clip(-rise, 0, None).mean(axis=1)


def shade(light, points, full_v, full_f, config):
    """두 가지 색 위에 굴곡을 입힌다: 오목한 곳은 어둡게(틈, 주름), 볼록한 모서리는 조금 밝게."""
    palette, look = config["palette"], config.get("shading", {})
    fine_hollow, fine_ridge = surface_relief(full_v, full_f)              # 작은 굴곡 (주머니 테두리, 끈)
    coarse = np.arange(0, len(full_v), 7)                                  # 큰 굴곡 (겨드랑이, 다리 사이)
    used, inverse = np.unique(coarse, return_inverse=True)
    wide_tree = cKDTree(full_v[used])
    dist, index = wide_tree.query(full_v[used], k=49, workers=-1)
    normal = vertex_normals(full_v, full_f)[used]
    rise = ((full_v[used][index[:, 1:]] - full_v[used][:, None, :]) * normal[:, None, :]).sum(axis=2) / (dist[:, 1:] + 1e-9)
    wide_hollow = np.clip(rise, 0, None).mean(axis=1)
    _, near = cKDTree(full_v).query(points, k=4, workers=-1)              # 텍스처 칸 → 가까운 원본 꼭짓점 4개
    _, near_wide = wide_tree.query(points, k=4, workers=-1)
    hollow = fine_hollow[near].mean(axis=1) * look.get("fine", 1.6) + wide_hollow[near_wide].mean(axis=1) * look.get("wide", 1.4)
    ridge = fine_ridge[near].mean(axis=1)
    dim = 1.0 - np.clip(hollow - look.get("flat", 0.10), 0.0, look.get("max_dim", 0.55))
    base = np.where(light[:, None], np.array(palette["light"]), np.array(palette["dark"]))
    lift = np.clip(ridge - look.get("flat", 0.10), 0.0, 0.5) * np.where(light, 0.0, look.get("edge", 0.35))
    return base * dim[:, None] + lift[:, None]



# ---------------------------------------------------------------- 노멀맵 굽기

def vertex_tangents(p, n, uv, f):
    """꼭짓점마다 접선 (x, y, z, w). 접선은 텍스처의 오른쪽(+u), 종접선 = cross(법선, 접선) * w 는 텍스처의 위쪽(-v).
    Godot과 glTF가 쓰는 규칙(OpenGL식 노멀맵)이다. build_charkit.gd가 이 값을 그대로 메시에 넣는다."""
    e1, e2 = p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]
    d1, d2 = uv[f[:, 1]] - uv[f[:, 0]], uv[f[:, 2]] - uv[f[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    det = np.where(np.abs(det) < 1e-14, 1e-14, det)
    dpdu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / det[:, None]
    dpdv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / det[:, None]
    area = np.linalg.norm(np.cross(e1, e2), axis=1, keepdims=True)
    dpdu *= area / (np.linalg.norm(dpdu, axis=1, keepdims=True) + 1e-20)
    dpdv *= area / (np.linalg.norm(dpdv, axis=1, keepdims=True) + 1e-20)
    tan, up = np.zeros_like(p), np.zeros_like(p)
    for i in range(3):
        np.add.at(tan, f[:, i], dpdu)
        np.add.at(up, f[:, i], -dpdv)
    tan -= n * (tan * n).sum(axis=1, keepdims=True)
    length = np.linalg.norm(tan, axis=1, keepdims=True)
    spare = np.cross(n, np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]))   # UV가 찌그러진 곳의 대비책
    tan = np.where(length > 1e-12, tan / (length + 1e-20), spare / np.linalg.norm(spare, axis=1, keepdims=True))
    sign = np.where((np.cross(n, tan) * up).sum(axis=1) < 0, -1.0, 1.0)
    return np.concatenate([tan, sign[:, None]], axis=1)


def bake_normals(texel_p, texel_frame, full_v, full_f, to_game, samples=1_500_000, seed=3, facet=None, facet_mix=None):
    """텍스처 칸마다, 줄이기 전 메시의 표면 방향을 로우폴리의 접선 공간 값으로 적는다 (노멀맵).
    texel_p = 칸의 원본 좌표, texel_frame = (접선, 종접선, 법선) 각 Nx3 (게임 모양 기준),
    to_game(좌표, 법선) = 원본 모양의 법선을 게임 모양(다리 늘이기, 부품 크기)에 맞게 돌리는 함수."""
    rng = np.random.default_rng(seed)
    a, b, c = full_v[full_f[:, 0]], full_v[full_f[:, 1]], full_v[full_f[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    pick = rng.choice(len(full_f), size=samples, p=area / area.sum())
    r1, r2 = rng.random(samples), rng.random(samples)
    root = np.sqrt(r1)
    w = np.stack([1 - root, root * (1 - r2), root * r2], axis=1)
    tri = full_f[pick]
    dense_p = (full_v[tri] * w[:, :, None]).sum(axis=1)
    dense_n = (vertex_normals(full_v, full_f)[tri] * w[:, :, None]).sum(axis=1)
    dist, near = cKDTree(dense_p).query(texel_p, k=6, workers=-1)
    weight = np.exp(-(dist / (dist[:, :1] + 0.0015)) ** 2)
    high = (dense_n[near] * weight[:, :, None]).sum(axis=1)
    high /= np.linalg.norm(high, axis=1, keepdims=True) + 1e-20
    if facet is not None:                                          # 각진 면을 섞는다 (facet_mix = 칸마다 0~1)
        high = high * (1.0 - facet_mix[:, None]) + facet * facet_mix[:, None]
    high = to_game(texel_p, high)
    high /= np.linalg.norm(high, axis=1, keepdims=True) + 1e-20
    tangent, bitangent, normal = texel_frame
    frame = np.stack([tangent, bitangent, normal], axis=2)                 # 열이 T, B, N
    frame += np.eye(3)[None] * 1e-6
    code = np.linalg.solve(frame, high[:, :, None])[:, :, 0]
    code[:, 2] = np.clip(code[:, 2], 0.15, None)                           # 뒤집힌 방향은 쓰지 않는다
    code[:, :2] = np.clip(code[:, :2], -2.5, 2.5)
    code /= np.linalg.norm(code, axis=1, keepdims=True)
    return code


# ---------------------------------------------------------------- 텍스처 굽기

def rasterize_uv(uv, f, size):
    """텍스처의 칸마다 어느 삼각형의 어디인지 적는다. 반환: (삼각형 번호 HxW, 무게중심 좌표 HxWx3)"""
    tri_of = np.full((size, size), -1, dtype=np.int32)
    bary = np.zeros((size, size, 3), dtype=np.float32)
    pts = uv * size - 0.5
    for t, (i0, i1, i2) in enumerate(f):
        a, b, c = pts[i0], pts[i1], pts[i2]
        x0, x1 = int(np.floor(min(a[0], b[0], c[0]))), int(np.ceil(max(a[0], b[0], c[0])))
        y0, y1 = int(np.floor(min(a[1], b[1], c[1]))), int(np.ceil(max(a[1], b[1], c[1])))
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        det = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(det) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / det
        w1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / det
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        tri_of[gy[inside], gx[inside]] = t
        bary[gy[inside], gx[inside]] = np.stack([w0[inside], w1[inside], w2[inside]], axis=1)
    return tri_of, bary


# ---------------------------------------------------------------- 전체 흐름

def main():
    import fast_simplification
    import trimesh
    import xatlas

    name = sys.argv[1]
    config = json.load(open(os.path.join(HERE, "characters", name + ".json"), encoding="utf-8"))
    out_dir = os.path.join(HERE, "out", name)
    os.makedirs(out_dir, exist_ok=True)
    skeleton = json.load(open(os.path.join(HERE, "xbot_rest.json")))["bones"]
    rest = {b["name"]: np.array(b["rest"]) for b in skeleton}
    parents = {b["name"]: b["parent"] for b in skeleton}

    print("[1] 메시 정리")
    source = trimesh.load(os.path.join(HERE, config["source_mesh"]), force="mesh", process=False)
    v, f, pieces = clean(np.asarray(source.vertices, dtype=np.float64), np.asarray(source.faces, dtype=np.int64))
    print("  원본 삼각형 %d → 정리 후 %d (조각 %d개 중 가장 큰 것만)" % (len(source.faces), len(f), pieces))
    height = config["height"]
    source_height = config.get("source_height", height)        # where 조건의 좌표는 이 키로 맞춘 원본 모양 기준이다
    scale = source_height / (v[:, 1].max() - v[:, 1].min())
    v = v * scale
    v[:, 1] -= v[:, 1].min()
    v[:, 0] -= 0.5 * (v[:, 0].min() + v[:, 0].max())
    shin = v[(v[:, 1] > 0.12 * source_height) & (v[:, 1] < 0.2 * source_height)]
    v[:, 2] -= 0.5 * (shin[:, 2].min() + shin[:, 2].max())      # 앞뒤 중심은 정강이 기준
    full_v, full_f = v, f
    low_v, low_f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=config["triangles"])
    low_v, low_f, _ = clean(np.asarray(low_v, dtype=np.float64), np.asarray(low_f, dtype=np.int64))
    a, b, c = low_v[low_f[:, 0]], low_v[low_f[:, 1]], low_v[low_f[:, 2]]
    if np.einsum("ij,ij->", a, np.cross(b, c)) < 0:             # 부피가 음수면 삼각형이 뒤집혀 있다
        low_f, full_f = low_f[:, ::-1].copy(), full_f[:, ::-1].copy()
        print("  삼각형 방향이 반대라 뒤집음")
    print("  크기 배율 %.4f, 삼각형 %d → %d" % (scale, len(full_f), len(low_f)))
    parts = config.get("parts", [])
    low_v, low_f, face_part, vertex_part, face_lid, origin_v = split_parts(low_v, low_f, parts, with_source=True)

    # 모양 바꾸기: 다리(군화 위 ~ 가랑이)만 세로로 늘인 뒤 전체를 게임 키에 맞춘다.
    # 색은 원본 모양(그림과 같은 모양)에서 가져오므로, 원본 좌표(low_v, full_v)는 그대로 두고 따로 만든다.
    source_marks = estimate_landmarks(full_v, source_height)
    legs = config.get("reshape", {}).get("legs", 1.0)
    stretch_from = config.get("reshape", {}).get("from", 0.10 * source_height)
    stretch_to = source_marks["hip"][1] - 0.045 * source_height
    shrink = height / (source_height + (stretch_to - stretch_from) * (legs - 1.0))

    def reshape(points):
        y = points[:, 1]
        moved = points.copy()
        moved[:, 1] = np.where(y < stretch_from, y, np.where(y < stretch_to, stretch_from + (y - stretch_from) * legs, y + (stretch_to - stretch_from) * (legs - 1.0)))
        return moved * shrink

    game_v = reshape(low_v)
    print("  다리 %.2f배 (높이 %.2f ~ %.2fm 구간), 전체 %.3f배 → 키 %.2fm" % (legs, stretch_from, stretch_to, shrink, height))

    print("[2] 관절과 뼈대 비율")
    marks = estimate_landmarks(reshape(full_v), height)
    print("  자동 추정:", json.dumps(marks))
    marks.update(config.get("landmarks", {}))
    print("  사용 값  :", json.dumps(marks))
    rig, design = build_rig(rest, parents, marks)
    print("  뼈 크기 %s" % rig["bone_scale"])
    print("  뼈 이동 %s" % rig["bone_shift"])
    print("  골반 높이 배율 %.3f, 보폭 배율 %.3f" % (rig["hips_height_scale"], rig["stride_scale"]))

    print("[3] 뼈 가중치")
    bones, weights = skin_weights(game_v, design, marks, config.get("rigid", []), low_v)
    for number, part in enumerate(parts, start=1):              # 부품은 뼈 하나에 통째로 붙는다
        if "bone" in part:
            bones[vertex_part == number] = [SKIN_BONES.index(part["bone"]), 0, 0, 0]
            weights[vertex_part == number] = [1.0, 0.0, 0.0, 0.0]
    main_bone = bones[np.arange(len(bones)), np.argmax(weights, axis=1)]
    print("  뼈별 꼭짓점 수:", {SKIN_BONES[i]: int((main_bone == i).sum()) for i in range(len(SKIN_BONES))})

    print("[4] UV 펼치기와 텍스처 굽기")
    order = np.argsort(face_part, kind="stable")                # 부품별로 삼각형을 모아 둔다
    low_f, face_part, face_lid = low_f[order], face_part[order], face_lid[order]
    atlas = xatlas.Atlas()
    atlas.add_mesh(game_v.astype(np.float32), low_f.astype(np.uint32))
    pack = xatlas.PackOptions()
    pack.padding = 3
    pack.resolution = config["texture_size"]
    atlas.generate(pack_options=pack)
    mapping, uv_f, uv = atlas[0]
    uv_f = uv_f.astype(np.int64)
    assert np.array_equal(mapping[uv_f], low_f), "xatlas가 삼각형 순서를 바꿨다"
    positions, bones, weights = game_v[mapping], bones[mapping], weights[mapping]
    normals = vertex_normals(game_v, low_f)[mapping]
    source_positions, source_normals = low_v[mapping], vertex_normals(low_v, low_f)[mapping]
    size = config["texture_size"]
    tri_of, bary = rasterize_uv(uv, uv_f, size)
    filled = tri_of >= 0
    corners = uv_f[tri_of[filled]]
    b = bary[filled][:, :, None]
    texel_p = (source_positions[corners] * b).sum(axis=1)      # 텍스처 칸의 원본 좌표
    texel_color_p = (origin_v[mapping][corners] * b).sum(axis=1)   # 부품 크기를 바꾸기 전 좌표 (원본 메시 표면 위)
    texel_n = (source_normals[corners] * b).sum(axis=1)
    texel_n /= np.linalg.norm(texel_n, axis=1, keepdims=True) + 1e-20
    source_center, source_extent = np.array([0.0, source_height * 0.5, 0.0]), source_height * 0.57
    center, extent = np.array([0.0, height * 0.5, 0.0]), height * 0.57
    field = None
    if config.get("snap_colors", True):
        # 색은 줄이기 전 메시의 꼭짓점에서 정하고(형상의 틈에 맞춘다), 텍스처 칸은 가까운 꼭짓점의 값을 받는다
        vertex_color, vertex_known = project_colors(full_v, vertex_normals(full_v, full_f), full_v, full_f, config, HERE, source_center, source_extent)
        tone = tone_field(full_v, full_f, vertex_color, vertex_known, config["palette"]["threshold"],
                          config.get("snap_stiffness", 40.0), config.get("snap_fidelity", 0.15))
        dist, near = cKDTree(full_v).query(texel_color_p, k=3, workers=-1)
        weight = 1.0 / (dist + 1e-4)
        field = (tone[near] * weight).sum(axis=1) / weight.sum(axis=1)
        raw = np.repeat(field[:, None], 3, axis=1)
        known = vertex_known[near[:, 0]]
    else:
        raw, known = project_colors(texel_p, texel_n, full_v, full_f, config, HERE, source_center, source_extent)
    print("  텍스처 칸 %d개 중 그림에서 직접 색을 받은 비율 %.1f%%" % (len(raw), known.mean() * 100))
    a, b, c = positions[uv_f[:, 0]], positions[uv_f[:, 1]], positions[uv_f[:, 2]]
    texel_area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1).sum() / len(texel_p)   # 칸 하나가 덮는 넓이(m²)
    forced = np.full(len(texel_p), -1)
    for number, part in enumerate(parts, start=1):
        if "tone" in part:
            forced[face_part[tri_of[filled]] == number] = int(part["tone"] == "light")
    lid = face_lid[tri_of[filled]]                              # 뚜껑은 어두운 색 한 가지로 (굴곡 음영도 넣지 않는다)
    forced[lid] = 0
    light, share = two_tone(texel_p, texel_n, raw, known, config, texel_area, forced, field)
    print("  밝은 색 비율 %.1f%%, 칸 하나 %.1f mm²" % (share * 100, texel_area * 1e6))
    final = shade(light, texel_color_p, full_v, full_f, config)
    final[lid] = config["palette"]["dark"]
    texture = np.zeros((size, size, 3))
    texture[filled] = final
    _, nearest = ndi.distance_transform_edt(~filled, return_indices=True)   # 빈 칸은 가장 가까운 색으로 (이음매 번짐 방지)
    texture = texture[nearest[0], nearest[1]]
    Image.fromarray((np.clip(texture, 0, 1) * 255).astype(np.uint8)).save(os.path.join(out_dir, "albedo.png"))   # 팔레트 값 = 화면에 보이는 색(sRGB)

    # 노멀맵: 줄이기 전 메시의 굴곡을 로우폴리 표면에 적어, 주머니·끈·헬멧의 모서리를 빛으로 되살린다
    tangents = vertex_tangents(positions, normals, uv, uv_f)
    bitangents = np.cross(normals, tangents[:, :3]) * tangents[:, 3:4]
    bw = bary[filled][:, :, None]
    frame = []
    for field in (tangents[:, :3], bitangents, normals):
        value = (field[corners] * bw).sum(axis=1)
        frame.append(value / (np.linalg.norm(value, axis=1, keepdims=True) + 1e-20))
    texel_part = face_part[tri_of[filled]]

    def to_game(points, direction):                              # 모양을 바꾼 만큼 법선도 돌린다 (늘인 축은 눕는다)
        turned = direction.copy()
        band = (points[:, 1] >= stretch_from) & (points[:, 1] < stretch_to)
        turned[band, 1] /= legs
        for number, part in enumerate(parts, start=1):
            turned[texel_part == number] /= np.array(part.get("scale", [1.0, 1.0, 1.0]))
        return turned

    facet_normal = None
    facets = config.get("facets")
    if facets:
        # 각진 면: 밝은 천은 삼각형이 큼직한 메시의 면 방향을 받아, 로우폴리 특유의 각진 면으로 보이게 한다
        coarse_v, coarse_f = fast_simplification.simplify(full_v.astype(np.float32), full_f.astype(np.int32), target_count=facets["triangles"])
        coarse_v, coarse_f = np.asarray(coarse_v, dtype=np.float64), np.asarray(coarse_f, dtype=np.int64)
        a3, b3, c3 = coarse_v[coarse_f[:, 0]], coarse_v[coarse_f[:, 1]], coarse_v[coarse_f[:, 2]]
        face_n = np.cross(b3 - a3, c3 - a3)
        area = np.linalg.norm(face_n, axis=1)
        face_n /= area[:, None] + 1e-20
        rng = np.random.default_rng(5)
        pick = rng.choice(len(coarse_f), size=600_000, p=area / area.sum())
        r1, r2 = rng.random(len(pick)), rng.random(len(pick))
        root = np.sqrt(r1)
        spot = a3[pick] * (1 - root)[:, None] + b3[pick] * (root * (1 - r2))[:, None] + c3[pick] * (root * r2)[:, None]
        _, hit = cKDTree(spot).query(texel_color_p, workers=-1)
        facet_normal = face_n[pick[hit]]
    code = bake_normals(texel_color_p, frame, full_v, full_f, to_game, facet=facet_normal,
                        facet_mix=np.where(light, facets.get("mix", 0.85), 0.0) if facets else None)
    code[lid] = [0.0, 0.0, 1.0]
    strength = config.get("normal_strength", 1.0)
    if strength != 1.0:
        code[:, :2] *= strength
        code /= np.linalg.norm(code, axis=1, keepdims=True)
    normal_map = np.zeros((size, size, 3))
    normal_map[filled] = code * 0.5 + 0.5
    normal_map = normal_map[nearest[0], nearest[1]]
    Image.fromarray((np.clip(normal_map, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out_dir, "normal.png"))
    # 거칠기: 밝은 천은 거칠게, 어두운 장비는 조금 매끈하게 (반사광이 생긴다)
    gloss = config.get("roughness", {"light": 0.9, "dark": 0.55})
    rough_map = np.zeros((size, size))
    rough_map[filled] = np.where(light, gloss["light"], gloss["dark"])
    rough_map = cv2.GaussianBlur(rough_map[nearest[0], nearest[1]], (0, 0), 1.0)
    Image.fromarray((np.clip(rough_map, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out_dir, "roughness.png"))
    print("  노멀맵과 거칠기 맵 저장 (%dx%d)" % (size, size))

    print("[5] 저장")
    with open(os.path.join(out_dir, "mesh.bin"), "wb") as fh:
        for array, kind in ((positions, "<f4"), (normals, "<f4"), (tangents, "<f4"), (uv, "<f4"), (bones, "<i4"), (weights, "<f4"), (uv_f, "<i4")):
            fh.write(np.ascontiguousarray(array).astype(kind).tobytes())
    meta = {
        "name": name,
        "vertex_count": int(len(positions)),
        "triangle_count": int(len(uv_f)),
        "layout": "positions f32x3, normals f32x3, tangents f32x4, uv f32x2, bones i32x4, weights f32x4, indices i32x3",
        "maps": ["albedo.png", "normal.png", "roughness.png"],
        "bones": SKIN_BONES,
        "height": height,
        "parts": [{"name": label, "first": int(np.searchsorted(face_part, number)), "count": int((face_part == number).sum())}
                  for number, label in enumerate(["body"] + [part["name"] for part in parts])],
        "landmarks": marks,
        "rig": rig,
        "design_joints": {k: [round(float(x), 4) for x in p] for k, p in design.items() if "Hand" not in parents[k]},
    }
    json.dump(meta, open(os.path.join(out_dir, "mesh.json"), "w", encoding="utf-8"), indent=2, ensure_ascii=False)
    # 미리보기: 윗줄 = 텍스처를 입힌 모습, 아랫줄 = 꼭짓점이 따르는 뼈(색으로 구분) + 뼈대
    views = ("front", "left", "back", "right", "top")
    hue = np.array([[(i * 0.61803) % 1.0, 0.75, 1.0] for i in range(len(SKIN_BONES))], dtype=np.float32)
    bone_rgb = cv2.cvtColor((hue * [179, 255, 255]).astype(np.uint8)[None], cv2.COLOR_HSV2RGB)[0] / 255.0
    vcolor = (bone_rgb[bones] * weights[:, :, None]).sum(axis=1)
    sheet = Image.new("RGB", (512 * len(views), 1024))
    for i, view in enumerate(views):
        sheet.paste(Image.fromarray(render(positions, uv_f, view, center, extent, uv=uv, texture=texture, normal_map=normal_map,
                                           tangents=tangents, vnormals=normals, rough_map=rough_map)[0]), (512 * i, 0))
        tile = render(positions, uv_f, view, center, extent, vcolor=vcolor)[0]
        sheet.paste(Image.fromarray(draw_skeleton(np.ascontiguousarray(tile), design, parents, view, center, extent)), (512 * i, 512))
    sheet.save(os.path.join(out_dir, "preview.png"))
    if "--big" in sys.argv:                                      # 큰 확인용 그림: 노멀맵 없음 / 있음
        for label, extra in (("flat", {}), ("lit", dict(normal_map=normal_map, tangents=tangents, vnormals=normals, rough_map=rough_map))):
            tiles = [render(positions, uv_f, view, center, extent, size=900, count=9_000_000, uv=uv, texture=texture, **extra)[0]
                     for view in ("front", "left", "back")]
            Image.fromarray(np.concatenate(tiles, axis=1)).save(os.path.join(out_dir, "big_%s.png" % label))
    print("  꼭짓점 %d, 삼각형 %d → %s" % (len(positions), len(uv_f), out_dir))


if __name__ == "__main__":
    main()
