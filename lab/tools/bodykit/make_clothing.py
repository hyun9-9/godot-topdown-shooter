"""몸에서 기본 옷을 만든다: 덮는 범위를 정해 몸 표면을 잘라 내고, 바깥으로 띄우고, 마스크를 만든다.

    python tools/bodykit/make_clothing.py            남녀 모두, 모든 옷
    python tools/bodykit/make_clothing.py male       한쪽만

입력: tools/bodykit/out/<성별>/mesh.bin, mesh.json  (sheet_body.py의 결과. 설계 자세)
출력: tools/bodykit/out/clothing/<옷>/<성별>.bin, <성별>.json, mask_m.png, mask_f.png, item.json, albedo.png, thumb.png
      세트 이름은 "basic" (basic_shirt, basic_pants, basic_gloves, basic_boots). Blender 착장(export_outfit.py)과 같은 형식이다.
      Godot 리소스로는 tools/bodykit/build_clothing.gd가 바꾼다.

만드는 방법 (옷마다 ITEMS에 규칙이 있다)
 1. 범위: 몸의 꼭짓점마다 "옷 안쪽이면 양수"인 값(단위 m)을 계산한다. 높이, 팔다리를 따라 잰 거리, 뼈 가중치로 만든다.
    값이 0인 선을 따라 삼각형을 잘라서 끝단(소매 끝, 바짓단)이 면의 모양과 관계없이 매끈하다.
 2. 띄우기: 법선 방향으로 띄우고 여러 번 문질러 옷감처럼 편다. 문지른 뒤에도 몸에서 최소 거리만큼은 떨어지게 한다.
 3. 끝단: 끝단에서 몸 쪽으로 접어 넣는 면을 붙여 옷 속이 비어 보이지 않게 한다.
 4. 장식: 허리띠나 밑창처럼 색이 정해진 곳은 한 번 더 잘라 텍스처의 다른 칸을 보게 한다 (그곳은 색 곱하기를 받지 않는다).
 5. 마스크: 몸의 UV 위에 "이 옷이 덮는 곳"을 칠한다. 끝단에서 4mm 안쪽까지만 칠해서 끝단 아래로 빈틈이 보이지 않는다.
 6. UV2: 옷의 꼭짓점마다 바로 아래 몸 표면의 UV. 더 바깥 옷의 마스크가 이 옷도 가릴 수 있다.

옷끼리의 순서(order)는 부위마다 assets/character/clothing/slots.json에 있다. 숫자가 큰 옷이 바깥이다.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

import sheet_body as body
from sheet_body import DESIGN, rasterize_uv, vertex_normals
from thumbs import thumbnail

OUT = os.path.join(body.OUT, "clothing")
MASK = 512
MASK_INSET = 0.004                       # 마스크를 끝단에서 안쪽으로 줄이는 거리 (m)
SEX_CODE = {"male": "m", "female": "f"}
TORSO = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "RightShoulder"]


def group(names, dense, wanted):
    """뼈 묶음의 가중치 합 (꼭짓점마다 0~1)."""
    return dense[:, [i for i, n in enumerate(names) if wanted(n)]].sum(axis=1)


def fields(P, names, dense):
    """옷의 범위를 정할 때 쓰는 값들 (모두 설계 자세, 단위 m)."""
    out = {"y": P[:, 1]}
    neck = DESIGN["Head"] - DESIGN["Neck"]
    neck /= np.linalg.norm(neck)
    out["above_neck"] = (P - DESIGN["Neck"]) @ neck                                 # 목 뼈 시작점에서 머리 쪽으로
    out["from_neck"] = np.linalg.norm((P - DESIGN["Neck"]) - np.outer(out["above_neck"], neck), axis=1)   # 목 뼈의 축에서 옆으로
    for side in ("Left", "Right"):
        wrist, elbow = DESIGN[side + "Hand"], DESIGN[side + "ForeArm"]
        ankle, knee = DESIGN[side + "Foot"], DESIGN[side + "Leg"]
        out["past_wrist_" + side] = (P - wrist) @ ((wrist - elbow) / np.linalg.norm(wrist - elbow))   # 손목을 지나 손끝 쪽으로
        out["past_ankle_" + side] = (P - ankle) @ ((ankle - knee) / np.linalg.norm(ankle - knee))     # 발목을 지나 아래로
        out["arm_" + side] = group(names, dense, lambda n: n.startswith(side) and ("Arm" in n or "Hand" in n))
        out["leg_" + side] = group(names, dense, lambda n: n.startswith(side) and ("Leg" in n or "Foot" in n))
    out["belt"] = DESIGN["Hips"][1] + 0.075
    return out


def shirt(v):
    torso = np.minimum(v["y"] - (v["belt"] - 0.05), 0.035 - v["above_neck"])       # 허리띠 5cm 아래부터 목 3.5cm까지
    arms = {s: -v["past_wrist_" + s] - 0.005 for s in ("Left", "Right")}             # 손목 바로 앞까지
    rest = 1.0 - v["arm_Left"] - v["arm_Right"]
    return rest * torso + v["arm_Left"] * arms["Left"] + v["arm_Right"] * arms["Right"]


def pants(v):
    top = v["belt"] - v["y"]
    legs = {s: -v["past_ankle_" + s] - 0.015 for s in ("Left", "Right")}             # 발목 조금 위까지
    rest = 1.0 - v["leg_Left"] - v["leg_Right"]
    return rest * top + v["leg_Left"] * legs["Left"] + v["leg_Right"] * legs["Right"]


def boots(v):
    rest = 1.0 - v["leg_Left"] - v["leg_Right"]
    return v["leg_Left"] * (v["past_ankle_Left"] + 0.11) + v["leg_Right"] * (v["past_ankle_Right"] + 0.11) - rest   # 발목 11cm 위부터


def shoe_height(p):
    # 다리를 벌린 설계 자세의 기울기를 되돌린다.
    angle = np.radians(body.skeleton["leg_spread_deg"])
    height = p[:, 1] * np.cos(angle) - np.abs(p[:, 0]) * np.sin(angle)
    return height - height.min()


def support_heel(p):
    # 발바닥의 아치가 그대로 드러나지 않도록 뒤꿈치 아래에만 두께를 보탠다.
    height = shoe_height(p)
    rear = np.clip((0.065 - p[:, 2]) / 0.145, 0.0, 1.0)
    bottom = np.clip((0.095 - height) / 0.060, 0.0, 1.0)
    gap = np.clip(height[rear > 0.85].min(initial=0.022) - 0.002, 0.0, 0.020)
    drop = np.minimum(0.70 * height, gap * rear**2 * (3.0 - 2.0 * rear) * bottom)
    angle = np.radians(body.skeleton["leg_spread_deg"])
    p[:, 0] += drop * np.sign(p[:, 0]) * np.sin(angle)
    p[:, 1] -= drop * np.cos(angle)


def gloves(v):
    rest = 1.0 - v["arm_Left"] - v["arm_Right"]
    return v["arm_Left"] * (v["past_wrist_Left"] + 0.03) + v["arm_Right"] * (v["past_wrist_Right"] + 0.03) - rest  # 손목 3cm 위부터


SLOTS = {entry["id"]: entry for entry in json.load(open(os.path.join(body.HERE, "..", "..", "assets", "character", "clothing", "slots.json"), encoding="utf-8"))["slots"]}
SET = "basic"
ITEMS = {
    # slot: 부위 (겹치는 순서는 slots.json). offset: 몸에서 띄우는 거리. smooth: 문지르는 횟수.
    # trim: 색이 정해진 장식 (범위 함수, 색). tint: 옷감의 기본 색 (캐릭터 정의에서 바꿀 수 있다)
    "basic_pants": dict(slot="bottom", label="Basic pants", cover=pants, offset=0.007, smooth=8, tint="#5a6249",
                        trim=(lambda v: v["y"] - (v["belt"] - 0.03), (0.16, 0.16, 0.17))),                      # 허리띠
    "basic_gloves": dict(slot="gloves", label="Basic gloves", cover=gloves, offset=0.004, smooth=1, tint="#26262a", trim=None),
    "basic_shirt": dict(slot="top", label="Basic shirt", cover=shirt, offset=0.010, smooth=6, tint="#6a7355",
                        trim=(lambda v: np.minimum(v["above_neck"] - 0.012, 0.085 - v["from_neck"]), (0.20, 0.20, 0.21))),   # 옷깃
    "basic_boots": dict(slot="shoes", label="Basic boots", cover=boots, offset=0.014, smooth=10, tint="#26262a",
                        trim=(lambda v: 0.020 - shoe_height(v["garment"]), (0.07, 0.07, 0.08))),                 # 밑창
}


def cut(faces, value, keep_both=False):
    """value가 0인 선을 따라 삼각형을 자른다.

    반환: (새 삼각형, 새 꼭짓점의 출처, 삼각형마다 양수 쪽인지)
    새 꼭짓점의 출처는 (i, j, t): 꼭짓점 i와 j 사이 t 지점. 원래 꼭짓점은 (i, i, 0).
    keep_both가 거짓이면 양수 쪽만 남긴다.
    """
    source = [(i, i, 0.0) for i in range(len(value))]
    made = {}

    def between(i, j):
        key = (min(i, j), max(i, j))
        if key not in made:
            a, b = key
            made[key] = len(source)
            source.append((a, b, float(value[a] / (value[a] - value[b]))))
        return made[key]

    result, inside = [], []
    for tri in faces:
        sign = value[tri] >= 0.0
        if sign.all() or not sign.any():
            if sign.all() or keep_both:
                result.append(tuple(tri))
                inside.append(bool(sign.all()))
            continue
        # 한 꼭짓점만 다른 쪽에 있도록 돌려 놓는다 (감는 방향은 그대로)
        lone = int(np.argmax(sign)) if sign.sum() == 1 else int(np.argmin(sign))
        a, b, c = (int(tri[(lone + k) % 3]) for k in range(3))
        ab, ca = between(a, b), between(c, a)
        lone_inside = bool(sign[lone])
        pieces = [((a, ab, ca), lone_inside), ((ab, b, c), not lone_inside), ((ab, c, ca), not lone_inside)]
        for piece, is_inside in pieces:
            if is_inside or keep_both:
                result.append(piece)
                inside.append(is_inside)
    return np.array(result, dtype=np.int64).reshape(-1, 3), source, np.array(inside, dtype=bool)


def mix(array, source):
    """cut이 돌려준 출처대로 꼭짓점 값을 섞는다."""
    i, j, t = (np.array(x) for x in zip(*source))
    t = t.reshape((-1,) + (1,) * (array.ndim - 1))
    return array[i] * (1 - t) + array[j] * t


def compact(faces, *arrays):
    """쓰는 꼭짓점만 남긴다."""
    used = np.unique(faces)
    remap = np.full(int(faces.max()) + 1, -1)
    remap[used] = np.arange(len(used))
    return (remap[faces],) + tuple(a[used] for a in arrays)


def weld(points):
    """같은 자리의 꼭짓점을 하나로 본다 (몸은 UV 경계에서 꼭짓점이 갈라져 있다). 반환: (대표 번호, 대표의 수)"""
    _, first, inverse = np.unique(np.round(points / 2e-5).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    return inverse.reshape(-1), len(first)


def make(sex, name, rule, mesh):
    P, N, UV, dense, F, names = mesh
    v = fields(P, names, dense)
    cover = rule["cover"](v)

    # 1. 범위대로 자른다
    faces, source, _ = cut(F, cover)
    if not len(faces):
        raise SystemExit("%s: 덮는 곳이 없다" % name)
    attrs = [mix(a, source) for a in (P, N, UV, dense, cover)]
    values = {k: mix(a, source) for k, a in v.items() if isinstance(a, np.ndarray)}
    faces, P1, N1, UV1, D1, C1, *rest = compact(faces, *attrs, *values.values())
    values = dict(zip(values.keys(), rest), belt=v["belt"])

    # 2. 띄우고 문지른다 (같은 자리의 꼭짓점은 함께 움직인다)
    same, count = weld(P1)
    base = np.zeros((count, 3))
    base[same] = P1
    welded = same[faces]
    normal = vertex_normals(base, welded)
    position = base + normal * rule["offset"]
    edges = np.unique(np.sort(np.concatenate([welded[:, [0, 1]], welded[:, [1, 2]], welded[:, [2, 0]]]), axis=1), axis=0)
    degree = np.bincount(edges.ravel(), minlength=count)[:, None]
    for _ in range(rule["smooth"]):
        total = np.zeros_like(position)
        np.add.at(total, edges[:, 0], position[edges[:, 1]])
        np.add.at(total, edges[:, 1], position[edges[:, 0]])
        position += 0.5 * (total / np.maximum(degree, 1) - position)
        height = ((position - base) * normal).sum(axis=1)
        short = height < rule["offset"] * 0.7
        position[short] += normal[short] * (rule["offset"] * 0.7 - height[short])[:, None]
    if name == "basic_boots":
        support_heel(position)
    out_normal = vertex_normals(position, welded)

    # 3. 끝단을 몸 쪽으로 접어 넣는다
    half = {}
    for tri in welded:
        for k in range(3):
            a, b = int(tri[k]), int(tri[(k + 1) % 3])
            half[(a, b)] = half.get((a, b), 0) + 1
    border = [(a, b) for (a, b) in half if (b, a) not in half]
    P2, N2 = position[same], out_normal[same]
    arrays = [P2, N2, UV1, D1]
    lip_faces = []
    if border:
        first = {}                                               # 대표 번호 -> 그 자리의 꼭짓점 하나
        for i, s in enumerate(same):
            first.setdefault(int(s), i)
        rim = sorted({a for edge in border for a in edge})
        twin = {s: len(P2) + k for k, s in enumerate(rim)}
        pick = np.array([first[s] for s in rim])
        tucked = base[rim] + normal[rim] * 0.0015
        arrays = [np.concatenate([P2, tucked]), np.concatenate([N2, -normal[rim]]), np.concatenate([UV1, UV1[pick]]), np.concatenate([D1, D1[pick]])]
        for a, b in border:                                      # 바깥 면의 모서리 a->b에서 안쪽으로 내려가는 면
            lip_faces += [(first[b], first[a], twin[a]), (first[b], twin[a], twin[b])]
        for key in values:
            if isinstance(values[key], np.ndarray):
                values[key] = np.concatenate([values[key], values[key][pick]])
    faces = np.concatenate([faces, np.array(lip_faces, dtype=np.int64).reshape(-1, 3)])
    P2, N2, UV2, D2 = arrays

    # 4. 장식: 텍스처의 왼쪽 칸은 색 곱하기를 받는 옷감, 오른쪽 칸은 색이 정해진 장식
    colour_uv = np.tile([0.25, 0.5], (len(P2), 1))
    if rule["trim"] is not None:
        values["garment"] = P2
        trim_value = rule["trim"][0](values)
        faces, source, is_trim = cut(faces, trim_value, keep_both=True)
        P2, N2, UV2, D2 = (mix(a, source) for a in (P2, N2, UV2, D2))
        # 장식 쪽 삼각형이 쓰는 꼭짓점은 복제해서 다른 칸을 보게 한다
        copy = {}
        for t in np.nonzero(is_trim)[0]:
            for k in range(3):
                i = int(faces[t, k])
                if i not in copy:
                    copy[i] = len(P2) + len(copy)
                faces[t, k] = copy[i]
        order = np.array(list(copy.keys()), dtype=np.int64)
        P2, N2, UV2, D2 = (np.concatenate([a, a[order]]) for a in (P2, N2, UV2, D2))
        colour_uv = np.concatenate([np.tile([0.25, 0.5], (len(P2) - len(order), 1)), np.tile([0.75, 0.5], (len(order), 1))])
    faces, P2, N2, UV2, D2, colour_uv = compact(faces, P2, N2, UV2, D2, colour_uv)
    N2 /= np.linalg.norm(N2, axis=1, keepdims=True) + 1e-12

    if name == "basic_boots":
        # 신발 밑면은 발 뼈에 고정한다. 발목 근처부터 원래의 정강이 가중치를 이어 준다.
        blend = np.clip((shoe_height(P2) - 0.045) / 0.065, 0.0, 1.0)
        blend = blend**2 * (3.0 - 2.0 * blend)
        D2 *= blend[:, None]
        feet = np.where(P2[:, 0] > 0, names.index("LeftFoot"), names.index("RightFoot"))
        D2[np.arange(len(P2)), feet] += 1.0 - blend

    top = np.argsort(-D2, axis=1)[:, :4]
    weight = np.take_along_axis(D2, top, axis=1)
    weight /= weight.sum(axis=1, keepdims=True)

    # 5. 마스크 (몸의 UV 위)
    tri_of, bary = rasterize_uv(UV, F, MASK)
    filled = tri_of >= 0
    texel = (cover[F[tri_of[filled]]] * bary[filled]).sum(axis=1)
    mask = np.zeros((MASK, MASK), dtype=bool)
    mask[filled] = texel > MASK_INSET
    _, nearest = ndimage.distance_transform_edt(~filled, return_indices=True)   # 섬 사이의 빈 칸도 가까운 값으로 (경계에서 번지지 않게)
    mask = mask[nearest[0], nearest[1]]

    folder = os.path.join(OUT, name)
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, sex + ".bin"), "wb") as f:
        for array, kind in ((P2, "<f4"), (N2, "<f4"), (colour_uv, "<f4"), (UV2, "<f4"), (top, "<i4"), (weight, "<f4"), (faces, "<i4")):
            f.write(np.ascontiguousarray(array).astype(kind).tobytes())
    covered = float(mask[filled].mean())
    json.dump(dict(name=name, body=sex, vertex_count=len(P2), triangle_count=len(faces), bones=names, covered=round(covered, 4)),
              open(os.path.join(folder, sex + ".json"), "w"), indent=1)
    Image.fromarray((mask * 255).astype(np.uint8)).save(os.path.join(folder, "mask_%s.png" % SEX_CODE[sex]))
    print("  %-16s %s: 꼭짓점 %d, 삼각형 %d, 몸의 %.1f%%를 덮음" % (name, sex, len(P2), len(faces), covered * 100))
    return P2, faces, colour_uv


def load(sex):
    folder = os.path.join(body.OUT, sex)
    meta = json.load(open(os.path.join(folder, "mesh.json")))
    n, names = meta["vertex_count"], meta["bones"]
    with open(os.path.join(folder, "mesh.bin"), "rb") as f:
        P = np.fromfile(f, "<f4", n * 3).reshape(-1, 3).astype(np.float64)
        N = np.fromfile(f, "<f4", n * 3).reshape(-1, 3).astype(np.float64)
        UV = np.fromfile(f, "<f4", n * 2).reshape(-1, 2).astype(np.float64)
        B = np.fromfile(f, "<i4", n * 4).reshape(-1, 4)
        W = np.fromfile(f, "<f4", n * 4).reshape(-1, 4).astype(np.float64)
        F = np.fromfile(f, "<i4").reshape(-1, 3).astype(np.int64)
    dense = np.zeros((n, len(names)))
    np.add.at(dense, (np.repeat(np.arange(n), 4), B.ravel()), W.ravel())
    return P, N, UV, dense, F, names


def main(sexes):
    os.makedirs(OUT, exist_ok=True)
    shown = {}
    for sex in sexes:
        print("[%s]" % sex)
        mesh = load(sex)
        for name, rule in ITEMS.items():
            made = make(sex, name, rule, mesh)
            if sex == "male" or name not in shown:
                shown[name] = made
    for name, rule in ITEMS.items():
        folder = os.path.join(OUT, name)
        trim = rule["trim"][1] if rule["trim"] else (0.0, 0.0, 0.0)
        # 텍스처: 왼쪽 절반 = 옷감(알파 1, 색 곱하기를 받는다), 오른쪽 절반 = 장식(알파 0, 적힌 색 그대로)
        texture = np.zeros((8, 16, 4), dtype=np.uint8)
        texture[:, :8] = (0, 0, 0, 255)
        texture[:, 8:] = tuple(int(c * 255 + 0.5) for c in trim) + (0,)
        Image.fromarray(texture, "RGBA").save(os.path.join(folder, "albedo.png"))
        points, faces, uv = shown[name]
        cloth = np.array([int(rule["tint"][i:i + 2], 16) / 255 for i in (1, 3, 5)])
        is_trim = (uv[faces][:, :, 0] > 0.5).all(axis=1)
        thumbnail(points, faces, np.where(is_trim[:, None], np.array(trim), cloth), os.path.join(folder, "thumb.png"))
        json.dump({"name": name, "label": rule["label"], "kind": "clothing", "slot": rule["slot"], "order": SLOTS[rule["slot"]]["order"],
                   "set": SET, "source": "make_clothing.py",
                   "mesh": {"male": name + "_m.res", "female": name + "_f.res"},
                   "mask": {"male": "mask_m.res", "female": "mask_f.res"},
                   "albedo": "albedo.res", "thumbnail": "thumb.res", "tint": True, "default_tint": rule["tint"], "roughness": 0.9},
                  open(os.path.join(folder, "item.json"), "w"), indent=2)


if __name__ == "__main__":
    main(sys.argv[1:] or ["male", "female"])
