"""Build seekable 256 m Godot map cells from an entire Geofabrik country extract."""
from collections import Counter, defaultdict
from pathlib import Path
import argparse, hashlib, json, math, re, struct, time, zlib

import mapbox_earcut
import numpy as np
import osmium as osm
from pyproj import Transformer

CELL = 2560  # decimetres
PROJECT = Transformer.from_crs(4326, 5179, always_xy=True)
HEADER = struct.Struct('<BBHHHq')
ROAD = {
    'motorway': (1, 8.4), 'trunk': (2, 7.4), 'primary': (3, 7.2),
    'secondary': (4, 6.5), 'tertiary': (5, 6.1), 'residential': (6, 5.1),
    'living_street': (6, 4.4), 'unclassified': (6, 4.8), 'road': (6, 4.6),
    'busway': (5, 3.8), 'service': (7, 3.5), 'alley': (7, 2.7),
    'track': (8, 2.7), 'pedestrian': (9, 4.0), 'cycleway': (9, 2.2),
    'footway': (9, 1.7), 'path': (8, 1.5), 'steps': (10, 1.8),
    'bridleway': (8, 2), 'raceway': (5, 7), 'escape': (7, 3.5),
    'crossing': (9, 2.6), 'emergency_bay': (7, 3.5), 'link': (7, 3.6),
}
REMOVED = {'no', 'demolished', 'razed', 'destroyed', 'proposed', 'collapsed'}
DECIMAL = re.compile(r'\s*(\d+(?:[.,]\d+)?)\s*(?:m|미터)?\s*$')
LANES = re.compile(r'^\d+$')


def number(tag):
    m = DECIMAL.match(tag or '')
    return float(m.group(1).replace(',', '.')) if m else 0


def street(t):
    typ = t.get('highway')
    link = typ.endswith('_link')
    kind, width = ROAD[typ.removesuffix('_link')]
    tag = t.get('lanes', '')
    lanes = min(15, int(tag)) if LANES.fullmatch(tag) else 0
    actual = number(t.get('width'))
    if actual:
        width = actual
    elif lanes:
        width = lanes * (3.55 if kind <= 2 else 3.05) + .45
    elif link:
        width = 3.9
    elif t.get('service') == 'parking_aisle':
        width = 3.2
    flags = lanes or (2 if kind <= 5 and width >= 5.5 else 1)
    if t.get('bridge', 'no') != 'no': flags |= 16
    if t.get('tunnel', 'no') != 'no': flags |= 32
    if actual: flags |= 64
    if t.get('oneway') in ('yes', '1', '-1', 'true'): flags |= 128
    return kind, flags, max(3, min(round(width*10), 1500))


def structure(t):
    use = t.get('building')
    kind = 16
    if use in ('commercial', 'retail', 'office', 'hotel', 'supermarket') or 'shop' in t: kind = 17
    elif use in ('apartments', 'dormitory'): kind = 18
    elif use in ('industrial', 'warehouse', 'factory', 'hangar', 'barn', 'farm_auxiliary'): kind = 19
    elif use in ('public', 'hospital', 'school', 'university', 'church', 'civic', 'kindergarten'): kind = 20
    height = number(t.get('height'))
    levels = number(t.get('building:levels'))
    mode = 1 if height else 2 if levels else 0
    if not height:
        height = levels * 3.1 if levels else [6.2, 12.4, 31, 7.8, 10.5][kind-16]
        if not levels and use in ('greenhouse', 'roof', 'shed', 'garage', 'garages', 'hut', 'carport'):
            height = 3.1
    return kind, mode, max(1, min(round(height * 10), 6500))


def source_items(path, stats):
    # AreaManager also joins split outer ways and courtyard holes in multipolygons.
    src = (osm.FileProcessor(str(path)).with_locations('sparse_mem_array')
           .with_areas(osm.filter.KeyFilter('building'))
           .with_filter(osm.filter.EntityFilter(osm.osm.WAY | osm.osm.AREA))
           .with_filter(osm.filter.KeyFilter('highway', 'building')))
    fac = osm.geom.WKBFactory()
    for item in src:
        tags = item.tags
        if item.is_way():
            k = tags.get('highway')
            if not k: continue
            stats['highway_ways'] += 1
            if k.removesuffix('_link') not in ROAD or tags.get('area') == 'yes':
                stats['excluded_highways'][k] += 1
                continue
            try:
                pts = list(struct.iter_unpack('<dd', bytes.fromhex(fac.create_linestring(item))[9:]))
            except (RuntimeError, osm.InvalidLocationError):
                stats['invalid_roads'] += 1
                continue
            yield item.id, street(tags), [pts]
        elif tags.get('building') and tags['building'] not in REMOVED:
            ref = item.orig_id() * (1 if item.from_way() else -1)
            props = structure(tags)
            for outer in item.outer_rings():
                loops = [outer, *item.inner_rings(outer)]
                yield ref, props, [[(n.lon, n.lat) for n in loop][:-1] for loop in loops]


