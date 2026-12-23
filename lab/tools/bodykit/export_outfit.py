"""Blender로 만든 착장(.blend)을 파츠별 게임용 옷으로 내보낸다.

    python tools/bodykit/export_outfit.py tools/blender_refs/ZZZ_parts/ZZZ_Base_Outfit.blend [--set 세트이름]
    (bpy 모듈이 있는 파이썬: pip install bpy. Blender에 든 파이썬에는 numpy 말고 다른 모듈이 없어서 쓸 수 없다)

컬렉션 이름 규칙 (옷을 새로 만들 때 이대로 짓는다)
    "M | 슬롯 | 파츠_이름"   남자 몸에 맞춘 것      예: "M | top | field_jacket"
    "F | 슬롯 | 파츠_이름"   여자 몸에 맞춘 것      예: "F | top | field_jacket"
  - 슬롯은 assets/character/clothing/slots.json에 있는 것: head, face, top, vest, pouches, back, gloves, belt, bottom, shoes
  - 파츠 이름은 영어 소문자와 밑줄. 게임의 폴더 이름과 캐릭터 정의에 그대로 쓰인다. 같은 슬롯에 이름이 다른 파츠를 여러 개 둘 수 있다.
  - 소매는 상의(top) 컬렉션에 같이 넣는다. 상의마다 어깨 구멍이 달라서 소매를 따로 두면 섞었을 때 틈이 난다.
  - 같은 이름의 컬렉션이 남녀 둘 다 있어야 한다. 컬렉션 안의 메시는 몇 개든 하나로 합친다.
  - 컬렉션에 사용자 속성 "set"(문자열)을 넣으면 그 세트에 들어간다. 없으면 --set 값(기본 trooper).
  예전 이름("M 02  Jacket" 같은 번호식)도 읽는다. LEGACY 표로 슬롯과 이름을 정하고, Jacket과 Sleeves는 한 파츠(top)로 합친다.

읽는 것: 위 컬렉션들. 모디파이어(베벨, 가중 법선)까지 적용하고 뼈대 모디파이어는 끄고 읽는다.
         몸은 "M | Base Male", "F | Base Female" (tools/bodykit/out/<성별>/mesh.bin과 꼭짓점이 같아야 한다).
쓰는 것: tools/bodykit/out/clothing/<파츠>/<성별>.bin, <성별>.json, mask_m.png, mask_f.png, albedo.png, thumb.png, item.json
         형식은 make_clothing.py와 같고, tools/bodykit/build_clothing.gd가 Godot 리소스로 바꾼다.

파츠마다
 - 색: 재질의 기본 색을 팔레트 텍스처 한 줄에 칸으로 넣고, 꼭짓점의 UV가 자기 재질의 칸을 가리킨다 (알파 0: 색 곱하기를 받지 않는다).
 - 가중치: 꼭짓점 그룹(뼈 이름)에서 큰 것 4개.
 - UV2: 가장 가까운 몸 표면의 UV (더 바깥 옷의 마스크로 이 파츠를 가릴 때 쓴다).
 - 마스크: 몸 표면의 점에서 바깥으로 다섯 방향(법선, 법선에서 40도 기운 네 방향)으로 8cm까지 쏴서
   법선 방향이 막히고 기운 네 방향 중 셋 이상이 막히면 "덮임". 여러 쪽에서 봐도 안 보이는 살만 지우므로 끝단 아래로 빈틈이 생기지 않는다.
 - 미리보기: 남자용 메시를 앞에서 조금 돌려 그린 128px 그림 (착장 창의 카드).
"""
import json
import os
import re
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "charkit"))
from charkit import rasterize_uv  # noqa: E402
from thumbs import thumbnail  # noqa: E402

OUT = os.path.join(HERE, "out", "clothing")
BODY_OUT = os.path.join(HERE, "out")
MASK = 512
REACH = 0.08                              # 마스크: 몸에서 이 거리 안에 파츠가 있어야 덮인 것으로 본다 (m)
TILT = np.radians(40.0)
SEXES = {"M": ("male", "m", "M | Base Male"), "F": ("female", "f", "F | Base Female")}
SLOTS = {entry["id"]: entry for entry in json.load(open(os.path.join(HERE, "..", "..", "assets", "character", "clothing", "slots.json"), encoding="utf-8"))["slots"]}
# 예전 번호식 컬렉션 이름 -> (게임에서 쓰는 이름, 슬롯). Jacket과 Sleeves는 한 파츠다.
LEGACY = {
    "Helmet": ("helmet", "head"), "Jacket": ("uniform_jacket", "top"), "Sleeves": ("uniform_jacket", "top"),
    "Gloves": ("gloves", "gloves"), "Trousers": ("cargo_trousers", "bottom"), "Boots": ("boots", "shoes"),
    "Vest": ("carrier_vest", "vest"), "Pouches": ("pouches", "pouches"), "Belt": ("belt", "belt"), "Pack": ("pack", "back"),
}


