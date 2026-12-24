"""Bake flat shaded geometry in metres. +Y is up, the front of a shop is +Z."""
from array import array
from collections import defaultdict
from contextlib import contextmanager
from functools import lru_cache
from math import sin, cos, pi, radians, sqrt, tau
from random import Random

rng = Random(103)
surfaces = defaultdict(lambda: [array('f'), array('f'), array('f'), array('f')])
labels, obstacles = [], []
origin, cs, sn, angle, group = (0,0,0), 1, 0, 0, 'Ground'
UP = (0,1,0)
FRONT = (0,0,1)
STEEL, NIGHT, LIGHT, GOLD = '899799', '26343b', 'ede6cf', 'f4b647'


def add(a,b):
    return (a[0]+b[0], a[1]+b[1], a[2]+b[2])


def sub(a,b):
    return (a[0]-b[0], a[1]-b[1], a[2]-b[2])


def mul(a,w):
    return (a[0]*w, a[1]*w, a[2]*w)


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def unit(v):
    return mul(v, 1/max(1e-10, sqrt(sum(x*x for x in v))))


def turn(p):
    x,y,z=p
    return (cs*x+sn*z,y,cs*z-sn*x)


def pos(p):
    return add(origin,turn(p))


@contextmanager
def local(x=0, y=0, z=0, yaw=0, name=None):
    global origin, cs, sn, angle, group
    old = origin, cs, sn, angle, group
    origin = pos((x,y,z))
    angle += yaw
    cs, sn = cos(radians(angle)), sin(radians(angle))
    group = name or group
    try:
        yield
    finally:
        origin, cs, sn, angle, group = old


@lru_cache(None)
def rgb(c):
    return tuple(v/255 for v in bytes.fromhex(c))


def tint(c,w):
    return tuple(min(1,x*w) for x in (rgb(c) if isinstance(c,str) else c))


def face(points, color, out, mat='stone', uv=None, alpha=None):
    v,n,c,u=surfaces[group,mat]
    color=rgb(color) if isinstance(color,str) else color
    norm=unit(cross(sub(points[1],points[0]),sub(points[2],points[0])))
    flip=sum(a*b for a,b in zip(norm,out))<0
    norm=turn(mul(norm,-1 if flip else 1))
    pp=[pos(p) for p in points]
    for i in range(1,len(points)-1):
        for k in ((0,i,i+1) if flip else (0,i+1,i)):
            v.extend(pp[k])
            n.extend(norm)
            c.extend((*color,1 if alpha is None else alpha[k]))
            u.extend(uv[k] if uv else (0,0))


def box(x,y,z,w,h,d,c,mat='stone',bottom=False):
    a,b=x-w/2,x+w/2
    l,t=y-h/2,y+h/2
    f,r=z-d/2,z+d/2
    face([(a,t,f),(b,t,f),(b,t,r),(a,t,r)],c,UP,mat)
    if bottom:
        face([(a,l,f),(b,l,f),(b,l,r),(a,l,r)],c,(0,-1,0),mat)
    for k,s in [(a,-1),(b,1)]:
        face([(k,l,f),(k,t,f),(k,t,r),(k,l,r)],c,(s,0,0),mat)
    for k,s in [(f,-1),(r,1)]:
        face([(a,l,k),(a,t,k),(b,t,k),(b,l,k)],c,(0,0,s),mat)


def strip(x,z,w,d,c,y=.006,mat='paint'):
    a,b=x-w/2,x+w/2
    f,r=z-d/2,z+d/2
    face([(a,y,f),(b,y,f),(b,y,r),(a,y,r)],c,UP,mat)


def tube(p,q,r,c,sides=8,tip=None,mat='stone'):
    axis=unit(sub(q,p))
    a=unit(cross(axis,UP if abs(axis[1])<.96 else FRONT))
    b=cross(axis,a)
    ring=[add(mul(a,cos(i*tau/sides)),mul(b,sin(i*tau/sides))) for i in range(sides)]
    lower=[add(p,mul(d,r)) for d in ring]
    upper=[add(q,mul(d,r if tip is None else tip)) for d in ring]
    for i in range(sides):
        face([lower[i-1],lower[i],upper[i],upper[i-1]],c,ring[i],mat)
    face(upper,c,axis,mat)
    face(lower,c,mul(axis,-1),mat)


def hit(key,kind,x,z,w,d,h,y=0):
    obstacles.append(dict(id=key,kind=kind,position=pos((x,y+h*.5,z)),size=[w,h,d],yaw=angle))


def text_at(words,x,y,z,size,c=LIGHT,yaw=0,floor=False):
    labels.append(dict(text=words,position=pos((x,y,z)),color=c,size=size,yaw=angle+yaw,floor=floor))


def shadow(x,z,w,d,strength=.6,y=.013):
    # soft contact under the chassis, planters and street furniture
    rim=[(x+w*.5*cos(i*tau/16),y,z+d*.5*sin(i*tau/16)) for i in range(16)]
    for i in range(16):
        face([(x,y,z),rim[i-1],rim[i]],'0f1924',UP,'shade',alpha=[strength,0,0])


def block_ring(width,depth,h,cut):
    a,b=width/2,depth/2
    return [(-a+cut,h,-b),(a-cut,h,-b),(a,h,-b+cut),(a,h,b-cut),
            (a-cut,h,b),(-a+cut,h,b),(-a,h,b-cut),(-a,h,-b+cut)]


def shell(rows,c,mat='metal'):
    # rows of chamfered cross sections from ground to roof
    for (low,_),(high,paint) in zip(rows,rows[1:]):
        for i in range(len(low)):
            face([low[i-1],low[i],high[i],high[i-1]],paint or c,
                 (low[i-1][0]+low[i][0],0,low[i-1][2]+low[i][2]),mat)
    face(rows[-1][0],c,UP,mat)
