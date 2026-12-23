#!/usr/bin/env python3
"""군인 몸을 한 덩어리의 매끈한 메시로 빚는다.

방법
  1. 몸의 각 부분을 "거리 함수"(그 도형 표면까지의 거리)로 적는다. 캡슐, 둥근 상자, 타원체.
  2. 도형들을 부드럽게 합친다(smooth union). 맞닿는 곳이 각지지 않고 녹아 붙는다.
  3. 거리가 0인 면을 따라 삼각형 표면을 뽑는다(marching cubes).
  4. 꼭짓점마다 색(가까운 도형의 색)과 뼈 가중치(가까운 뼈)를 계산한다.

입력   tools/soldier_mesh/skeleton.json   (godot --script res://tools/dump_skeleton.gd 로 만든다)
출력   tools/soldier_mesh/soldier_mesh.bin, soldier_mesh.json   (tools/build_character.gd가 읽는다)
실행   python3 tools/make_soldier_mesh.py        (numpy, scikit-image 필요)

좌표는 설계 자세의 모델 공간이다: 왼쪽 +X, 위 +Y, 앞 +Z, 단위 m.
다리 부품은 "똑바로 선 다리" 좌표로 적으면 설계 자세(다리 벌림)로 자동 변환된다.
"""
import json
import math
import os
import sys

import numpy as np
from skimage import measure

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "soldier_mesh")

VOXEL = 0.010          # 격자 간격(m). 작을수록 곱고 삼각형이 많아진다
BODY_BLEND = 0.045     # 몸끼리 녹아 붙는 폭(m)
GEAR_BLEND = 0.014     # 장비가 몸에 붙는 폭(m). 작게 두면 경계가 또렷하다
COLOR_SOFTNESS = 0.003  # 색 경계의 번짐 폭(m)
WEIGHT_SOFTNESS = 0.022  # 관절에서 뼈 가중치가 섞이는 폭(m)

# 색상표 (tools/build_character.gd의 PALETTE와 같은 값)
PALETTE = {
    "fatigue": (0.70, 0.72, 0.68),
    "vest": (0.24, 0.29, 0.22),
    "pouch": (0.46, 0.41, 0.29),
    "helmet": (0.30, 0.35, 0.27),
    "dark": (0.10, 0.10, 0.11),
    "mask": (0.18, 0.18, 0.19),
    "accent": (0.90, 0.50, 0.15),
}

data = json.load(open(os.path.join(OUT_DIR, "skeleton.json")))
J = {b["name"]: np.array(b["design"]) for b in data["bones"]}
SPREAD = math.radians(data["leg_spread_deg"])


def v(x, y, z):
    return np.array([x, y, z], dtype=np.float64)


# ---------------------------------------------------------------- 거리 함수

def sd_capsule(p, a, b, ra, rb=None):
    """a에서 b로 가는 캡슐. 양 끝 반지름이 다르면 점점 가늘어진다."""
    rb = ra if rb is None else rb
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0.0, 1.0)
    closest = a + t[:, None] * ab
    return np.linalg.norm(p - closest, axis=1) - (ra + (rb - ra) * t)


def sd_box(p, center, half, round_radius):
    """모서리를 둥글린 상자. half는 둥글림을 포함한 절반 크기."""
    inner = np.maximum(np.array(half) - round_radius, 0.001)
    q = np.abs(p - center) - inner
    outside = np.linalg.norm(np.maximum(q, 0.0), axis=1)
    inside = np.minimum(np.max(q, axis=1), 0.0)
    return outside + inside - round_radius


def sd_ellipsoid(p, center, radii):
    radii = np.array(radii)
    k = np.linalg.norm((p - center) / radii, axis=1)
    return (k - 1.0) * radii.min()