def parse(name):
    """컬렉션 이름에서 (성별 글자, 파츠 이름, 슬롯)을 읽는다. 파츠가 아니면 None."""
    found = re.match(r"^([MF]) \| (\w+) \| ([a-z0-9_]+)$", name)
    if found:
        if found.group(2) not in SLOTS:
            raise SystemExit("%s: 슬롯 '%s'은 slots.json에 없다" % (name, found.group(2)))
        return found.group(1), found.group(3), found.group(2)
    found = re.match(r"^([MF]) (\d\d)\s+(.+)$", name)
    if found and found.group(2) != "00" and found.group(3) in LEGACY:
        return (found.group(1),) + LEGACY[found.group(3)]
    return None


def mine(points):
    """Blender 좌표(Z가 위, 앞이 -Y) -> 게임 메시 좌표(Y가 위, 앞이 +Z)."""
    points = np.asarray(points, dtype=np.float64)
    return np.stack([points[:, 0], points[:, 2], -points[:, 1]], axis=1)


def srgb(linear):
    linear = np.clip(np.asarray(linear, dtype=np.float64), 0.0, 1.0)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def base_colour(material):
    if material and material.node_tree:
        for node in material.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                return tuple(node.inputs["Base Color"].default_value[:3]), float(node.inputs["Roughness"].default_value)
    return (0.5, 0.5, 0.5), 0.8


def read_part(collections, depsgraph):
    """컬렉션들의 메시를 합쳐서 (위치, 법선, 재질 이름, 꼭짓점 그룹 가중치 dict 목록, 삼각형)을 돌려준다. Blender 좌표."""
    positions, normals, materials, weights, triangles = [], [], [], [], []
    for obj in [o for collection in collections for o in collection.objects]:
        if obj.type != "MESH":
            continue
        mesh = obj.evaluated_get(depsgraph).to_mesh()
        mesh.calc_loop_triangles()
        names = {g.index: g.name for g in obj.vertex_groups}
        corner_normals = mesh.corner_normals
        for tri in mesh.loop_triangles:
            material = mesh.materials[tri.material_index] if mesh.materials else None
            for loop, vertex in zip(tri.loops, tri.vertices):
                triangles.append(len(positions))
                positions.append(mesh.vertices[vertex].co[:])
                normals.append(corner_normals[loop].vector[:])
                materials.append(material.name if material else "")
                weights.append({names[g.group]: g.weight for g in mesh.vertices[vertex].groups if g.group in names and g.weight > 0.0})
        obj.evaluated_get(depsgraph).to_mesh_clear()
    return np.array(positions), np.array(normals), materials, weights, np.array(triangles, dtype=np.int64).reshape(-1, 3)


def load_body(sex):
    folder = os.path.join(BODY_OUT, sex)
    meta = json.load(open(os.path.join(folder, "mesh.json")))
    n = meta["vertex_count"]
    with open(os.path.join(folder, "mesh.bin"), "rb") as f:
        P = np.fromfile(f, "<f4", n * 3).reshape(-1, 3).astype(np.float64)
        N = np.fromfile(f, "<f4", n * 3).reshape(-1, 3).astype(np.float64)
        UV = np.fromfile(f, "<f4", n * 2).reshape(-1, 2).astype(np.float64)
        f.seek(n * 32, 1)
        F = np.fromfile(f, "<i4").reshape(-1, 3).astype(np.int64)
    return P, N, UV, F, meta["bones"]


