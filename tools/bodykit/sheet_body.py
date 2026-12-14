#!/usr/bin/env python3
"""기준 그림(네 방향)과 같은 기본 몸을 만든다. 남, 여 각각.

입력   tools/bodykit/src/<male|female>/front.png, left.png, back.png, right.png
       (T-포즈, 배경 투명, 네 장의 키가 같게 맞춰져 있어야 한다)
       tools/soldier_mesh/skeleton.json   (Tactical Soldier의 설계 자세: 다리 0.70배, 팔 0.80배)
출력   tools/bodykit/out/<male|female>/mesh.bin, mesh.json, albedo.png, preview.png
실행   python3 tools/bodykit/sheet_body.py [male|female]
다음   godot --headless --path . --script res://tools/bodykit/build_body.gd

       (선택) tools/bodykit/src/<male|female>/shape.glb   Hunyuan3D-2mv가 같은 그림 네 장으로 만든 형상
방법
  1. 형상: shape.glb가 있으면 그것을 쓴다 (근육 굴곡이 실제 형태로 들어 있다). 키와 중심을 그림에 맞춘다.
     없으면 정면 그림의 윤곽에서 폭을, 옆 그림의 윤곽에서 두께를 읽어 단면이 타원인 몸을 쌓는다.
     (몸통·머리·다리는 가로로 썬 단면, 팔은 세로로 썬 단면. 앞과 옆에서 본 윤곽이 그림과 같다)
  2. 관절: 형상의 윤곽에서 가랑이, 겨드랑이, 팔 높이, 목을 찾아 관절 위치를 정한다.
  3. 체형 맞춤: 그림 속 인물(실제 사람 비율)을 Tactical Soldier의 설계 자세로 옮긴다.
     뼈마다 "길이 방향으로만" 늘이거나 줄이므로 다리와 팔이 짧아져도 굵기는 그대로다.
  4. 색: 네 장을 형상에 투영한다. 그 방향에서 다른 부분에 가려진 곳은 건너뛰고, 어느 그림에도 안 보이는 곳(팔 위아래, 정수리,
     발바닥)은 가까운 곳의 색을 받는다.

좌표: 왼쪽 +X, 위 +Y, 앞 +Z, 단위 m. "그림 좌표"는 발바닥이 y = 0인 T-포즈의 실제 사람 비율이다.
"""
import importlib.util
import json
import math
import os
import shutil
import subprocess
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree
from skimage import measure
import fast_simplification
import xatlas

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "charkit"))
from charkit import rasterize_uv, vertex_normals  # noqa: E402

OUT = os.path.join(HERE, "out")
SRC = os.path.join(HERE, "src")
HEIGHT = {"male": 1.80, "female": 1.68}   # 그림 속 인물의 키(m). 굵기의 기준이 된다
VOXEL = 0.006
TRIANGLES = 4000                          # Blender가 없을 때
QUADS = 3200                              # Blender로 깔 사각형 면의 수 (삼각형으로는 두 배)
TEXTURE = 1024
WEIGHT_SOFTNESS = 0.022

skeleton = json.load(open(os.path.join(HERE, "..", "soldier_mesh", "skeleton.json")))
DESIGN = {b["name"]: np.array(b["design"]) for b in skeleton["bones"]}


class View:
    """그림 한 장. 윤곽과, 미터 좌표를 그림 칸으로 바꾸는 방법을 갖는다."""

    def __init__(self, path, height, mask=None):
        if mask is not None:                                     # 형상에서 뽑은 윤곽 (색 없음)
            self.mask = mask
            rows = np.where(self.mask.any(axis=1))[0]
            self.top, self.bottom = rows[0], rows[-1] + 1
            self.ppm = (self.bottom - self.top) / height
            self.center = 0.0
            return
        rgba = np.asarray(Image.open(path).convert("RGBA"))
        self.mask = rgba[:, :, 3] > 128
        rows = np.where(self.mask.any(axis=1))[0]
        self.top, self.bottom = rows[0], rows[-1] + 1
        self.ppm = (self.bottom - self.top) / height             # 1 m가 몇 칸인지
        # 윤곽의 가장자리는 배경색이 섞여 있다. 안쪽 색을 바깥으로 늘려 둔다
        # (다리 사이처럼 윤곽 안에 갇힌 흰 배경 조각도 색으로는 쓰지 않는다)
        inner = ndimage.binary_erosion(self.mask & (rgba[:, :, :3].min(axis=2) < 236), iterations=2)
        index = ndimage.distance_transform_edt(~inner, return_distances=False, return_indices=True)
        self.color = rgba[index[0], index[1], :3].astype(np.float32) / 255.0
        self.center = 0.0                                        # 가로 0 m에 해당하는 칸 (나중에 정한다)

    def row(self, y):
        """높이 y(m)에 해당하는 그림의 가로 한 줄 (윤곽)."""
        r = int(round(self.bottom - 0.5 - y * self.ppm))
        return self.mask[r] if self.top <= r < self.bottom else np.zeros(self.mask.shape[1], dtype=bool)

    def spans(self, line, minimum=3):
        """한 줄에서 채워진 구간들 [(시작 칸, 끝 칸)]."""
        edges = np.flatnonzero(np.diff(np.concatenate([[0], line.astype(np.int8), [0]])))
        return [(a, b) for a, b in zip(edges[::2], edges[1::2]) if b - a >= minimum]

    def sample(self, horizontal, y):
        """가로(m, 그림의 오른쪽이 +)와 높이(m)에서의 색."""
        px = self.center + horizontal * self.ppm
        py = self.bottom - 0.5 - y * self.ppm
        return np.stack([ndimage.map_coordinates(self.color[:, :, c], [py, px], order=1, mode="nearest") for c in range(3)], axis=1)


DIRECTIONS = {"front": (0, 0, 1), "back": (0, 0, -1), "left": (1, 0, 0), "right": (-1, 0, 0)}
# 그림의 오른쪽(+)으로 갈 때 늘어나는 좌표
HORIZONTAL = {"front": lambda p: p[:, 0], "back": lambda p: -p[:, 0], "left": lambda p: -p[:, 2], "right": lambda p: p[:, 2]}


