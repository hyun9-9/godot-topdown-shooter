import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.spatial import cKDTree


def prepare_image(image, max_size=1024, alpha_min=250, bg_tol=24.0):
    """Prepare a cropped foreground figure (PIL Image) for image-to-shape inference.

    - Preserves meaningful alpha; otherwise removes a flat border-connected
      background (median edge color + flood propagation from the border),
      keeping enclosed light regions that are not connected to the border.
    - Downsamples so the longest side is <= max_size.
    - Returns an RGBA PIL Image with the background transparent.
    - Raises ValueError for empty or blank input.
    """
    if image is None or not hasattr(image, "size"):
        raise ValueError("Input must be a PIL Image.")
    w, h = image.size
    if min(w, h) < 2:
        raise ValueError("Image is too small to contain a figure.")

    img = image.convert("RGBA")

    # Downsample first (cheaper, more stable)
    scale = max_size / float(max(w, h))
    if scale < 1.0:
        nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
        img = img.resize((nw, nh), Image.LANCZOS)

    arr = np.asarray(img).astype(np.uint8)
    rgb = arr[..., :3].astype(np.float32)
    alpha = arr[..., 3]
    H, W = alpha.shape

    # Meaningful alpha: some transparent pixels and a non-trivial foreground
    transparent = alpha < alpha_min
    if alpha.max() <= 10:
        raise ValueError("Image is transparent.")
    has_alpha = transparent.mean() > 0.001

    if has_alpha:
        fg = alpha > 10
        out_alpha = alpha.copy()
        out_alpha[~fg] = 0
    else:
        # Robust background estimate from the border (median color)
        bw = max(1, min(H, W) // 50)
        border = np.concatenate([
            rgb[:bw].reshape(-1, 3),
            rgb[-bw:].reshape(-1, 3),
            rgb[:, :bw].reshape(-1, 3),
            rgb[:, -bw:].reshape(-1, 3),
        ])
        bg = np.median(border, axis=0)

        # Distance from background color; adapt tolerance to border noise
        dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
        border_dist = np.sqrt(((border - bg) ** 2).sum(axis=1))
        tol = min(48.0, max(bg_tol, float(np.percentile(border_dist, 70)) * 1.5))

        # Cross gradual studio lighting changes, but stop at the figure's
        # outline even where black equipment is close to the background color.
        smooth_rgb = ndi.gaussian_filter(rgb, (0.8, 0.8, 0))
        gy, gx = np.gradient(smooth_rgb, axis=(0, 1))
        gradient = np.sqrt(np.sum(gx * gx + gy * gy, axis=2))
        wall = (dist > max(72.0, 2.5 * tol)) | (gradient > 3.0)
        wall = ndi.binary_closing(wall, structure=np.ones((3, 3), bool))
        similar = ~wall

        # Flood propagation from the border through bg-like pixels only
        labels, n = ndi.label(similar, structure=np.ones((3, 3), dtype=int))
        if n > 0:
            edge_labels = np.unique(np.concatenate([
                labels[0], labels[-1], labels[:, 0], labels[:, -1]
            ]))
            edge_labels = edge_labels[edge_labels > 0]
            bg_mask = np.isin(labels, edge_labels)
        else:
            bg_mask = np.zeros((H, W), dtype=bool)

        # A cast shadow can close the gap between the feet, trapping a patch
        # of the backdrop inside the first flood. Cross narrow shadow edges
        # only when their actual colors also occur in the exposed backdrop.
        palette = np.unique(arr[..., :3][bg_mask], axis=0)
        if 0 < len(palette) <= 2048:
            uncertain = ~bg_mask
            matches = bg_mask.copy()
            matches[uncertain] = cKDTree(palette).query(rgb[uncertain])[0] <= 2.5
            bg_mask = ndi.binary_propagation(bg_mask, mask=matches,
                                             structure=np.ones((3, 3), bool))
        fg = ~bg_mask
        # Clean speckle but keep enclosed light materials (they are already fg)
        fg = ndi.binary_opening(fg, structure=np.ones((3, 3), dtype=bool))
        out_alpha = np.where(fg, 255, 0).astype(np.uint8)

        # Feather the edge slightly to avoid hard halos
        soft = ndi.gaussian_filter(out_alpha.astype(np.float32), 0.8)
        out_alpha = np.where(fg, 255, np.clip(soft, 0, 255)).astype(np.uint8)
        out_alpha[~ndi.binary_dilation(fg, iterations=1)] = 0

    # Blank check: nothing left, or a single flat color
    if not fg.any() or fg.sum() < max(4, 0.0005 * H * W):
        raise ValueError("Image is blank: no foreground found.")
    if np.ptp(rgb[fg], axis=0).max() < 2 and not has_alpha and fg.all():
        raise ValueError("Image is blank: uniform color.")

    # Crop tightly to the foreground with a small margin
    ys, xs = np.where(out_alpha > 0)
    pad = max(2, int(0.02 * max(H, W)))
    y0, y1 = max(0, ys.min() - pad), min(H, ys.max() + 1 + pad)
    x0, x1 = max(0, xs.min() - pad), min(W, xs.max() + 1 + pad)

    result = arr.copy()
    result[..., 3] = out_alpha
    result[out_alpha == 0, :3] = 0
    return Image.fromarray(result[y0:y1, x0:x1])


SHEET_VIEWS = ("front", "left", "back", "right")


def split_sheet(image):
    """Split a turnaround sheet into its views, or return None for a single drawing.

    A sheet is one image with the same figure drawn three or four times side by
    side on a plain background, in the order front, left, back, right. "left"
    is the view in which the figure faces the left edge of the image (the
    viewer sees the figure's left side), as in Hunyuan3D-2mv's examples.
    Returns {"front": RGBA, "left": RGBA, "back": RGBA[, "right": RGBA]}.
    """
    try:
        flat = prepare_image(image, max_size=4096)
    except ValueError:
        return None
    alpha = np.asarray(flat.getchannel("A")) > 32
    filled = alpha.any(axis=0)
    edges = np.flatnonzero(np.diff(np.concatenate([[0], filled.astype(np.int8), [0]])))
    runs = [[a, b] for a, b in zip(edges[::2], edges[1::2])]
    # A gap narrower than 1% of the sheet is inside one figure (a hand beside a hip).
    merged = []
    for run in runs:
        if merged and run[0] - merged[-1][1] < 0.01 * alpha.shape[1]:
            merged[-1][1] = run[1]
        else:
            merged.append(run)
    if len(merged) not in (3, 4):
        return None
    heights = []
    for a, b in merged:
        rows = np.flatnonzero(alpha[:, a:b].any(axis=1))
        heights.append(rows[-1] + 1 - rows[0])
    if min(heights) < 0.8 * max(heights):       # Views of one figure are equally tall.
        return None
    views = {}
    for name, (a, b) in zip(SHEET_VIEWS, merged):
        rows = np.flatnonzero(alpha[:, a:b].any(axis=1))
        views[name] = flat.crop((int(a), int(rows[0]), int(b), int(rows[-1] + 1)))
    return views


def front_drawing(image):
    """The front view as a prepared RGBA figure, from a single drawing or a sheet."""
    views = split_sheet(image)
    return prepare_image(views["front"] if views else image)