def tilted(normals):
    """법선마다 다섯 방향: 법선 그대로와 40도 기운 네 방향."""
    helper = np.where(np.abs(normals[:, [1]]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
    side = np.cross(normals, helper)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    other = np.cross(normals, side)
    rays = [normals]
    for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        rays.append(normals * np.cos(TILT) + (side * a + other * b) * np.sin(TILT))
    return rays


def main(path, default_set="trooper"):
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path), use_scripts=False)
    # 표시용 동작에서만 쓰는 손목 보정을 제외하고 원래 착장 자세로 내보낸다.
    outfit = bpy.context.scene.timeline_markers.get("Outfit")
    if outfit:
        bpy.context.scene.frame_set(outfit.frame)
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            for modifier in obj.modifiers:
                if modifier.type == "ARMATURE":
                    modifier.show_viewport = False
    depsgraph = bpy.context.evaluated_depsgraph_get()
    palettes, roughness, sets, previews = {}, {}, {}, {}
    found_parts = {}                                             # (파츠, 성별 글자) -> [컬렉션], 슬롯
    for collection in bpy.data.collections:
        parsed = parse(collection.name)
        if parsed:
            letter, item, slot = parsed
            found_parts.setdefault((item, letter), ([], slot))[0].append(collection)
            if collection.get("set"):
                sets[item] = str(collection["set"])
    for (item, letter), (collections, slot) in sorted(found_parts.items(), key=lambda entry: (entry[0][0], entry[0][1] != "M")):
        if (item, "M") not in found_parts or (item, "F") not in found_parts:
            raise SystemExit("%s: 남자용과 여자용 컬렉션이 둘 다 있어야 한다" % item)
        sex, code, body_name = SEXES[letter]
        order = SLOTS[slot]["order"]
        P, N, UV, F, bones = load_body(sex)
        body = bpy.data.objects[body_name]
        if len(body.data.vertices) != len(P) or np.abs(mine([v.co[:] for v in body.data.vertices]) - P).max() > 1e-4:
            raise SystemExit("%s: .blend의 몸이 tools/bodykit/out/%s/mesh.bin과 다르다. 착장을 지금 몸에 맞춰 다시 만들어야 한다" % (body_name, sex))

        position, normal, material, weight, triangle = read_part(collections, depsgraph)
        position, normal = mine(position), mine(normal)
        used = sorted(set(material))
        palette = palettes.setdefault(item, [])
        for name in used:
            if name not in palette:
                palette.append(name)
            roughness.setdefault(item, []).append(base_colour(bpy.data.materials.get(name))[1])

        dense = np.zeros((len(position), len(bones)))
        for i, groups in enumerate(weight):
            for name, value in groups.items():
                if name in bones:
                    dense[i, bones.index(name)] = value
        if (dense.sum(axis=1) < 1e-6).any():
            raise SystemExit("%s %s: 뼈 가중치가 없는 꼭짓점이 %d개 있다" % (item, sex, int((dense.sum(axis=1) < 1e-6).sum())))
        top = np.argsort(-dense, axis=1)[:, :4]
        share = np.take_along_axis(dense, top, axis=1)
        share /= share.sum(axis=1, keepdims=True)

        # UV2: 가장 가까운 몸 표면의 UV
        body_tree = BVHTree.FromPolygons([Vector(p) for p in P], [tuple(int(i) for i in f) for f in F])
        uv2 = np.zeros((len(position), 2))
        cache = {}
        for i, p in enumerate(position):
            key = tuple(np.round(p, 5))
            if key not in cache:
                location, _, index, _ = body_tree.find_nearest(Vector(p))
                a, b, c = P[F[index]]
                v0, v1, v2 = b - a, c - a, np.array(location) - a
                d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
                bottom = max(d00 * d11 - d01 * d01, 1e-18)
                s, t = (d11 * d20 - d01 * d21) / bottom, (d00 * d21 - d01 * d20) / bottom
                cache[key] = UV[F[index]].T @ np.array([1 - s - t, s, t])
            uv2[i] = cache[key]

        # 같은 꼭짓점(위치, 법선, 재질)을 합친다
        colour_index = np.array([palette.index(m) for m in material])
        packed = np.concatenate([np.round(position, 5), np.round(normal, 3), colour_index[:, None]], axis=1)
        _, first, inverse = np.unique(packed, axis=0, return_index=True, return_inverse=True)
        faces = inverse.reshape(-1)[triangle]

        # 마스크: 몸의 UV 칸마다 바깥 다섯 방향으로 쏜다
        tree = BVHTree.FromPolygons([Vector(p) for p in position[first]], [tuple(int(i) for i in f) for f in faces])
        tri_of, bary = rasterize_uv(UV, F, MASK)
        filled = tri_of >= 0
        corners, parts = F[tri_of[filled]], bary[filled][:, :, None]
        points = (P[corners] * parts).sum(axis=1)
        normals_at = (N[corners] * parts).sum(axis=1)
        normals_at /= np.linalg.norm(normals_at, axis=1, keepdims=True) + 1e-12
        low, high = position.min(axis=0) - REACH, position.max(axis=0) + REACH
        near = np.nonzero(((points > low) & (points < high)).all(axis=1))[0]
        covered = np.zeros(len(points), dtype=bool)
        rays = tilted(normals_at[near])
        for k, i in enumerate(near):
            start = Vector(points[i] + normals_at[i] * 0.0005)
            hits = [tree.ray_cast(start, Vector(ray[k]), REACH)[0] is not None for ray in rays]
            covered[i] = hits[0] and sum(hits[1:]) >= 3
        mask = np.zeros((MASK, MASK), dtype=bool)
        mask[filled] = covered
        _, nearest = ndimage.distance_transform_edt(~filled, return_indices=True)
        mask = mask[nearest[0], nearest[1]]

        folder = os.path.join(OUT, item)
        os.makedirs(folder, exist_ok=True)
        colour_uv = np.stack([np.zeros(len(first)), np.full(len(first), 0.5)], axis=1)   # U는 팔레트가 정해진 뒤에 채운다
        np.savez(os.path.join(folder, "_%s.npz" % sex), position=position[first], normal=normal[first], colour=colour_index[first],
                 uv2=uv2[first], bones=top[first], weights=share[first], faces=faces, colour_uv=colour_uv)
        Image.fromarray((mask * 255).astype(np.uint8)).save(os.path.join(folder, "mask_%s.png" % code))
        json.dump({"name": item, "label": item.replace("_", " ").capitalize(), "kind": "clothing", "slot": slot, "order": order,
                   "set": sets.get(item, default_set), "source": os.path.basename(path),
                   "mesh": {"male": item + "_m.res", "female": item + "_f.res"}, "mask": {"male": "mask_m.res", "female": "mask_f.res"},
                   "albedo": "albedo.res", "thumbnail": "thumb.res", "tint": False, "roughness": round(float(np.mean(roughness[item])), 2)},
                  open(os.path.join(folder, "item.json"), "w"), indent=2)
        if sex == "male":
            previews[item] = (position[first], faces, colour_index[first][faces[:, 0]])
        json.dump(dict(name=item, body=sex, vertex_count=len(first), triangle_count=len(faces), bones=bones, covered=round(float(covered.mean()), 4)),
                  open(os.path.join(folder, sex + ".json"), "w"), indent=1)
        print("  %-16s %s: 꼭짓점 %d, 삼각형 %d, 몸의 %.1f%%를 덮음, 재질 %s" % (item, sex, len(first), len(faces), covered.mean() * 100, used))

    # 팔레트가 정해졌으니 텍스처와 UV를 쓴다
    for item, palette in palettes.items():
        folder = os.path.join(OUT, item)
        block = 4
        texture = np.zeros((block, block * len(palette), 4), dtype=np.uint8)
        for k, name in enumerate(palette):
            colour = srgb(base_colour(bpy.data.materials.get(name))[0])
            texture[:, k * block:(k + 1) * block, :3] = np.round(colour * 255).astype(np.uint8)   # 알파 0: 적힌 색 그대로
        Image.fromarray(texture, "RGBA").save(os.path.join(folder, "albedo.png"))
        shades = np.array([srgb(base_colour(bpy.data.materials.get(name))[0]) for name in palette])
        points, triangles, index = previews[item]
        thumbnail(points, triangles, shades[index], os.path.join(folder, "thumb.png"))
        for sex in ("male", "female"):
            source = os.path.join(folder, "_%s.npz" % sex)
            if not os.path.exists(source):
                continue
            data = np.load(source)
            uv = np.stack([(data["colour"] + 0.5) / len(palette), np.full(len(data["colour"]), 0.5)], axis=1)
            with open(os.path.join(folder, sex + ".bin"), "wb") as f:
                for array, kind in ((data["position"], "<f4"), (data["normal"], "<f4"), (uv, "<f4"), (data["uv2"], "<f4"),
                                    (data["bones"], "<i4"), (data["weights"], "<f4"), (data["faces"], "<i4")):
                    f.write(np.ascontiguousarray(array).astype(kind).tobytes())
            os.remove(source)


if __name__ == "__main__":
    arguments = [a for a in sys.argv[1:] if a != "--"]
    chosen = "trooper"
    if "--set" in arguments:
        chosen = arguments[arguments.index("--set") + 1]
        del arguments[arguments.index("--set"):arguments.index("--set") + 2]
    main(arguments[-1], chosen)