def surface_points(verts, faces, count, seed=7):
    """표면에 고르게 뿌린 점들."""
    rng = np.random.default_rng(seed)
    a, b, c = verts[faces[:, 0]], verts[faces[:, 1]], verts[faces[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    pick = rng.choice(len(faces), size=count, p=area / area.sum())
    r1, r2 = rng.random(count), rng.random(count)
    root = np.sqrt(r1)
    return a[pick] * (1 - root)[:, None] + b[pick] * (root * (1 - r2))[:, None] + c[pick] * (root * r2)[:, None]


def silhouette(points, name, height, ppm=450.0):
    """형상을 한 방향에서 본 윤곽. 가로 0 m가 그림의 가운데 칸에 온다."""
    half = int(1.1 * ppm)
    rows = int((height + 0.1) * ppm)
    px = np.clip(np.round(half + HORIZONTAL[name](points) * ppm).astype(int), 0, 2 * half - 1)
    py = np.clip(np.round(rows - 0.05 * ppm - points[:, 1] * ppm).astype(int), 0, rows - 1)
    mask = np.zeros((rows, 2 * half), dtype=bool)
    mask[py, px] = True
    view = View(None, height, mask=ndimage.binary_closing(mask, iterations=2))
    view.center = float(half)
    return view


def load_shape(path, views, height):
    """Hunyuan3D-2mv가 만든 형상을 읽어 그림 좌표에 맞춘다 (키, 발바닥 높이, 좌우·앞뒤 중심, 앞을 보는 방향)."""
    import trimesh
    mesh = trimesh.load(path, force="mesh", process=True)
    pieces = mesh.split(only_watertight=False)
    if len(pieces) > 1:                                          # 떠 있는 작은 조각은 버린다
        mesh = max(pieces, key=lambda piece: len(piece.faces))
    verts, faces = np.asarray(mesh.vertices, dtype=np.float64), np.asarray(mesh.faces, dtype=np.int64)
    verts = verts * (height / np.ptp(verts[:, 1]))
    verts[:, 1] -= verts[:, 1].min()
    best = None
    for flip in (1.0, -1.0):                                     # 얼굴이 +Z를 보는 쪽을 고른다 (옆 그림과 겹치는 정도로)
        trial = verts * [flip, 1.0, flip]
        cloud = surface_points(trial, faces, 600_000)
        head = cloud[cloud[:, 1] > height - 0.12]
        trial[:, 0] -= 0.5 * (head[:, 0].min() + head[:, 0].max())
        hip = cloud[np.abs(cloud[:, 1] - 0.5 * height) < 0.03]
        trial[:, 2] -= 0.5 * (hip[:, 2].min() + hip[:, 2].max())
        cloud = surface_points(trial, faces, 600_000)
        side = views["left"]
        px = np.round(side.center - cloud[:, 2] * side.ppm).astype(int)
        py = np.round(side.bottom - 0.5 - cloud[:, 1] * side.ppm).astype(int)
        inside = (px >= 0) & (px < side.mask.shape[1]) & (py >= 0) & (py < side.mask.shape[0])
        overlap = side.mask[py[inside], px[inside]].mean() * inside.mean()
        if best is None or overlap > best[0]:
            best = (overlap, trial)
    a, b, c = best[1][faces[:, 0]], best[1][faces[:, 1]], best[1][faces[:, 2]]
    if np.einsum("ij,ij->", a, np.cross(b, c)) < 0:
        faces = faces[:, ::-1].copy()
    return best[1], faces, best[0]


def depth_maps(verts, faces, pixel=0.003):
    """네 방향에서 본 깊이 지도. 어떤 점이 그 방향에서 보이는지(다른 부분에 가려지지 않는지) 가리는 데 쓴다."""
    cloud = surface_points(verts, faces, 5_000_000, seed=11)
    lo = cloud.min(axis=0) - 0.02
    maps = {}
    for name, direction in DIRECTIONS.items():
        direction = np.array(direction, dtype=float)
        h = HORIZONTAL[name](cloud)
        origin = (h.min() - 0.02, lo[1])
        size = (int((cloud[:, 1].max() - origin[1]) / pixel) + 8, int((h.max() - origin[0]) / pixel) + 8)
        px, py = ((h - origin[0]) / pixel).astype(int), ((cloud[:, 1] - origin[1]) / pixel).astype(int)
        depth = np.full(size, -1e9)
        np.maximum.at(depth, (py, px), cloud @ direction)       # 그 방향으로 가장 앞에 있는 표면
        maps[name] = (ndimage.maximum_filter(depth, size=3), origin, pixel, direction)
    return maps


def visible(points, name, maps, slack=0.02):
    depth, origin, pixel, direction = maps[name]
    px = np.clip(((HORIZONTAL[name](points) - origin[0]) / pixel).astype(int), 0, depth.shape[1] - 1)
    py = np.clip(((points[:, 1] - origin[1]) / pixel).astype(int), 0, depth.shape[0] - 1)
    return points @ direction >= depth[py, px] - slack


def landmarks(front, side, height):
    """정면과 옆 윤곽에서 그림 속 인물의 기준점을 찾는다 (m)."""
    width = front.mask.shape[1]
    head_row = front.spans(front.row(height - 0.06))[0]
    front.center = 0.5 * (head_row[0] + head_row[1])
    columns = np.where(front.mask.any(axis=0))[0]
    tip = (columns[-1] + 1 - front.center) / front.ppm           # 손끝까지의 가로 거리
    # 팔 높이: 손목쯤(손끝에서 안쪽으로 0.2 m)의 세로 줄에서 팔의 위아래 가운데
    wrist_column = int(front.center + (tip - 0.20) * front.ppm)
    fg = np.where(front.mask[:, wrist_column])[0]
    arm_y = (front.bottom - 0.5 * (fg[0] + fg[-1] + 1)) / front.ppm
    under = (front.bottom - (fg[-1] + 1)) / front.ppm            # 팔 아랫면의 높이
    # 겨드랑이: 손목에서 안쪽으로 가다가, 세로 줄의 가장 낮은 칸이 갑자기 내려가는 곳 (몸통이 시작된다)
    armpit, pit_y = None, under
    for column in range(wrist_column, int(front.center), -1):
        fg = np.where(front.mask[:, column])[0]
        low = (front.bottom - (fg[-1] + 1)) / front.ppm
        if low < under - 0.10:
            armpit = (column + 1 - front.center) / front.ppm
            break
        pit_y = low
    # 가랑이: 가운데 세로 줄이 아래에서부터 비어 있다가 채워지기 시작하는 높이
    middle = front.mask[:, int(round(front.center)) - 1:int(round(front.center)) + 2].all(axis=1)
    empty = np.where(~middle[:front.bottom])[0]
    crotch = (front.bottom - (empty[empty < front.bottom][-1] + 1 if False else 0)) / front.ppm
    row = front.bottom - 1
    while row > front.top and not middle[row]:
        row -= 1
    crotch = (front.bottom - (row + 1)) / front.ppm
    # 목: 팔 위에서 폭이 가장 좁은 높이
    best = (1e9, 0.0)
    for y in np.arange(arm_y + 0.05, height - 0.09, 0.004):
        spans = front.spans(front.row(y))
        if len(spans) == 1:
            best = min(best, ((spans[0][1] - spans[0][0]) / front.ppm, y))
    neck_y = best[1]
    # 옆 그림: 골반 높이에서 두께의 가운데를 앞뒤 0 m로 삼는다
    hip_span = side.spans(side.row(crotch + 0.10))
    side.center = 0.5 * (hip_span[0][0] + hip_span[-1][1])

    def leg_center(y):                                           # 왼다리(+X)의 가운데
        spans = front.spans(front.row(y))
        a, b = spans[-1]
        return (0.5 * (a + b) - front.center) / front.ppm
    return dict(tip=tip, arm_y=arm_y, armpit=armpit, pit_y=pit_y, crotch=crotch, neck_y=neck_y,
                knee=0.285 * height, ankle=0.048 * height,
                leg_x=[leg_center(crotch - 0.06), leg_center(0.285 * height), leg_center(0.048 * height)])


def reference_joints(mark, height):
    """그림 속 인물의 관절 위치. 이름은 Mixamo 뼈 이름(접두사 없이)."""
    J = {}
    hip_y = mark["crotch"] + 0.12                                # 고관절은 가랑이보다 한 뼘쯤 위에 있다
    J["Hips"] = np.array([0.0, hip_y + 0.067, 0.0])
    neck = np.array([0.0, mark["neck_y"] - 0.03 * height, 0.0])
    # 척추 마디는 골반과 목 사이를 설계 자세와 같은 비율로 나눈다
    span = DESIGN["Neck"][1] - DESIGN["Hips"][1]
    for name in ("Spine", "Spine1", "Spine2"):
        J[name] = J["Hips"] + (neck - J["Hips"]) * (DESIGN[name][1] - DESIGN["Hips"][1]) / span
    J["Neck"] = neck
    J["Head"] = np.array([0.0, mark["neck_y"] + 0.02 * height, 0.0])
    J["HeadTop_End"] = np.array([0.0, height, 0.0])
    wrist = mark["tip"] - 0.105 * height
    shoulder = mark["armpit"] - 0.05                             # 어깨 관절은 겨드랑이보다 안쪽 위에 있다
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        J[side + "Shoulder"] = np.array([sign * 0.3 * shoulder, mark["arm_y"] + 0.005, 0.0])
        J[side + "Arm"] = np.array([sign * shoulder, mark["arm_y"], 0.0])
        J[side + "ForeArm"] = np.array([sign * 0.5 * (shoulder + wrist), mark["arm_y"], 0.0])
        J[side + "Hand"] = np.array([sign * wrist, mark["arm_y"], 0.0])
        # 손가락 마디: 설계 자세의 손을 그림 속 손의 길이에 맞춰 키워서 손목에 붙인다 (둘 다 손바닥이 아래를 본다)
        ratio = 0.105 * height / np.linalg.norm(DESIGN[side + "HandMiddle4"] - DESIGN[side + "Hand"])
        for name in DESIGN:
            if name.startswith(side + "Hand") and name != side + "Hand":
                J[name] = J[side + "Hand"] + (DESIGN[name] - DESIGN[side + "Hand"]) * ratio
        J[side + "UpLeg"] = np.array([sign * mark["leg_x"][0] * 0.9, hip_y, 0.0])
        J[side + "Leg"] = np.array([sign * mark["leg_x"][1], mark["knee"], 0.0])
        J[side + "Foot"] = np.array([sign * mark["leg_x"][2], mark["ankle"], -0.02])
        J[side + "ToeBase"] = np.array([sign * mark["leg_x"][2], 0.02, 0.10])
    return J


def build_volume(front, side, mark, height):
    """윤곽으로 몸을 쌓는다. 반환: (채움 정도 격자 0~1, 격자의 최소 좌표)."""
    lo = np.array([-(mark["tip"] + 0.05), -0.04, -0.30])
    hi = np.array([mark["tip"] + 0.05, height + 0.05, 0.30])
    shape = np.ceil((hi - lo) / VOXEL).astype(int) + 1
    xs, ys, zs = (lo[i] + VOXEL * np.arange(shape[i]) for i in range(3))
    occupancy = np.zeros(shape, dtype=np.float32)
    armpit = mark["armpit"]
    X, Z = np.meshgrid(xs, zs, indexing="ij")
    for iy, y in enumerate(ys):
        depth = side.spans(side.row(y))
        if not depth:
            continue
        z0 = -(depth[-1][1] - side.center) / side.ppm            # 왼쪽 옆모습: 그림의 왼쪽이 앞(+Z)
        z1 = -(depth[0][0] - side.center) / side.ppm
        power = 2.6 if mark["crotch"] < y < mark["neck_y"] - 0.04 else 2.0   # 몸통은 조금 각지게
        for a, b in front.spans(front.row(y)):
            x0 = max((a - front.center) / front.ppm, -armpit)
            x1 = min((b - front.center) / front.ppm, armpit)
            if x1 - x0 < 0.01:
                continue
            value = (np.abs((X - 0.5 * (x0 + x1)) / (0.5 * (x1 - x0))) ** power
                     + np.abs((Z - 0.5 * (z0 + z1)) / (0.5 * (z1 - z0))) ** power)
            occupancy[:, iy, :] = np.maximum(occupancy[:, iy, :], value <= 1.0)
    # 팔: 세로로 썬 단면. 위아래 두께는 정면 그림에서 읽고, 앞뒤 두께는 팔은 둥글게, 손은 납작하게 잡는다
    shoulder_depth = side.spans(side.row(mark["arm_y"]))
    arm_z = -(0.5 * (shoulder_depth[0][0] + shoulder_depth[-1][1]) - side.center) / side.ppm
    hand_start = mark["tip"] - 0.105 * height
    Y, Zy = np.meshgrid(ys, zs, indexing="ij")
    for ix, x in enumerate(xs):
        if abs(x) < armpit - 0.04:
            continue
        column = int(round(front.center + x * front.ppm))
        if not 0 <= column < front.mask.shape[1]:
            continue
        fg = np.where(front.mask[:, column])[0]
        if len(fg) < 3:
            continue
        y1 = (front.bottom - fg[0]) / front.ppm
        y0 = max((front.bottom - (fg[-1] + 1)) / front.ppm, mark["pit_y"] - 0.005)
        if y1 - y0 < 0.012:
            continue
        ry = 0.5 * (y1 - y0)
        blend = np.clip((abs(x) - hand_start) / 0.04, 0.0, 1.0)  # 손목에서 손으로 넘어가는 정도
        rz = (1 - blend) * ry * 1.02 + blend * 0.047 * height / 1.8
        value = ((Y - 0.5 * (y0 + y1)) / ry) ** 2 + ((Zy - arm_z) / rz) ** 2
        occupancy[ix] = np.maximum(occupancy[ix], value <= 1.0)
    return ndimage.gaussian_filter(occupancy, 1.3), lo


# 손가락마다 마디 세 개 (끝마디 뒤의 4번은 뼈의 끝점으로만 쓴다)
FINGERS = ["Hand%s%d" % (finger, k) for finger in ("Thumb", "Index", "Middle", "Ring", "Pinky") for k in (1, 2, 3)]


def bone_table(J, mark):
    """뼈마다 (그림 좌표의 시작, 끝, 설계 자세의 시작, 끝, 길이를 맞출지). 끝이 없으면 통째로 옮긴다."""
    table = {"Hips": (J["Hips"], None, DESIGN["Hips"], None, None)}
    for a, b in (("Spine", "Spine1"), ("Spine1", "Spine2"), ("Spine2", "Neck"), ("Neck", "Head")):
        table[a] = (J[a], J[b], DESIGN[a], DESIGN[b], None)
    table["Head"] = (J["Head"], None, DESIGN["Head"], None, None)
    for side in ("Left", "Right"):
        for a, b in (("Shoulder", "Arm"), ("Arm", "ForeArm"), ("ForeArm", "Hand"), ("UpLeg", "Leg"), ("Leg", "Foot")):
            table[side + a] = (J[side + a], J[side + b], DESIGN[side + a], DESIGN[side + b], None)
        table[side + "Hand"] = (J[side + "Hand"], None, DESIGN[side + "Hand"], None, side + "ForeArm")
        for finger in FINGERS:                                   # 손가락은 마디마다 설계 자세의 마디 위치로 옮긴다 (손이 뼈대의 손 크기가 된다)
            table[side + finger] = (J[side + finger], None, DESIGN[side + finger], None, side + "ForeArm")
        table[side + "Foot"] = (J[side + "Foot"], None, DESIGN[side + "Foot"], None, side + "Leg")
    return table


def rotation_between(a, b):
    """방향 a를 방향 b로 돌리는 가장 작은 회전."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    axis = np.cross(a, b)
    s, c = np.linalg.norm(axis), float(a @ b)
    if s < 1e-9:
        return np.eye(3)
    k = axis / s
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + s * K + (1 - c) * (K @ K)


def to_design(points, bones, weights, table, names):
    """그림 좌표의 점들을 설계 자세로 옮긴다. 뼈마다 길이 방향으로만 늘이거나 줄이고, 가중치대로 섞는다."""
    rotations = {}
    for name, (p_r, c_r, p_d, c_d, _) in table.items():
        rotations[name] = np.eye(3) if c_r is None else rotation_between(c_r - p_r, c_d - p_d)
    result = np.zeros_like(points)
    for index, name in enumerate(names):
        p_r, c_r, p_d, c_d, follow = table[name]
        rotation = rotations[follow] if follow else rotations[name]
        local = points - p_r
        if c_r is not None:
            axis = (c_r - p_r) / np.linalg.norm(c_r - p_r)
            ratio = np.linalg.norm(c_d - p_d) / np.linalg.norm(c_r - p_r)
            local = local + (ratio - 1.0) * (local @ axis)[:, None] * axis
        moved = p_d + local @ rotation.T
        share = ((bones == index) * weights).sum(axis=1)
        result += moved * share[:, None]
    return result


RELAX = {"Leg": 0.15, "ForeArm": 0.10, "Hand": 0.07, "Foot": 0.08}   # 관절 이름: 다듬을 반경(m, 설계 자세)


def relax_joints(design, faces, allowed, rounds=10):
    """설계 자세에서 무릎, 팔꿈치, 손목, 발목 둘레를 문질러 편다.

    팔다리를 짧게 줄이면 원래 형상의 굴곡(무릎뼈, 종아리 위쪽)이 한곳에 몰려 혹처럼 보인다.
    관절에 가까울수록 세게, 반경 밖은 그대로 둔다.
    """
    strength = np.zeros(len(design))
    for side in ("Left", "Right"):
        for name, radius in RELAX.items():
            distance = np.linalg.norm(design - DESIGN[side + name], axis=1)
            strength = np.maximum(strength, np.clip(1.0 - distance / radius, 0.0, 1.0))
    strength[~allowed] = 0.0                                     # 따로 만든 손은 그대로 둔다
    strength = (strength * strength * (3 - 2 * strength))[:, None] * 0.6
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    edges = np.unique(np.sort(edges, axis=1), axis=0)
    degree = np.bincount(edges.ravel(), minlength=len(design))[:, None]
    result = design.copy()
    for _ in range(rounds):
        total = np.zeros_like(result)
        np.add.at(total, edges[:, 0], result[edges[:, 1]])
        np.add.at(total, edges[:, 1], result[edges[:, 0]])
        result += strength * (total / degree - result)
    return result


def skin_weights(points, J, mark, names):
    """꼭짓점마다 뼈 4개와 가중치 (그림 좌표에서 계산). 몸의 구역마다 따라갈 수 있는 뼈를 제한한다."""
    def v(x, y, z):
        return np.array([x, y, z])
    segments = {
        "Hips": (J["Hips"] + v(0, -0.07, 0), J["Hips"] + v(0, 0.05, 0), 0.0, True),
        "Spine": (J["Spine"], J["Spine1"], 0.0, True), "Spine1": (J["Spine1"], J["Spine2"], 0.0, True),
        "Spine2": (J["Spine2"], J["Neck"], 0.0, True), "Neck": (J["Neck"], J["Head"], 0.05, False),
        "Head": (J["Head"] + v(0, 0.03, 0), J["HeadTop_End"], 0.08, False),
    }
    for side in ("Left", "Right"):
        segments[side + "Shoulder"] = (J[side + "Shoulder"], J[side + "Arm"], 0.07, False)
        segments[side + "Arm"] = (J[side + "Arm"], J[side + "ForeArm"], 0.05, False)
        segments[side + "ForeArm"] = (J[side + "ForeArm"], J[side + "Hand"], 0.04, False)
        segments[side + "Hand"] = (J[side + "Hand"], J[side + "HandMiddle4"], 0.03, False)
        segments[side + "UpLeg"] = (J[side + "UpLeg"], J[side + "Leg"], 0.08, False)
        segments[side + "Leg"] = (J[side + "Leg"], J[side + "Foot"], 0.055, False)
        segments[side + "Foot"] = (J[side + "Foot"], J[side + "ToeBase"], 0.045, False)
    x, y = points[:, 0], points[:, 1]
    allowed = np.zeros((len(points), len(names)), dtype=bool)

    def allow(where, bones):
        allowed[np.ix_(where, [names.index(b) for b in bones])] = True
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        mine = sign * x >= 0
        arm = (sign * x > mark["armpit"]) & (y > mark["pit_y"] - 0.01)
        leg = (y < mark["crotch"] + 0.03) & mine
        allow(arm, ["Spine2", side + "Shoulder", side + "Arm", side + "ForeArm", side + "Hand"])
        allow(leg, ["Hips", side + "UpLeg", side + "Leg", side + "Foot"])
        allow(mine & ~arm & ~leg, ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
                                   side + "Shoulder", side + "Arm", side + "UpLeg"])
    d = np.empty((len(points), len(names)))
    d[:] = np.inf
    for i, name in enumerate(names):
        if name not in segments:                                 # 손가락 뼈는 이 방식에서는 쓰지 않는다 (손 전체가 Hand를 따른다)
            continue
        a, b, radius, flat = segments[name]
        scale = np.array([0.3, 1.0, 0.3]) if flat else np.ones(3)
        pa, ab = (points - a) * scale, (b - a) * scale
        t = np.clip((pa @ ab) / (ab @ ab), 0.0, 1.0)
        d[:, i] = np.linalg.norm(pa - t[:, None] * ab, axis=1) - radius
    d = np.where(allowed, d, np.inf)
    w = np.exp(-(d - d.min(axis=1, keepdims=True)) / WEIGHT_SOFTNESS)
    order = np.argsort(-w, axis=1)[:, :4]
    top = np.take_along_axis(w, order, axis=1)
    top[top < 0.02] = 0.0
    top /= top.sum(axis=1, keepdims=True)
    return order.astype(np.int32), top.astype(np.float32)


class Conform:
    """형상의 윤곽을 그림의 윤곽에 맞춰 주는 좌표 변환 (한 방향).

    형상과 그림은 윤곽이 조금씩 다르다 (머리 폭, 팔 굵기). 그대로 투영하면 눈썹이 이마 옆으로 밀리는 식으로
    어긋난다. 그래서 높이는 기준점(가랑이, 팔, 목)끼리, 가로는 같은 높이의 윤곽 구간끼리 맞춰서 읽는다.
    """
    STEP = 0.002

    def __init__(self, shape_view, drawing, shape_mark, drawn_mark, height):
        keys = ("crotch", "pit_y", "arm_y", "neck_y")
        self.from_y = np.array([0.0] + [shape_mark[k] for k in keys] + [height])
        self.to_y = np.array([0.0] + [drawn_mark[k] for k in keys] + [height])
        if np.any(np.diff(self.from_y) <= 0) or np.any(np.diff(self.to_y) <= 0):
            self.from_y = self.to_y = np.array([0.0, height])
        rows = np.arange(0.0, height, self.STEP)
        self.knots = np.tile(np.array([-20.0, -10.0, 10.0, 20.0]), (len(rows), 1))   # 맞출 수 없는 줄은 그대로 읽는다
        self.values = self.knots.copy()
        for i, y in enumerate(rows):
            mine = [((a - shape_view.center) / shape_view.ppm, (b - shape_view.center) / shape_view.ppm)
                    for a, b in shape_view.spans(shape_view.row(y))]
            theirs = [((a - drawing.center) / drawing.ppm, (b - drawing.center) / drawing.ppm)
                      for a, b in drawing.spans(drawing.row(np.interp(y, self.from_y, self.to_y)))]
            if len(mine) != len(theirs) or len(mine) not in (1, 2):
                continue
            if len(mine) == 1:
                self.knots[i] = [mine[0][0], mine[0][1], mine[0][1] + 10, mine[0][1] + 20]
                self.values[i] = [theirs[0][0], theirs[0][1], theirs[0][1] + 10, theirs[0][1] + 20]
            else:
                self.knots[i] = [mine[0][0], mine[0][1], mine[1][0], mine[1][1]]
                self.values[i] = [theirs[0][0], theirs[0][1], theirs[1][0], theirs[1][1]]

    def __call__(self, horizontal, y):
        row = np.clip(np.round(y / self.STEP).astype(int), 0, len(self.knots) - 1)
        knots, values = self.knots[row], self.values[row]
        segment = (horizontal > knots[:, 1]).astype(int) + (horizontal > knots[:, 2]).astype(int)
        pick = np.arange(len(row))
        x0, x1 = knots[pick, segment], knots[pick, segment + 1]
        f0, f1 = values[pick, segment], values[pick, segment + 1]
        return f0 + (horizontal - x0) * (f1 - f0) / np.maximum(x1 - x0, 1e-6), np.interp(y, self.from_y, self.to_y)


def project_colors(points, normals, views, maps, conform, forced=None):
    """점마다 네 그림에서 색을 받는다. 그 방향에서 몸의 다른 부분에 가려진 점은 그 그림을 건너뛴다.

    그림을 비스듬히 보는 점은 윤곽선의 어두운 색을 받기 쉽다. 그래서 그림을 똑바로 보는 점(믿을 만한 점)의 색을 따로 모아 두고,
    비스듬한 점은 그 정도만큼, 어느 그림에도 안 보이는 점(손등, 손바닥, 허벅지 안쪽, 어깨 위)은 전부 가까운 믿을 만한 점의 색으로 채운다.
    """
    total = np.zeros((len(points), 3))
    weight = np.zeros(len(points))
    best = np.zeros(len(points))
    for name, direction in DIRECTIONS.items():
        facing = normals @ np.array(direction, dtype=float)
        seen = (facing > 0.15) & visible(points, name, maps)
        share = np.where(seen, facing ** 2, 0.0)
        total += views[name].sample(*conform[name](HORIZONTAL[name](points), points[:, 1])) * share[:, None]
        weight += share
        best = np.maximum(best, np.where(seen, facing, 0.0))
    known = weight > 0.04
    color = np.zeros((len(points), 3))
    color[known] = total[known] / weight[known, None]
    sure = known & (best > 0.6)
    trust = np.where(known, np.clip((best - 0.35) / 0.25, 0.0, 1.0), 0.0)
    if forced is not None:                                       # 따로 만든 손: 그림의 손과 모양이 달라 그림에서 읽지 않는다
        trust[forced] = 0.0
        sure &= ~forced
    need = trust < 1.0
    if need.any() and sure.any():
        # 안 보이는 면에서 앞뒤 그림의 무늬를 이어 간다: 그 면과 그림 평면(XY)이 함께 갖는 방향의 좌표가 같은 점을 찾는다.
        # 어깨 위(법선이 위)는 X가 같은 점, 허벅지 안쪽(법선이 옆)은 높이가 같은 점. 그래야 어깨를 넘어가는 끈이 톱니 없이 이어진다.
        shared = np.cross(normals[need], [0.0, 0.0, 1.0])
        length = np.linalg.norm(shared, axis=1, keepdims=True)
        shared = np.where(length > 0.3, shared / np.maximum(length, 1e-9), 0.0)
        source, colors = points[sure], color[sure]
        fill = np.zeros((int(need.sum()), 3))
        targets = points[need]
        for start in range(0, len(targets), 20000):               # 가까운 후보 32개 중에서 그 방향의 좌표가 가장 가까운 5개
            part = slice(start, start + 20000)
            _, near = cKDTree(source).query(targets[part], k=32)
            delta = source[near] - targets[part][:, None, :]
            along = (delta * shared[part][:, None, :]).sum(axis=2)
            score = along ** 2 + 0.06 * ((delta ** 2).sum(axis=2) - along ** 2)
            best5 = np.take_along_axis(near, np.argsort(score, axis=1)[:, :5], axis=1)
            fill[part] = np.median(colors[best5], axis=1)
        color[need] = trust[need, None] * color[need] + (1 - trust[need, None]) * fill
    if forced is not None and forced.any() and sure.any():       # 따로 만든 손: 손목 둘레의 피부색 한 가지로 칠한다 (얼룩이 지지 않게)
        tree = cKDTree(points[sure])
        for sign in (1.0, -1.0):
            side = forced & (points[:, 0] * sign > 0)
            if side.any():
                wrist = points[side][np.argmin(points[side, 0] * sign)]
                _, near = tree.query(wrist, k=min(3000, int(sure.sum())))
                color[side] = np.median(color[sure][near], axis=0)
    # 위를 보는 면(어깨 위, 승모근)은 그림에서 아주 비스듬히 읽혀 무늬의 가장자리가 톱니처럼 된다. 둘레 2cm쯤의 중앙값으로 고른다.
    upward = normals[:, 1] > 0.35
    if forced is not None:
        upward &= ~forced
    if upward.any():
        some = np.arange(0, len(points), 6)                      # 여섯 칸에 하나만 써서 60개가 반경 2cm쯤이 되게 한다
        tree = cKDTree(points[some])
        for _ in range(2):
            _, near = tree.query(points[upward], k=60)
            color[upward] = np.median(color[some][near], axis=1)
    if os.environ.get("BODYKIT_DEBUG"):
        np.savez(os.environ["BODYKIT_DEBUG"], points=points, normals=normals, color=color, best=best, trust=trust, known=known)
    return color, known


def render(positions, faces, colors_at, view, size=640):
    """확인용 그림: 점을 뿌려 정사영으로 그린다."""
    rng = np.random.default_rng(1)
    a, b, c = positions[faces[:, 0]], positions[faces[:, 1]], positions[faces[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    pick = rng.choice(len(faces), size=1_200_000, p=area / area.sum())
    r1, r2 = rng.random(len(pick)), rng.random(len(pick))
    root = np.sqrt(r1)
    w = np.stack([1 - root, root * (1 - r2), root * r2], axis=1)
    p = (positions[faces[pick]] * w[:, :, None]).sum(axis=1)
    color = colors_at(pick, w)
    axis = {"front": (0, 2, 1.0), "back": (0, 2, -1.0), "left": (2, 0, 1.0)}[view]
    horizontal = p[:, axis[0]] * (1.0 if view == "front" else -1.0)
    depth = p[:, axis[1]] * axis[2]
    extent = 1.0
    px = np.clip(((horizontal / extent) * 0.5 + 0.5) * size, 0, size - 1).astype(int)
    py = np.clip((1.0 - (p[:, 1] + 0.05) / (2 * extent)) * size, 0, size - 1).astype(int)
    order = np.argsort(depth)
    image = np.full((size, size, 3), 0.24)
    image[py[order], px[order]] = color[order]
    return (np.clip(image, 0, 1) * 255).astype(np.uint8)


def blender_mesh(full_v, full_f, J, names, folder):
    """Blender로 면을 새로 깔고 가중치를 준다 (blender_body.py). Blender가 없으면 None.

    찾는 순서: 환경 변수 BLENDER(실행 파일 경로), PATH의 blender, 이 파이썬의 bpy 모듈.
    """
    script = os.path.join(HERE, "blender_body.py")
    program = os.environ.get("BLENDER") or shutil.which("blender")
    if program:
        command = [program, "--background", "--python", script, "--"]
    elif importlib.util.find_spec("bpy"):
        command = [sys.executable, script]
    else:
        return None
    os.makedirs(folder, exist_ok=True)
    source, target = os.path.join(folder, "blender_in.npz"), os.path.join(folder, "blender_out.npz")
    joint_names = sorted(J)
    np.savez(source, verts=full_v, faces=full_f, joint_names=np.array(joint_names), joint_positions=np.array([J[n] for n in joint_names]),
             bone_names=np.array(names), faces_target=np.int64(QUADS))
    done = subprocess.run(command + [source, target], capture_output=True, text=True)
    for line in done.stdout.splitlines():
        if "[Blender" in line:
            print(line)
    if done.returncode != 0 or not os.path.exists(target):
        sys.exit("Blender 단계 실패:\n" + done.stdout[-1500:] + done.stderr[-1500:])
    out = np.load(target)
    os.remove(source)
    os.remove(target)
    return out["verts"], out["faces"], out["bones"], out["weights"], int(out["hand_start"])


def main(sex):
    height = HEIGHT[sex]
    views = {name: View(os.path.join(SRC, sex, name + ".png"), height) for name in ("front", "left", "back", "right")}
    print("[1] 기준점 (%s, 키 %.2f m)" % (sex, height))
    drawn = landmarks(views["front"], views["left"], height)     # 그림의 중심(가로 0 m, 앞뒤 0 m)도 여기서 정해진다
    back_head = views["back"].spans(views["back"].row(height - 0.06))[0]
    views["back"].center = 0.5 * (back_head[0] + back_head[1])
    right_hip = views["right"].spans(views["right"].row(drawn["crotch"] + 0.10))
    views["right"].center = 0.5 * (right_hip[0][0] + right_hip[-1][1])

    print("[2] 형상")
    shape_path = os.path.join(SRC, sex, "shape.glb")
    if os.path.exists(shape_path):
        source = "Hunyuan3D-2mv"
        full_v, full_f, overlap = load_shape(shape_path, views, height)
        print("  %s 형상: 삼각형 %d, 옆 그림과 겹침 %.2f" % (source, len(full_f), overlap))
        cloud = surface_points(full_v, full_f, 3_000_000)
        mark = landmarks(silhouette(cloud, "front", height), silhouette(cloud, "left", height), height)
    else:
        source = "silhouette"
        mark = drawn
        occupancy, lo = build_volume(views["front"], views["left"], mark, height)
        full_v, full_f, _, _ = measure.marching_cubes(occupancy, level=0.5, spacing=(VOXEL,) * 3)
        pieces = int(measure.label(occupancy > 0.5, connectivity=1).max())
        full_v, full_f = full_v + lo, full_f.astype(np.int64)
        print("  윤곽으로 쌓은 형상: 삼각형 %d, 덩어리 %d" % (len(full_f), pieces))
        if pieces != 1:
            sys.exit("몸이 한 덩어리가 아니다. 그림의 윤곽을 확인할 것")
        a3, b3, c3 = full_v[full_f[:, 0]], full_v[full_f[:, 1]], full_v[full_f[:, 2]]
        if np.einsum("ij,ij->", a3, np.cross(b3, c3)) < 0:        # 바깥에서 볼 때 반시계 방향으로
            full_f = full_f[:, ::-1].copy()
    print("  손끝 %.3f, 팔 높이 %.3f, 겨드랑이 x %.3f y %.3f, 가랑이 %.3f, 목 %.3f, 다리 x %s" % (
        mark["tip"], mark["arm_y"], mark["armpit"], mark["pit_y"], mark["crotch"], mark["neck_y"],
        ", ".join("%.3f" % x for x in mark["leg_x"])))
    J = reference_joints(mark, height)
    table = bone_table(J, mark)
    names = list(table.keys())
    made = blender_mesh(full_v, full_f, J, names, os.path.join(OUT, sex))
    if made is not None:
        verts, faces, bones, weights, hand_start = made
        tool = "Blender"
    else:
        tool = "simplify"
        hand_start = None
        print("  Blender를 찾지 못해 단순화와 거리 가중치로 만든다")
        verts, faces = fast_simplification.simplify(full_v.astype(np.float32), full_f.astype(np.int32), target_count=TRIANGLES)
        verts, faces = np.asarray(verts, dtype=np.float64), np.asarray(faces, dtype=np.int64)
        bones, weights = skin_weights(verts, J, mark, names)

    print("[3] 체형 맞춤")
    design = to_design(verts, bones, weights, table, names)
    made_hand = np.zeros(len(verts), dtype=bool)                 # Blender에서 따로 만든 손의 꼭짓점
    if hand_start is not None:
        made_hand[hand_start:] = True
    design = relax_joints(design, faces, ~made_hand)
    for label, (p_r, c_r, p_d, c_d, _) in table.items():
        if c_r is not None and label in ("Spine", "LeftArm", "LeftForeArm", "LeftUpLeg", "LeftLeg", "Neck"):
            print("  %-12s 길이 %.3f -> %.3f m (%.2f배)" % (label, np.linalg.norm(c_r - p_r), np.linalg.norm(c_d - p_d),
                                                       np.linalg.norm(c_d - p_d) / np.linalg.norm(c_r - p_r)))
    print("  설계 자세: 키 %.3f m, 가장 낮은 점 %.3f, 손끝 %.3f" % (design[:, 1].max(), design[:, 1].min(), design[:, 0].max()))

    print("[4] UV와 색")
    atlas = xatlas.Atlas()
    atlas.add_mesh(design.astype(np.float32), faces.astype(np.uint32))
    pack = xatlas.PackOptions()
    pack.padding, pack.resolution = 4, TEXTURE
    atlas.generate(pack_options=pack)
    mapping, uv_faces, uv = atlas[0]
    uv_faces = uv_faces.astype(np.int64)
    reference, positions = verts[mapping], design[mapping]
    reference_normals = vertex_normals(verts, faces)[mapping]
    tri_of, bary = rasterize_uv(uv, uv_faces, TEXTURE)
    filled = tri_of >= 0
    corners, share = uv_faces[tri_of[filled]], bary[filled][:, :, None]
    texel_p = (reference[corners] * share).sum(axis=1)
    texel_n = (reference_normals[corners] * share).sum(axis=1)
    texel_n /= np.linalg.norm(texel_n, axis=1, keepdims=True) + 1e-12
    cloud = surface_points(full_v, full_f, 3_000_000)
    conform = {name: Conform(silhouette(cloud, name, height), views[name], mark, drawn, height) for name in DIRECTIONS}
    texel_hand = made_hand[mapping][corners].any(axis=1)
    color, known = project_colors(texel_p, texel_n, views, depth_maps(full_v, full_f), conform, texel_hand)
    known &= ~texel_hand
    print("  텍스처 칸 %d개 중 그림에서 직접 색을 받은 비율 %.1f%%" % (len(color), known.mean() * 100))
    _, nearest = ndimage.distance_transform_edt(~filled, return_indices=True)
    image = np.zeros((TEXTURE, TEXTURE, 4))
    image[filled, :3] = color                                    # 알파 0: 그림의 색 그대로 (피부색을 곱하지 않는다)
    image = image[nearest[0], nearest[1]]
    texture = (np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)

    print("[5] 저장")
    folder = os.path.join(OUT, sex)
    os.makedirs(folder, exist_ok=True)
    normals = vertex_normals(design, faces)[mapping]
    with open(os.path.join(folder, "mesh.bin"), "wb") as f:
        for array, kind in ((positions, "<f4"), (normals, "<f4"), (uv, "<f4"), (bones[mapping], "<i4"), (weights[mapping], "<f4"), (uv_faces, "<i4")):
            f.write(np.ascontiguousarray(array).astype(kind).tobytes())
    json.dump(dict(name=sex, shape_source=source, mesh_tool=tool, vertex_count=len(positions), triangle_count=len(uv_faces), bones=names, texture="albedo.png",
                   layout="positions f32x3, normals f32x3, uv f32x2, bones i32x4, weights f32x4, indices i32x3",
                   height=float(positions[:, 1].max()), lowest=float(positions[:, 1].min()),
                   reference_height=height, landmarks={k: (v if isinstance(v, list) else float(v)) for k, v in mark.items()}),
              open(os.path.join(folder, "mesh.json"), "w"), indent=2)
    Image.fromarray(texture).save(os.path.join(folder, "albedo.png"))
    # 확인용 마스크: 골반 아래를 전부 덮는다 (tests/assembly_test.gd와 렌더 확인에 쓴다)
    lower = np.zeros((TEXTURE, TEXTURE), dtype=np.uint8)
    lower[filled] = np.where(texel_p[:, 1] < J["Hips"][1] - 0.02, 255, 0)
    Image.fromarray(lower[nearest[0], nearest[1]]).resize((512, 512), Image.BILINEAR).save(os.path.join(folder, "test_mask_lower.png"))
    # 확인용 그림: 위 = 그림 좌표(기준 그림과 비교), 아래 = 설계 자세
    tex = texture[:, :, :3].astype(np.float32) / 255.0

    def colors_at(pick, w):
        st = (uv[uv_faces[pick]] * w[:, :, None]).sum(axis=1)
        return tex[np.clip((st[:, 1] * TEXTURE).astype(int), 0, TEXTURE - 1), np.clip((st[:, 0] * TEXTURE).astype(int), 0, TEXTURE - 1)]
    tiles = [np.concatenate([render(shape, uv_faces, colors_at, view) for view in ("front", "left", "back")], axis=1)
             for shape in (reference, positions)]
    Image.fromarray(np.concatenate(tiles, axis=0)).save(os.path.join(folder, "preview.png"))
    print("  %s: 꼭짓점 %d, 삼각형 %d" % (sex, len(positions), len(uv_faces)))


if __name__ == "__main__":
    for which in (sys.argv[1:] or ["male", "female"]):
        main(which)
