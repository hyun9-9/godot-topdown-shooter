"""파츠의 미리보기 그림(착장 창의 카드)을 그린다. export_outfit.py와 make_clothing.py가 같이 쓴다."""
import numpy as np
from PIL import Image


def thumbnail(points, faces, colours, path, size=128, yaw=32.0, pitch=12.0):
    """앞에서 조금 옆으로 돌아간 방향에서 본 그림을 투명 배경 PNG로 저장한다.

    points: 꼭짓점 (Y가 위, 앞이 +Z), faces: 삼각형(바깥에서 반시계), colours: 삼각형마다 RGB(0~1)
    """
    extent = points.max(axis=0) - points.min(axis=0)
    if extent[0] > 2.5 * extent[1] and points[:, 0].min() < 0 < points[:, 0].max() and not (np.abs(points[:, 0]) < 0.05).any():
        keep = (points[faces][:, :, 0] > 0).all(axis=1)             # 장갑처럼 좌우로 멀리 떨어진 한 쌍은 한쪽만 그린다
        faces, colours = faces[keep], colours[keep]
        used = np.unique(faces)
        low3, high3 = points[used].min(axis=0), points[used].max(axis=0)
        points = np.clip(points, low3, high3)                       # 안 쓰는 꼭짓점이 그림의 범위를 넓히지 않게 한다
    a, b = np.radians(yaw), np.radians(pitch)
    turn = np.array([[np.cos(a), 0, -np.sin(a)], [0, 1, 0], [np.sin(a), 0, np.cos(a)]])
    tilt = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]])
    p = points @ turn.T @ tilt.T
    low, high = p[:, :2].min(axis=0), p[:, :2].max(axis=0)
    scale = (size * 2 - 16) / max(float((high - low).max()), 1e-6)   # 두 배 크기로 그린 뒤 줄여서 가장자리를 부드럽게
    big = size * 2
    px = np.stack([(p[:, 0] - (low[0] + high[0]) / 2) * scale + big / 2, big / 2 - (p[:, 1] - (low[1] + high[1]) / 2) * scale], axis=1)
    depth = p[:, 2]
    normal = np.cross(p[faces[:, 1]] - p[faces[:, 0]], p[faces[:, 2]] - p[faces[:, 0]])
    normal /= np.linalg.norm(normal, axis=1, keepdims=True) + 1e-12
    light = 0.5 + 0.5 * np.clip(normal @ np.array([0.35, 0.55, 0.76]), 0.0, 1.0)
    image = np.zeros((big, big, 4))
    zbuf = np.full((big, big), -np.inf)
    for t in np.nonzero(normal[:, 2] > 0)[0]:
        tri = px[faces[t]]
        lo = np.maximum(np.floor(tri.min(axis=0)).astype(int), 0)
        hi = np.minimum(np.ceil(tri.max(axis=0)).astype(int) + 1, big)
        if (hi <= lo).any():
            continue
        ys, xs = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
        (ax, ay), (bx, by), (cx, cy) = tri
        area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(area) < 1e-9:
            continue
        w0 = ((bx - xs) * (cy - ys) - (by - ys) * (cx - xs)) / area
        w1 = ((cx - xs) * (ay - ys) - (cy - ys) * (ax - xs)) / area
        w2 = 1 - w0 - w1
        ok = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        z = w0 * depth[faces[t, 0]] + w1 * depth[faces[t, 1]] + w2 * depth[faces[t, 2]]
        ok &= z > zbuf[ys, xs]
        zbuf[ys[ok], xs[ok]] = z[ok]
        image[ys[ok], xs[ok], :3] = np.clip(colours[t] * light[t], 0, 1)
        image[ys[ok], xs[ok], 3] = 1.0
    picture = Image.fromarray((image * 255 + 0.5).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
    picture.save(path)
