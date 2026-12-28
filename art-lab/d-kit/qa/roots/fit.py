"""Numerical mirror of the D field.gd root fit and both trunk vertex shaders."""
from functools import lru_cache
import math
import numpy as np
from root_shapes import model

SCALES = np.array([1.,.90,.80,.70,.60,.50,.40,.30,.20,.10,.05,0.])

def smooth(a,b,x):
    t = np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)

@lru_cache(None)
def root_mesh(name,form,lod):
    obj,ends = model(name,form,lod)
    points = obj.wood.vertices if name=='zelkova' else obj.wood.pos
    v = np.asarray(points,dtype=np.float32).astype(float)
    ring = (7,4)[lod] # six or three sides plus the duplicate seam
    roots = np.zeros(len(v),bool)
    tips = roots.copy()
    for a,b in obj.root_ranges:
        roots[a:b] = True
        tips[b-ring:b] = True
    y = v[:,1]
    green = np.floor(np.clip(v[:,9],0,1)*255+.5)/255.
    mask = (y<.43)&(green<(.86 if name=="zelkova" else .78))
    assert not (mask&~roots).any() and not (tips&~mask).any()
    assert np.max(y[tips])<-.19
    assert len(ends)*ring==tips.sum()
    weight = (1.-smooth(.15,.43,y))*mask
    lower = (1.-smooth(-.19,.175,y))*mask
    return v[roots,:3],tips[roots],weight[roots],lower[roots]

def place(row,base_y,segments,height):
    _, x,z,size,yaw,form = row
    ax,ay,az = segments[:,1].T
    # terrain.bin does not sample the off-map analytical continuation.
    gaps = ay[None,:]-height(x+(ax-x)*SCALES[:,None],z+(az-z)*SCALES[:,None])
    worst = np.nanmax(gaps,axis=1)
    eligible = np.flatnonzero(worst<=.38)
    chosen = eligible[0] if len(eligible) else len(SCALES)-1
    s = SCALES[chosen]
    drop = max(0.,worst[chosen]+.04)
    return s,drop,gaps[chosen]-drop,int(not len(eligible)),int(np.isnan(gaps[chosen]).sum())

def vertices(row,name,b,height,s,drop):
    _,x,z,size,yaw,form = row
    cs = math.cos(yaw)*size
    sn = math.sin(yaw)*size
    for lod in (0,1):
        p,tips,weight,lower = root_mesh(name,form,lod)
        stretch = 1.+(s-1.)*weight
        ax = x+(p[:,0]*cs+p[:,2]*sn)*stretch
        az = z+(-p[:,0]*sn+p[:,2]*cs)*stretch
        ay = b+p[:,1]*size-lower*drop
        h = ay-height(ax,az)
        yield round(np.nanmax(h[tips]),5),int(np.isnan(h[tips]).sum()),int(np.sum(h[tips]>0))
