from common import *
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
import pickle
from collections import Counter

def write_graph(name, tree, points, links, clearance):
    import shapely as sh
    a,b=np.asarray(sorted(links)).T
    coords=np.asarray(list(points))*.1
    segments=sh.linestrings(np.stack([coords[a],coords[b]],axis=1))
    safe=np.ones(len(a),bool)
    safe[tree.query(segments,predicate='dwithin',distance=clearance)[0]]=False
    a,b=a[safe],b[safe]
    n,labs=connected_components(coo_matrix((np.ones(len(a)),(a,b)),shape=(len(points),)*2),directed=False)
    keep=labs==np.bincount(labs).argmax()
    verts=(np.array(list(points))[keep]*.1).astype('<f4')
    idx=np.cumsum(keep)-1
    edges=idx[np.array([a[keep[a]],b[keep[a]]]).T].astype('<u4')
    with (OUT/(name+'.bwg')).open('wb') as f:
        f.write(struct.pack('<4sII',b'BW01',len(verts),len(edges)))
        f.write(verts.tobytes())
        f.write(edges.tobytes())
    print(name,len(verts),len(edges),flush=True)
    return verts,edges

def prepare():
    OUT.mkdir(exist_ok=True,parents=True)
    CACHE.mkdir(exist_ok=True,parents=True)
    streets=[]
    buildings=[]
    building_ids=[]
    points={}
    links=set()
    car_points={}
    car_links=set()
    ids=set()
    b_ids=set()
    tags=Counter()
    met=0
    with (CACHE/'gazetteer').open('w') as listing:
        for k,f,w,ref,p,ends,label in shapes():
            if k>=16:
                buildings.append((k,p*.1,ends))
                building_ids.append(str(ref))
                b_ids.add(ref)
                if label:print(label,*(p.mean(axis=0)*.1).round().astype(int),round(w),k,file=listing)
                continue
            ids.add(ref)
            tags[k]+=1
            streets.append((k,f,w,p*.1))
            # Only genuine shared OSM vertices are joins. Do not join flyovers at crossings.
            for a,b in zip(p,p[1:]):
                if min(*a,*b)<0 or max(*a,*b)>200000:continue
                met+=float(np.hypot(*(a-b)))*.1
                if k<=7 and w>=2.1 and not f&32:
                    u=car_points.setdefault(tuple(a),len(car_points))
                    v=car_points.setdefault(tuple(b),len(car_points))
                    if u!=v:car_links.add((min(u,v),max(u,v)))
                if k<3 or f&32 or (k<=3 and f&16 and f&128):continue
                u=points.setdefault(tuple(a),len(points))
                v=points.setdefault(tuple(b),len(points))
                if u!=v:links.add((min(u,v),max(u,v)))
    # Remove street segments crossing solid walls, including covered passages.
    import shapely as sh
    polys=[]
    for _,p,ends in buildings:
        rings=np.split(p,ends[:-1])
        polys.append(sh.Polygon(rings[0],rings[1:]))
    tree=sh.STRtree(polys)
    verts,edges=write_graph('walk',tree,points,links,.45)
    cars,car_edges=write_graph('drive',tree,car_points,car_links,1.25)
    sites=json.loads((Path(__file__).parent/'sites.json').read_text())
    coords=np.array([[i[1],i[2]] for i in sites])
    signs={building_ids[tree.nearest(sh.Point(p))]:i for i,p in enumerate(coords)}
    assert len(signs)==len(sites)
    dist,access=cKDTree(verts).query(coords)
    print('parking',cKDTree(cars).query(coords)[0].round(),flush=True)
    print('approach',dist.round(),flush=True)
    print(len(points),len(verts),len(edges),len(ids),len(streets),round(met),len(b_ids),len(buildings),tags,flush=True)
    (CACHE/'summary.json').write_text(json.dumps(dict(signs=signs,access=verts[access].astype(float).round(1).tolist(),nodes=len(verts),edges=len(edges),roads=len(ids),segments=len(streets),length_m=round(met),buildings=len(b_ids),footprints=len(buildings))))
    with (CACHE/'base.bin').open('wb') as f:pickle.dump((streets,buildings),f,protocol=5)
if __name__=='__main__':prepare()
