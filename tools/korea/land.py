"""Build 2 m land class indices for the walking surface. Same projection and index as import_osm."""
from collections import defaultdict, Counter
import argparse, json, struct, zlib, hashlib, time
from pathlib import Path

import numpy as np
import osmium as osm
import shapely as sh
from PIL import Image, ImageDraw
from import_osm import PROJECT

TILE = 2048
RES = 2
DIM = TILE // RES
NAMES = ['sea','land','forest','farmland','built','parking','park','sand','water']


def category(tags):
    use, nat = tags.get('landuse'),tags.get('natural')
    if nat == 'water' or use in ('reservoir','basin') or tags.get('waterway')=='riverbank':return 8
    if nat in ('beach','sand','shoal'):return 7
    if tags.get('leisure') in ('park','garden','pitch','golf_course') or use in ('grass','village_green','meadow'):return 6
    if tags.get('amenity')=='parking' and tags.get('parking') not in ('multi-storey','underground'):return 5
    if use in ('industrial','commercial','retail','residential','construction','railway'):return 4
    if use in ('orchard','farmland','vineyard','farmyard'):return 3
    if nat in ('wood','scrub','grassland') or use=='forest':return 2
    return None


def project(points):
    xx,yy=PROJECT.transform(*zip(*points))
    return np.column_stack((np.asarray(xx)-700000,2100000-np.asarray(yy)))


def index(path):
    data=defaultdict(list)
    def add(k,loops):
        if len(loops[0])<3:return
        x,y=np.floor(loops[0].min(axis=0)/TILE).astype(int)
        u,v=np.floor(loops[0].max(axis=0)/TILE).astype(int)
        if (u-x+1)*(v-y+1)>16:
            geom=sh.Polygon(loops[0],loops[1:])
            def cut(geo,a,b,c,d):
                if geo.is_empty:return
                if (c-a+1)*(d-b+1)<=16:
                    for g in sh.get_parts(geo):
                        if g.geom_type=='Polygon':add(k,[np.array(r.coords) for r in sh.get_rings(g)])
                    return
                if c-a>d-b:
                    m=(a+c)//2
                    boxes=[(a,b,m,d),(m+1,b,c,d)]
                else:
                    m=(b+d)//2
                    boxes=[(a,b,c,m),(a,m+1,c,d)]
                for i,j,r,t in boxes:
                    cut(sh.clip_by_rect(geo,i*TILE,j*TILE,(r+1)*TILE-.001,(t+1)*TILE-.001),i,j,r,t)
            cut(geom,x,y,u,v)
            return
        for i in range(x,u+1):
            for j in range(y,v+1):
                data[j*4096+i].append((k,loops))
    src=(osm.FileProcessor(str(path)).with_locations('sparse_mem_array')
         .with_areas(osm.filter.KeyFilter('natural','landuse','leisure','waterway','amenity'))
         .with_filter(osm.filter.EntityFilter(osm.osm.AREA|osm.osm.WAY))
         .with_filter(osm.filter.KeyFilter('natural','landuse','leisure','waterway','amenity')))
    fac=osm.geom.WKBFactory()
    coast=[]
    counts=Counter()
    for item in src:
        if item.is_way():
            if item.tags.get('natural')=='coastline':
                coast.append(sh.from_wkb(fac.create_linestring(item)))
            continue
        k=category(item.tags)
        if k is None:continue
        for outer in item.outer_rings():
            add(k,[project([(n.lon,n.lat) for n in loop]) for loop in [outer,*item.inner_rings(outer)]])
            counts[NAMES[k]]+=1
    # The mainland coastline ends at the northern edge of the extract. Close it
    # well north of the coverage area. Short open fragments across the border are excluded.
    for line in sh.line_merge(sh.MultiLineString(coast),directed=True).geoms:
        xy=list(line.coords)
        if not line.is_closed:
            if line.length<10:continue
            xy.extend([(xy[-1][0],39.1),(xy[0][0],39.1),xy[0]])
        add(1,[project(xy)])
        counts['land']+=1
    print(counts,len(data),'tiles',flush=True)
    return data, counts


def emit(entries, origin):
    buf=Image.new('L',(DIM,DIM))
    draw=ImageDraw.Draw(buf)
    for k,rings in sorted(entries,key=lambda x:x[0]):
        points=[np.rint((ring-origin)/RES).astype('i').ravel().tolist() for ring in rings]
        if len(rings)==1:
            draw.polygon(points[0],fill=k)
        else:
            mask=Image.new('1',(DIM,DIM))
            pen=ImageDraw.Draw(mask)
            pen.polygon(points[0],fill=1)
            for hole in points[1:]:pen.polygon(hole,fill=0)
            buf.paste(k,(0,0,DIM,DIM),mask)
    return zlib.compress(buf.tobytes(),6)


if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('pbf',type=Path)
    cli.add_argument('output',type=Path)
    args=cli.parse_args()
    data,counts=index(args.pbf)
    shards=defaultdict(list)
    for key in sorted(k for k in data if k >= 0):shards[key//(32*4096)].append(key)
    hashes={}
    for band,keys in shards.items():
        file=args.output/f'land{band:02}.krmap'
        with file.open('wb') as f:
            f.write(struct.pack('<4sI',b'KR01',len(keys)))
            f.seek(16*len(keys),1)
            headers=bytearray()
            for key in keys:
                origin=np.array([key%4096,key//4096])*TILE
                payload=emit(data[key], origin)
                headers.extend(struct.pack('<4I',key,f.tell(),len(payload),DIM*DIM))
                f.write(payload)
            f.seek(8)
            f.write(headers)
        hashes[file.name]=hashlib.sha256(file.read_bytes()).hexdigest()
        print(file,file.stat().st_size,flush=True)
    (args.output/'land.json').write_text(json.dumps(dict(classes=NAMES,counts=counts,sha256=hashes),indent=2)+'\n')
