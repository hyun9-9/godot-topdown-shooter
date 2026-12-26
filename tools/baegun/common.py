import os
from pathlib import Path
X,Y=258560,137216
SIZE=20000
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'game/data/baegun'
SRC=ROOT/'game/data/korea'
CACHE=Path(os.environ.get('B',Path.home()/'.cache'/'baegun'))

import struct, json, zlib
import numpy as np

def cells(layer="kr"):
    span=2048 if layer=="land" else 256
    for file in sorted(SRC.glob(layer+"??.krmap")):
        n=int(file.stem[-2:])
        h=span*(32 if layer=="land" else 128)
        if Y-2048 >= (n+1)*h or Y+SIZE+2048 < n*h:continue
        data=file.read_bytes()
        for key,off,length,raw in struct.iter_unpack('<4I',data[8:8+16*struct.unpack_from('<I',data,4)[0]]):
            x,y=key%4096*span-X,key//4096*span-Y
            if x>SIZE+1024 or y>SIZE+1024 or x < -span-1024 or y < -span-1024:continue
            yield key,x,y,zlib.decompress(data[off:off+length])

def land():
    layer=np.zeros((10000,10000),np.uint8)
    for key,x,y,data in cells('land'):
        x//=2
        y//=2
        a,b=max(x,0),max(y,0)
        u,v=min(x+1024,10000),min(y+1024,10000)
        if u<=a or v<=b:continue
        layer[b:v,a:u]=np.frombuffer(data,'u1').reshape(1024,1024)[b-y:v-y,a-x:u-x]
    return layer

def shapes():
    names={k:json.loads(raw) for k,x,y,raw in cells("names")}
    for key,x,y,data in cells():
        i=0
        while i<len(data):
            k,f,w,n,aux,ref=struct.unpack_from('<BBHHHq',data,i)
            i+=16
            p=np.frombuffer(data,'<i2',2*n,i).astype('i').reshape(n,2)
            p[:,0]+=x*10
            p[:,1]+=y*10
            i+=4*n
            ends=[]
            if k>=16:
                ends=struct.unpack_from(f'<{aux}H',data,i)
                i+=aux*2
                i+=4+2*struct.unpack_from('<I',data,i)[0]
            if np.any(p.min(axis=0)>200000) or np.any(p.max(axis=0)<0):continue
            yield k,f,w*.1,ref,p,ends,names.get(key,{}).get(str(ref),'')