def smooth_min(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


# ---------------------------------------------------------------- 부품 목록

class Part:
    def __init__(self, name, color, bones, fn, gear=False, frame=None):
        self.name = name      # 설명용 이름
        self.color = color    # PALETTE의 키
        self.bones = bones    # 이 부품의 표면이 따라갈 수 있는 뼈들
        self.fn = fn          # 거리 함수 (N×3 점 → N 거리)
        self.gear = gear      # True면 장비: 몸에 살짝만 녹아 붙는다
        self.frame = frame    # "L"/"R"이면 똑바로 선 다리 좌표로 적은 부품

    def distance(self, p):
        return self.fn(to_leg_frame(p, self.frame) if self.frame else p)


def leg_rotation(side):
    angle = SPREAD if side == "L" else -SPREAD
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def to_leg_frame(p, side):
    """설계 자세의 점을 '똑바로 선 다리' 좌표로 옮긴다 (고관절을 축으로 벌림을 되돌린다)."""
    hip = J["LeftUpLeg" if side == "L" else "RightUpLeg"]
    return hip + (p - hip) @ leg_rotation(side)   # (p-hip) @ R  ==  R^T (p-hip)


PARTS = []


def add(name, color, bones, fn, gear=False, frame=None):
    PARTS.append(Part(name, color, bones, fn, gear, frame))


hips, spine, spine1, spine2 = J["Hips"], J["Spine"], J["Spine1"], J["Spine2"]
neck, head = J["Neck"], J["Head"]

# --- 몸통: 아래에서 위로 갈수록 넓어지는 둥근 덩어리 셋 + 골반
TORSO = ["Hips", "Spine", "Spine1", "Spine2"]
add("pelvis", "fatigue", ["Hips", "Spine"],
    lambda p: sd_box(p, hips + v(0, -0.01, 0), (0.200, 0.105, 0.134), 0.085))
add("belly", "vest", TORSO,
    lambda p: sd_box(p, spine + v(0, 0.06, 0.012), (0.200, 0.085, 0.134), 0.08))
add("ribs", "vest", TORSO,
    lambda p: sd_box(p, spine1 + v(0, 0.07, 0.012), (0.225, 0.095, 0.146), 0.09))
add("chest", "vest", ["Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"],
    lambda p: sd_box(p, spine2 + v(0, 0.075, 0.0), (0.244, 0.105, 0.152), 0.10))

# --- 조끼 장비
add("chest_plate", "vest", ["Spine", "Spine1", "Spine2"],
    lambda p: sd_box(p, spine1 + v(0, 0.10, 0.165), (0.165, 0.150, 0.036), 0.03), gear=True)
add("back_plate", "vest", ["Spine", "Spine1", "Spine2"],
    lambda p: sd_box(p, spine1 + v(0, 0.10, -0.162), (0.170, 0.165, 0.042), 0.035), gear=True)
for i, x in enumerate((-0.122, 0.0, 0.122)):
    add("pouch_front_%d" % i, "pouch", ["Spine", "Spine1"],
        lambda p, x=x: sd_box(p, spine + v(x, 0.03, 0.172), (0.054, 0.062, 0.040), 0.022), gear=True)
for side, x in (("L", 0.236), ("R", -0.236)):
    add("pouch_hip_" + side, "pouch", ["Hips"],
        lambda p, x=x: sd_box(p, hips + v(x, -0.02, 0.0), (0.046, 0.066, 0.076), 0.026), gear=True)

# --- 목, 머리, 헬멧, 고글
add("neck", "mask", ["Spine2", "Neck", "Head"],
    lambda p: sd_capsule(p, neck + v(0, -0.02, 0), head + v(0, 0.03, 0.01), 0.078))
add("head", "mask", ["Head"],
    lambda p: sd_ellipsoid(p, head + v(0, 0.116, 0.022), (0.150, 0.155, 0.152)))
add("helmet", "helmet", ["Head"],
    lambda p: sd_ellipsoid(p, head + v(0, 0.186, 0.0), (0.188, 0.150, 0.192)), gear=True)
add("goggles", "accent", ["Head"],
    lambda p: sd_box(p, head + v(0, 0.118, 0.140), (0.122, 0.036, 0.034), 0.026), gear=True)

# --- 팔: 어깨 보호대 + 위팔 + 아래팔 + 장갑
for side in ("Left", "Right"):
    arm, fore, hand, tip = J[side + "Arm"], J[side + "ForeArm"], J[side + "Hand"], J[side + "HandMiddle1"]
    out = (hand - fore) / np.linalg.norm(hand - fore)
    chain = [side + "Shoulder", side + "Arm", side + "ForeArm"]
    add("shoulder_" + side, "vest", ["Spine2"] + chain[:2],
        lambda p, arm=arm, out=out: sd_ellipsoid(p, arm + out * 0.005 + v(0, 0.012, 0), (0.100, 0.098, 0.102)), gear=True)
    add("upper_arm_" + side, "fatigue", chain,
        lambda p, arm=arm, fore=fore: sd_capsule(p, arm, fore, 0.082, 0.072))
    add("fore_arm_" + side, "fatigue", [side + "Arm", side + "ForeArm", side + "Hand"],
        lambda p, fore=fore, hand=hand: sd_capsule(p, fore, hand, 0.072, 0.062))
    add("glove_" + side, "dark", [side + "ForeArm", side + "Hand"],
        lambda p, hand=hand, out=out: sd_box(p, hand + out * 0.072, (0.082, 0.040, 0.060), 0.036), gear=True)

# --- 다리: 똑바로 선 다리 좌표로 적는다 (발바닥이 y = 0)
for side, short in (("Left", "L"), ("Right", "R")):
    hip = J[side + "UpLeg"]
    rotation = leg_rotation(short)
    straight = lambda name, hip=hip, rotation=rotation: hip + (J[name] - hip) @ rotation
    knee, ankle = straight(side + "Leg"), straight(side + "Foot")
    add("thigh_" + side, "fatigue", ["Hips", side + "UpLeg", side + "Leg"],
        lambda p, hip=hip, knee=knee: sd_capsule(p, hip + v(0, -0.01, 0), knee, 0.120, 0.102), frame=short)
    add("shin_" + side, "fatigue", [side + "UpLeg", side + "Leg", side + "Foot"],
        lambda p, knee=knee, ankle=ankle: sd_capsule(p, knee, ankle + v(0, 0.03, 0), 0.098, 0.084), frame=short)
    add("knee_pad_" + side, "dark", [side + "UpLeg", side + "Leg"],
        lambda p, knee=knee: sd_box(p, knee + v(0, -0.012, 0.080), (0.072, 0.080, 0.040), 0.034), gear=True, frame=short)
    add("boot_" + side, "dark", [side + "Foot"],
        lambda p, ankle=ankle: sd_box(p, v(ankle[0], 0.066, ankle[2] + 0.048), (0.074, 0.066, 0.128), 0.05), gear=True, frame=short)
    add("boot_cuff_" + side, "dark", [side + "Leg", side + "Foot"],
        lambda p, ankle=ankle: sd_capsule(p, ankle + v(0, 0.02, 0), ankle + v(0, 0.085, 0.004), 0.096), gear=True, frame=short)


def part_distances(p):
    return np.stack([part.distance(p) for part in PARTS], axis=1)


def combine(d):
    """부품별 거리(N×부품 수)를 하나의 거리로 합친다. 몸은 넉넉히, 장비는 살짝만 녹인다."""
    total = None
    for i, part in enumerate(PARTS):
        if not part.gear:
            total = d[:, i] if total is None else smooth_min(total, d[:, i], BODY_BLEND)
    for i, part in enumerate(PARTS):
        if part.gear:
            total = smooth_min(total, d[:, i], GEAR_BLEND)
    return total


def field(p):
    return combine(part_distances(p))


# ---------------------------------------------------------------- 뼈 가중치

# 뼈마다 "뼈 선분"과 그 뼈가 덮는 살의 대략적인 반지름. 표면까지의 거리로 가중치를 정한다.
# 몸통 뼈는 좌우·앞뒤로 넓게 퍼져 있으므로 높이 차이만 주로 본다(flat=True).
BONE_SEGMENTS = {}


def bone_segment(name, a, b, radius, flat=False):
    BONE_SEGMENTS[name] = (np.array(a), np.array(b), radius, flat)


bone_segment("Hips", hips + v(0, -0.07, 0), hips + v(0, 0.05, 0), 0.0, flat=True)
bone_segment("Spine", spine, spine1, 0.0, flat=True)
bone_segment("Spine1", spine1, spine2, 0.0, flat=True)
bone_segment("Spine2", spine2, neck, 0.0, flat=True)
bone_segment("Neck", neck, head, 0.07)
bone_segment("Head", head + v(0, 0.04, 0), head + v(0, 0.25, 0), 0.10)
for side in ("Left", "Right"):
    bone_segment(side + "Shoulder", J[side + "Shoulder"], J[side + "Arm"], 0.09)
    bone_segment(side + "Arm", J[side + "Arm"], J[side + "ForeArm"], 0.078)
    bone_segment(side + "ForeArm", J[side + "ForeArm"], J[side + "Hand"], 0.068)
    bone_segment(side + "Hand", J[side + "Hand"], J[side + "HandMiddle1"] + (J[side + "HandMiddle1"] - J[side + "Hand"]), 0.05)
    bone_segment(side + "UpLeg", J[side + "UpLeg"], J[side + "Leg"], 0.112)
    bone_segment(side + "Leg", J[side + "Leg"], J[side + "Foot"], 0.092)
    bone_segment(side + "Foot", J[side + "Foot"], J[side + "ToeBase"], 0.07)

BONE_NAMES = list(BONE_SEGMENTS.keys())


def bone_distances(p):
    result = np.empty((len(p), len(BONE_NAMES)))
    for i, name in enumerate(BONE_NAMES):
        a, b, radius, flat = BONE_SEGMENTS[name]
        scale = np.array([0.3, 1.0, 0.3]) if flat else np.ones(3)
        pa, ab = (p - a) * scale, (b - a) * scale
        t = np.clip((pa @ ab) / (ab @ ab), 0.0, 1.0)
        result[:, i] = np.linalg.norm(pa - t[:, None] * ab, axis=1) - radius
    return result


def skin_weights(p, d_parts):
    """꼭짓점마다 뼈 4개와 가중치. 가까이 있는 부품들이 허락한 뼈 중에서만 고른다."""
    nearest = d_parts.min(axis=1, keepdims=True)
    close = d_parts < nearest + 0.02
    allowed = np.zeros((len(p), len(BONE_NAMES)), dtype=bool)
    for i, part in enumerate(PARTS):
        columns = [BONE_NAMES.index(b) for b in part.bones]
        allowed[np.ix_(close[:, i], columns)] = True
    d = np.where(allowed, bone_distances(p), np.inf)
    w = np.exp(-(d - d.min(axis=1, keepdims=True)) / WEIGHT_SOFTNESS)
    order = np.argsort(-w, axis=1)[:, :4]
    top = np.take_along_axis(w, order, axis=1)
    top[top < 0.02] = 0.0
    top /= top.sum(axis=1, keepdims=True)
    return order.astype(np.int32), top.astype(np.float32)


def vertex_colors(d_parts):
    colors = np.array([PALETTE[part.color] for part in PARTS])
    # 장비는 몸보다 아주 조금 우선해서, 맞닿는 선에서 장비 색이 이긴다
    bias = np.array([0.003 if part.gear else 0.0 for part in PARTS])
    d = d_parts - bias
    w = np.exp(-(d - d.min(axis=1, keepdims=True)) / COLOR_SOFTNESS)
    w /= w.sum(axis=1, keepdims=True)
    return (w @ colors).astype(np.float32)


# ---------------------------------------------------------------- 표면 뽑기

def main():
    lo = np.array([-0.80, -0.06, -0.34])
    hi = np.array([0.80, 1.72, 0.34])
    shape = np.ceil((hi - lo) / VOXEL).astype(int) + 1
    print("격자 %s (%.1f백만 칸)" % (shape, shape.prod() / 1e6))
    volume = np.empty(shape, dtype=np.float32)
    ys, zs = np.meshgrid(lo[1] + VOXEL * np.arange(shape[1]), lo[2] + VOXEL * np.arange(shape[2]), indexing="ij")
    plane = np.stack([np.zeros(ys.size), ys.ravel(), zs.ravel()], axis=1)
    for ix in range(shape[0]):
        plane[:, 0] = lo[0] + VOXEL * ix
        volume[ix] = field(plane).reshape(shape[1], shape[2])
    if volume.min() >= 0 or min(volume[0].min(), volume[-1].min(), volume[:, 0].min(), volume[:, -1].min(),
                                 volume[:, :, 0].min(), volume[:, :, -1].min()) <= 0:
        sys.exit("몸이 격자 밖으로 나갔거나 비어 있다. lo/hi를 확인할 것")

    verts, faces, _, _ = measure.marching_cubes(volume, level=0.0, spacing=(VOXEL, VOXEL, VOXEL))
    verts = verts + lo

    # 따로 떨어진 조각이 생기면 설계가 잘못된 것이다 (한 덩어리여야 한다)
    labels = measure.label(volume < 0, connectivity=1)
    print("덩어리 수: %d" % labels.max())

    d_parts = part_distances(verts)
    # 법선: 거리 함수가 커지는 방향(바깥)
    eps = 0.002
    normals = np.empty_like(verts)
    for axis in range(3):
        step = np.zeros(3)
        step[axis] = eps
        normals[:, axis] = field(verts + step) - field(verts - step)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True) + 1e-12

    # Godot은 바깥에서 볼 때 시계 방향인 면이 앞면이다. 면이 법선과 반대로 감겨 있어야 한다
    a, b, c = verts[faces[:, 0]], verts[faces[:, 1]], verts[faces[:, 2]]
    facing = np.einsum("ij,ij->i", np.cross(b - a, c - a), normals[faces[:, 0]])
    if facing.mean() > 0:
        faces = faces[:, ::-1]
    print("면이 한 방향으로 감긴 비율: %.3f" % max((facing > 0).mean(), (facing < 0).mean()))

    bones, weights = skin_weights(verts, d_parts)
    colors = vertex_colors(d_parts)

    print("꼭짓점 %d, 삼각형 %d" % (len(verts), len(faces)))
    print("범위 x %.3f~%.3f  y %.3f~%.3f  z %.3f~%.3f" % (
        verts[:, 0].min(), verts[:, 0].max(), verts[:, 1].min(), verts[:, 1].max(), verts[:, 2].min(), verts[:, 2].max()))
    print("좌우 대칭 오차: %.4f m" % abs(verts[:, 0].min() + verts[:, 0].max()))

    with open(os.path.join(OUT_DIR, "soldier_mesh.bin"), "wb") as f:
        f.write(verts.astype("<f4").tobytes())
        f.write(normals.astype("<f4").tobytes())
        f.write(colors.astype("<f4").tobytes())
        f.write(bones.astype("<i4").tobytes())
        f.write(weights.astype("<f4").tobytes())
        f.write(np.ascontiguousarray(faces).astype("<i4").tobytes())
    with open(os.path.join(OUT_DIR, "soldier_mesh.json"), "w") as f:
        json.dump({
            "vertex_count": int(len(verts)),
            "triangle_count": int(len(faces)),
            "bones": BONE_NAMES,
            "layout": "positions f32x3, normals f32x3, colors f32x3, bones i32x4, weights f32x4, indices i32x3",
        }, f, indent=2)


if __name__ == "__main__":
    main()
