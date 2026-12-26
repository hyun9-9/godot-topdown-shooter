"""Validate the runtime files, including all 79x79 streaming cells and both city diagonals."""
import json
import struct
import zlib

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.spatial import cKDTree

from common import OUT, SIZE, X, Y, land


def verify():
    city = json.loads((OUT/'city.json').read_text())
    assert city['size'] == SIZE == 20000 and city['origin'] == [X, Y]
    assert len(city['access']) == len(city['sites']) == 16
    heights = np.fromfile(OUT/'terrain.bwh', '<i2').reshape(1315, 1315)*.1
    inside = heights[32:1283, 32:1283]
    assert inside.max() > 500 and inside.min() > -50
    base = land()
    assert 0 < base.min() <= base.max() <= 8
    data = (OUT/'groves.bwf').read_bytes()
    assert data[:4] == b'BWG1'
    n = (SIZE+255)//256
    offsets = np.frombuffer(data, '<u4', n*n+1, 4)
    assert offsets[0] == 4+4*(n*n+1) and offsets[-1] == len(data)
    trees = 0
    for i, (start, end) in enumerate(zip(offsets, offsets[1:])):
        slab = zlib.decompress(data[start:end])
        assert 16900 <= len(slab) <= 16900+3072
        instances = np.frombuffer(slab, 'u1', offset=16900).reshape(-1, 3)
        if len(instances):
            y, x = divmod(i, n)
            points = instances[:, :2] + np.array([x, y])*256
            assert points.max() < SIZE and instances[:, 2].max() < 4
            assert not np.isin(base[points[:, 1]//2, points[:, 0]//2], [0, 8]).any()
            trees += len(instances)
    print(f'{n*n} tiles, {trees} trees, relief {inside.min():.1f} .. {inside.max():.1f} m')
    assert sorted(city["signs"].values()) == list(range(16))
    verify_entries(city)
    for mode in ("walk", "drive"):
        verify_graph(mode, city)


def verify_entries(city):
    raw = (OUT / "entries.bwi").read_bytes()
    tag, count = struct.unpack_from("<4sI", raw)
    row = struct.Struct("<qiiiiIf")
    assert tag == b"BWE2" and len(raw) == 8 + count * row.size
    keys = set()
    last = -(1 << 63)
    sites = set()
    for osm, x, y, u, v, edge, fraction in row.iter_unpack(raw[8:]):
        assert last <= osm and 0 < fraction < 1 and (x, y) != (u, v)
        last = osm
        keys.add((osm, x, y, u, v))
        if str(osm) in city["signs"]:
            sites.add(city["signs"][str(osm)])
    assert len(keys) == count and sites == set(range(len(city["sites"])))
    print(f"{count} unique thresholds including all {len(sites)} original landmarks")


def verify_graph(mode, city):
    raw = (OUT/(mode+".bwg")).read_bytes()
    tag, count, links = struct.unpack_from('<4sII', raw)
    assert tag == b"BW01"
    if mode == "walk":
        assert (count, links) == (city["nodes"], city["edges"])
    assert len(raw) == 12 + 8*(count+links)
    coords = np.frombuffer(raw, '<f4', count*2, 12).reshape(count, 2)
    assert np.isfinite(coords).all() and coords.min() >= 0 and coords.max() < SIZE
    a, b = np.frombuffer(raw, '<u4', offset=12+8*count).reshape(-1, 2).T
    assert (a < b).all() and b.max() < count
    weights = np.linalg.norm(coords[a]-coords[b], axis=1)
    graph = coo_matrix((weights, (a, b)), shape=(count, count)).tocsr()
    assert connected_components(graph, directed=False, return_labels=False) == 1
    search = cKDTree(coords)
    gaps, site_indices = search.query(city['access'])
    assert gaps.max() < (.01 if mode == "walk" else 200) and len(set(site_indices)) == 16
    corners = [[0, 0], [SIZE, SIZE], [0, SIZE], [SIZE, 0]]
    gaps, ids = search.query(corners)
    assert gaps.max() < (150 if mode == "walk" else 1500)
    paths = dijkstra(graph, directed=False, indices=[ids[0], ids[2], site_indices[0]])
    assert np.isfinite(paths).all()
    print(f'{mode} {count} vertices, {links} segments, {np.round(gaps).astype(int)} m to corners')
    print('NW to SE, SW to NE (km)', np.round([paths[0, ids[1]], paths[1, ids[3]]], 1)/1000)
    print('from 103 (m)', np.round(paths[2, site_indices]).astype(int))


if __name__ == '__main__':
    verify()
