"""Project Mapzen Terrarium elevation samples onto the Korean metric game grid."""
import math, time, sys
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import numpy as np
import requests
from pyproj import Transformer
from scipy.ndimage import gaussian_filter, map_coordinates
from osgeo import gdal
from common import X, Y, OUT, CACHE

gdal.UseExceptions()
OUT.mkdir(exist_ok=True,parents=True)
CACHE.mkdir(exist_ok=True,parents=True)
crs=Transformer.from_crs(5179,3857,always_xy=True)
def wm(x,y,z):
    x,y=crs.transform(x+X+700000,2100000-y-Y)
    return (x/40075016.68557849+.5)*2**z,(.5-y/40075016.68557849)*2**z

def fetch(xyz):
    x,y,z=xyz
    path=CACHE/f'{z}-{x}-{y}.png'
    if path.is_file():return
    url=f'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'
    for attempt in range(3):
        try:
            r=requests.get(url,timeout=20)
            if r.ok and r.content.startswith(b'\x89PNG'):
                path.write_bytes(r.content)
                return
        except requests.RequestException as e:print(str(e)[:180])
        time.sleep(1+attempt)
    raise RuntimeError(url)

def heights(z):
    a,b=wm(-800,-800,z)
    c,d=wm(20800,20800,z)
    i,j=int(a),int(b)
    jobs=[(x,y,z) for x in range(i,int(c)+1) for y in range(j,int(d)+1)]
    print('zoom',z,len(jobs),flush=True)
    with ThreadPoolExecutor(6) as pool:list(pool.map(fetch,jobs))
    src=np.zeros(((int(d)+1-j)*256,(int(c)+1-i)*256),dtype=np.float32)
    for x,y,z in jobs:
        ds=gdal.Open(str(CACHE/f'{z}-{x}-{y}.png'))
        r,g,b=ds.ReadAsArray()[:3].astype('f')
        src[(y-j)*256:(y-j+1)*256,(x-i)*256:(x-i+1)*256]=r*256+g+b/256-32768
    zz,xx=np.mgrid[-512:20513:16,-512:20513:16]
    u,v=wm(xx,zz,z)
    dem=map_coordinates(src,[(v-j)*256-.5,(u-i)*256-.5],order=1)
    print('bounds',dem.min(),dem.max(),dem.shape)
    np.save(CACHE/'dem.npy',dem)
    # Smooth out isolated canopy and rooftop returns in the walking surface.
    surface=gaussian_filter(dem,1.8)
    np.rint(surface*10).astype('<i2').tofile(OUT/'terrain.bwh')

if __name__=='__main__':heights(int(sys.argv[1]) if len(sys.argv)>1 else 13)