def pack(path, out):
    t0 = time.monotonic()
    data = defaultdict(bytearray)
    counts = Counter()
    counts['excluded_highways'] = Counter()
    extra = defaultdict(set)
    buildings, roads = set(), set()
    def emit(ref, attrs, points, details=0, tail=b''):
        kind, flags, size = attrs
        xs, ys = zip(*points)
        a,b,u,v = min(xs),min(ys),max(xs),max(ys)
        x,y = (a+u)//(2*CELL), (b+v)//(2*CELL)
        orig_x,orig_y = x*CELL,y*CELL
        key = y*4096+x
        if max(u-orig_x,v-orig_y,orig_x-a,orig_y-b)>32767 or len(points)>65535:
            raise ValueError(('oversize',ref,a,b,u,v))
        if a<orig_x-900 or b<orig_y-900 or u>orig_x+CELL+900 or v>orig_y+CELL+900:
            for i in range(a//CELL, u//CELL+1):
                for j in range(b//CELL, v//CELL+1):
                    if j*4096+i != key:extra[j*4096+i].add(key)
        dst = data[key]
        dst.extend(HEADER.pack(kind, flags, size, len(points), details, ref))
        dst.extend(struct.pack(f'<{len(points)*2}h', *(c for e,n in points for c in (e-orig_x,n-orig_y))))
        dst.extend(tail)

    def road(ref, props, points):
        # Split long links without losing original bends or changing the line's dash phase.
        a,b=points[0]
        line=[(a,b)]
        dist=phase=0.
        for u,v in points[1:]:
            if (a,b)==(u,v): continue
            span=max(abs(u-a),abs(v-b))
            steps=1+span//1600
            for k in range(1,steps+1):
                p=(u,v) if k==steps else (round(a+(u-a)*k/steps),round(b+(v-b)*k/steps))
                if max(abs(p[0]-line[0][0]),abs(p[1]-line[0][1]))>1650:
                    emit(ref,props,line,round(phase)%600)
                    line=[line[-1]]
                    phase=dist
                dist+=math.dist(line[-1],p)
                line.append(p)
            a,b=u,v
        if len(line)>1:
            emit(ref,props,line,round(phase)%600)
            counts['road_dm'] += round(dist)
            roads.add(ref)
            counts['width_tag' if props[1]&64 else 'width_estimate']+=1

    def house(ref, props, rings):
        loops=[]
        for ring in rings:
            unique=[]
            for p in ring:
                if not unique or p!=unique[-1]: unique.append(p)
            if len(unique)>1 and unique[0]==unique[-1]:unique.pop()
            if len(unique)<3:
                if not loops:counts['degenerate_buildings']+=1;return
                continue
            loops.append(unique)
        pts=[p for loop in loops for p in loop]
        ends=np.cumsum([len(i) for i in loops],dtype=np.uint32)
        # Precompute roof topology, including holes, once for all clients.
        tris=mapbox_earcut.triangulate_int32(np.asarray(pts,dtype=np.int32),ends)
        if not len(tris):counts['degenerate_buildings']+=1;return
        tail=ends.astype('<u2').tobytes()+struct.pack('<I',len(tris))+tris.astype('<u2').tobytes()
        emit(ref,props,pts,len(ends),tail)
        counts['footprints']+=1
        counts['holes']+=len(ends)-1
        counts[['height_estimate','height_tag','levels_tag'][props[1]]]+=1
        buildings.add(ref)
    def batch(items, coords):
        xx,yy=PROJECT.transform(*zip(*coords))
        pts=list(zip(np.rint((np.array(xx)-700000)*10).astype('i').tolist(),
                     np.rint((2100000-np.array(yy))*10).astype('i').tolist()))
        i=0
        for ref,props,sizes in items:
            rings=[]
            for n in sizes:
                rings.append(pts[i:i+n]);i+=n
            if props[0]<16: road(ref,props,rings[0])
            else: house(ref,props,rings)
    items,coords=[],[]
    for ref,props,rings in source_items(path,counts):
        items.append((ref,props,[len(r) for r in rings]))
        for r in rings: coords.extend(r)
        if len(coords)>100000:
            batch(items,coords)
            items,coords=[],[]
            if (len(roads)+len(buildings))%100000<17000:
                print(round(time.monotonic()-t0),'s',len(roads),'roads',len(buildings),'buildings',len(data),'cells',flush=True)
    if items:batch(items,coords)
    counts.update({'roads':len(roads),'buildings':len(buildings),'cells':len(data)})
    counts['multiref_cells']=len(extra)
    out.mkdir(exist_ok=True,parents=True)
    shards=defaultdict(list)
    for k in sorted(data):
        shards[k//(128*4096)].append(k)
    hashes={}
    for group, entries in shards.items():
        name=f'kr{group:02}.krmap'
        with (out/name).open('wb') as f:
            f.write(struct.pack('<4sI',b'KR01',len(entries)))
            f.seek(16*len(entries),1)
            index=bytearray()
            for key in entries:
                buf=data[key]
                compressed=zlib.compress(buf,4)
                index.extend(struct.pack('<4I',key,f.tell(),len(compressed),len(buf)))
                f.write(compressed)
            f.seek(8)
            f.write(index)
        hashes[name]=hashlib.sha256((out/name).read_bytes()).hexdigest()
        print(name,(out/name).stat().st_size,flush=True)
    (out/'links.json').write_text(json.dumps({str(k):sorted(v) for k,v in sorted(extra.items())}))
    meta={'source':'Geofabrik South Korea','timestamp':osm.FileProcessor(str(path)).header.get('osmosis_replication_timestamp'),
          'license':'© OpenStreetMap contributors, ODbL 1.0','stats':counts,'sha256':hashes}
    (out/'dataset.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print(counts,time.monotonic()-t0)

if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('pbf',type=Path)
    cli.add_argument('output',type=Path)
    args=cli.parse_args()
    pack(args.pbf,args.output)
