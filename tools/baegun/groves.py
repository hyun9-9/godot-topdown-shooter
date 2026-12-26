"""Bake 2 m ground shading, verges and decorative trees against all adjoining OSM geometry."""
import pickle
import struct
import zlib
from collections import defaultdict

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, maximum_filter

from common import CACHE, OUT, SIZE, land


def bake():
    streets, buildings = pickle.loads((CACHE / 'base.bin').read_bytes())
    length = SIZE // 2
    raster = Image.new('L', (length, length))
    brush = ImageDraw.Draw(raster)
    # Extend past the paved surface by a tree trunk clearance, including corner overlaps.
    for k, f, w, pts in streets:
        line = list(map(tuple, pts * .5))
        width = int(np.ceil(.5*w)) + 2
        brush.line(line, fill=128, width=width, joint='curve')
    shadows = np.array(raster)
    brush.rectangle((0, 0, length, length), 0)
    for k, pts, ends in buildings:
        brush.polygon(list(map(tuple, pts[:ends[0]] * .5)), fill=255)
    walls = np.array(raster)
    del brush, raster
    rng = np.random.default_rng(103)
    cover = land()
    verges = maximum_filter(shadows, size=5) > 0
    blocked = (maximum_filter(walls, size=3) > 0) | (shadows > 0)
    # One sample per 8 m square, jittered off the grid. The 2 m pixel centres are odd metres.
    grid = np.arange(0, length, 4, dtype='i2')
    def offsets():
        return rng.integers(0, 4, size=(len(grid), len(grid)), dtype='i2')
    xs, ys = grid + offsets(), grid[:, None] + offsets()
    c = cover[ys, xs]
    street = verges[ys, xs]
    density = np.select([c==2, c==6, c==4, c==1, c==3],
                        [.91, .46, .16+.27*street, .042+.39*street, .025+.23*street], 0.)
    valid = ~blocked[ys, xs] & (density > rng.random(c.shape, dtype=np.float32))
    a, b = xs[valid], ys[valid]
    pine = (rng.random(len(a)) < np.where(c[valid]==2, .46, .06))
    types = np.where(c[valid]==2, 0, 2) + pine
    del xs, ys, valid, c, grid, density, street
    print('trees', len(a), 'conifers', pine.sum(), flush=True)
    # A narrow grass verge in developed land and soft contact under crowns and walls.
    lawn = np.zeros_like(cover)
    lawn[b, a] = 255
    mask = gaussian_filter(lawn, 1.18)
    shade = np.minimum(mask.astype('u2')*2, 70).astype('u1')
    shade = np.maximum(shade, gaussian_filter(walls, 1.55)//2)
    mask = ((mask >= 8) & ~blocked & np.isin(cover, [1, 4, 6])).astype('u1') * 128
    surface = (np.maximum(shade, gaussian_filter(shadows, .95)//4) & 240) | mask
    tiles = (SIZE + 255)//256
    surface = np.pad(surface, ((1, 1+tiles*128-length),)*2, mode='edge')
    packets = defaultdict(bytearray)
    for x, y, kind in zip((a*2+1).tolist(), (b*2+1).tolist(), types.tolist()):
        packets[(y//256)*tiles+x//256].extend((x%256, y%256, kind))
    # Independently compressed 256 m cells. Include 1 texel of apron for filtering.
    with (OUT/'groves.bwf').open('wb') as f:
        f.write(b'BWG1')
        f.seek(4+4*(tiles*tiles+1))
        offsets_list = []
        for key in range(tiles*tiles):
            y, x = divmod(key, tiles)
            slab = surface[y*128:y*128+130, x*128:x*128+130]
            offsets_list.append(f.tell())
            f.write(zlib.compress(slab.tobytes()+packets[key], level=6))
        offsets_list.append(f.tell())
        f.seek(4)
        f.write(struct.pack('<%dI'%len(offsets_list), *offsets_list))


if __name__ == '__main__':
    bake()
