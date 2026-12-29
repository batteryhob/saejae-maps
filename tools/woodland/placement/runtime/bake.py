"""D's canopy & root channels follow d_update.masks. Preserve water vectors exactly."""
import sys,json
import math
from pathlib import Path
import numpy as np
from wash import raster
def valley(folder):
    w,h,x0,z0=json.loads((folder/'contact.res.bounds').read_text())
    rgba=np.fromfile(folder/'contact.res.flow',np.uint8).reshape(h,w,4)
    rows=np.fromfile(folder/'contact.res.stamps','<f4').reshape(-1,4)
    if not np.isfinite(rows).all() or len(rows)<100:
        raise ValueError('bad D stamps')
    shape=rgba.shape[:2]
    z,x=np.indices(shape,dtype='f')*.5+.25
    x+=x0
    z+=z0
    canopy=np.zeros(shape,'f')
    roots=np.zeros(shape,'f')
    def shade(a,b,r,value,target,stretch=1.):
        i,j=int((b-z0)*2),int((a-x0)*2)
        h=math.ceil(r*3.6)
        area=np.s_[max(0,i-h):max(0,i+h+1),max(0,j-h):max(0,j+h+1)]
        u,v=x[area]-a,z[area]-b
        rr=((.82*u+.57*v)**2+(.57*u-.82*v)**2*stretch)/(r*r)
        np.maximum(target[area],value*np.clip(1.-rr*.58,0.,1.)**1.5,out=target[area])
    for a,b,s,k in rows:
        if k==0:
            shade(a,b,s*.55+.20,min(.94,s*.88),roots)
        else:
            shade(a,b,s*.94,.8,roots)
            shade(a+.98*s,b-1.42*s,(1.65 if k==1 else 2.25)*s,.82,canopy,.63)
            shade(a,b,2.8*s,.29,canopy)
    if not canopy.any() or not roots.any():raise ValueError("empty D wash")
    rgba[...,2:]=(np.clip(np.dstack((canopy,roots)),0,1)*255+.5).astype('u1')
    return rgba
m=sys.argv[1]
folder=Path(sys.argv[2])
img=valley(folder) if m=='d' else raster(m,folder/'contact.res.samples')
h,w,_=img.shape
img.tofile(folder/'pixels.rgba')
print(w,h)
