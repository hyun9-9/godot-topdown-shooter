"""Find walkable ground floor thresholds on the source rings, including across cell boundaries."""
import json
import struct
import numpy as np
import shapely as sh
from scipy.spatial import cKDTree
from common import OUT, SIZE, shapes


def bake():
    plan = json.loads((OUT/'city.json').read_text())
    raw = (OUT/'walk.bwg').read_bytes()
    roads = cKDTree(np.frombuffer(raw,'<f4',struct.unpack_from('<I',raw,4)[0]*2,12).reshape(-1,2))
    records, buildings, segments = [], [], []
    for kind, flags, h, osm, p, ends, label in shapes():
        if kind<16:
            continue
        rings = np.split(p*.1,ends[:-1])
        poly = sh.Polygon(rings[0],rings[1:])
        if poly.is_empty or not sh.is_valid(poly) or poly.area < .2:
            continue
        sign = plan['signs'].get(str(osm),-1)
        points = rings[0]
        a = np.roll(points,1,axis=0)
        length = np.linalg.norm(points-a,axis=1)
        ids = np.where(length>=1.23)[0]
        if not ids.size:
            ids = np.array([length.argmax()])
        # Keep the longer sides, including several samples along long apartment walls.
        if len(ids)>30:
            ids = ids[np.argsort(-length[ids])[:30]]
        n = len(records)
        step = (points[ids]-a[ids])/length[ids,None]
        out = np.stack([step[:,1],-step[:,0]],axis=1)
        if not poly.exterior.is_ccw:
            out *= -1
        aim = np.array(plan['access'][sign]) if sign>=0 else points.mean(axis=0)
        t = (step*(aim-a[ids])).sum(axis=1)
        margin = np.minimum(length[ids]*.5,3.05 if sign>=0 else 1.25)
        t = np.clip(t,margin,length[ids]-margin)/length[ids]
        for test in [t, np.full(len(ids),.5),np.full(len(ids),.18),np.full(len(ids),.82)]:
            selected = np.where((np.minimum(test,1-test)*length[ids]>.73) &
                                ((length[ids]>7) | (test==.5)))[0] if test is not t else np.arange(len(ids))
            if not len(selected): continue
            seg = np.column_stack([np.full(len(selected),n),ids[selected],test[selected],
                 a[ids[selected]]+(points[ids[selected]]-a[ids[selected]])*test[selected,None],
                 out[selected],length[ids[selected]]])
            segments.append(seg)
        buildings.append(poly)
        records.append((osm,*p[0],*p[1],sign))
    print('rings',len(records),flush=True)
    all_segments = np.concatenate(segments)
    del segments
    tree = sh.STRtree(buildings)
    buildings = np.array(buildings)
    sign = np.array([r[-1] for r in records])
    doors = {}
    for offset in range(0,len(all_segments),60000):
        s = all_segments[offset:offset+60000]
        owners = s[:,0].astype(int)
        xy,norm = s[:,3:5],s[:,5:7]
        outside,inside = xy+norm*1.65,xy-norm*1.7
        mask = (np.minimum(outside,inside).min(axis=1)>.35)&(np.maximum(outside,inside).max(axis=1)<SIZE-.35)
        mask &= (s[:,7]>=1.23)
        mask &= sh.contains_xy(buildings[owners],inside[:,0],inside[:,1])
        mask &= sh.contains_xy(buildings[owners],*(xy-norm*.52).T)
        # Other buildings and concave returns must leave enough clearance for a capsule.
        q = sh.linestrings(np.stack([xy+norm*.42,outside],axis=1))
        mask[tree.query(q,predicate='dwithin',distance=.37)[0]] = False
        q = sh.linestrings(np.stack([xy-norm*.42,inside],axis=1))
        i,j = tree.query(q,predicate='dwithin',distance=.37)
        mask[i[j!=owners[i]]] = False
        for dx in [-.47,.47]:
            sample = xy-norm*.75+np.stack([-norm[:,1],norm[:,0]],axis=1)*dx
            mask &= sh.contains_xy(buildings[owners],*sample.T)
        dist,near = roads.query(outside)
        road = roads.data[near].copy()
        special = sign[owners]>=0
        road[special] = np.asarray(plan['access'])[sign[owners[special]]]
        gap = np.linalg.norm(road-xy,axis=1)
        cost = gap+np.maximum(0.,-((road-xy)*norm).sum(axis=1))*.9-np.minimum(6.2,s[:,7])*.27
        cost += np.where(sh.contains_xy(buildings[owners],*(xy-norm*3.4).T),0,5)
        cost += np.where(s[:,7]*np.minimum(s[:,2],1-s[:,2])<1,3,0)
        for index in np.where(mask)[0]:
            n = owners[index]
            if n not in doors or cost[index]<doors[n][0]:
                doors[n]=(cost[index],s[index])
    print('entries',len(doors),'unique',len({records[i][0] for i in doors}),flush=True)
    assert len({records[i][:-1] for i in doors})==len(doors)
    with open(OUT/'entries.bwi','wb') as stream:
        stream.write(struct.pack('<4sI',b'BWE2',len(doors)))
        for i in sorted(doors,key=lambda i:records[i][0]):
            osm,x,y,u,v,home = records[i]
            row=doors[i][1]
            stream.write(struct.pack('<qiiiiIf',osm,x,y,u,v,int(row[1]),row[2]))
            if home>=0:print(home,osm,row[3:7].round(2))
    assert {records[i][-1] for i in doors}==set(range(-1,16))


if __name__=='__main__':
    bake()
