"""Generate interleaved full-scale geometry, metres / Y up. Run from any path."""
import struct, math, sys
from pathlib import Path
from functools import lru_cache
import numpy as np
import pine,deciduous,meadow,understory
out = Path(__file__).resolve().parents[1]/'mesh'
def unit(v):
    return v/max(1e-8,np.linalg.norm(v))
@lru_cache(None)
def rgb(code):
    return tuple(int(code[i:i+2],16)/255 for i in [1,3,5])
def shade(col,i):
    return rgb(col if isinstance(col,str) else col[i])
Y=np.array([0.,1.,0.]);Z=np.array([0.,0.,1.]);X=np.array([1.,0.,0.])
class Batch:
    def __init__(self):
        self.v=[];self.t=[]
    def point(self,p,n,uv,c):
        self.v.append((*p,*n,*uv,*c))
    def quad(self,i,j,k,l):
        self.t.extend((i,j,k,i,k,l))
class Mesh:
    def __init__(self,lod):
        self.b={};self.lod=lod
    def get(self,name):
        if name not in self.b:self.b[name]=Batch()
        return self.b[name]
    def tube(self,points,radii,color,sides=7):
        p=np.array(points);length=0.;vec=None
        # Sample broad limbs on an interpolating Hermite curve. Branch
        # attachments remain at the original knots of each coarse model.
        if self.lod==0 and len(p)>2 and max(radii)>=.044:
            refined=[]; radii2=[]; shades=[]
            tangent=[unit(p[min(i+1,len(p)-1)]-p[max(0,i-1)]) for i in range(len(p))]
            for i in range(len(p)-1):
                d=np.linalg.norm(p[i+1]-p[i])
                n=3 if max(radii)>.085 else 2
                for j in range(n):
                    t=j/n; a=1-t
                    refined.append((a*a*(1+2*t))*p[i]+(t*t*(1+2*a))*p[i+1]+d*a*t*(a*tangent[i]-t*tangent[i+1]))
                    radii2.append(radii[i]*a+radii[i+1]*t)
                    shades.append(color if isinstance(color,str) else color[i])
            p=np.array(refined+[p[-1]]);radii=radii2+[radii[-1]]
            if not isinstance(color,str): color=shades+[color[-1]]
        a=self.get("bark")
        for i,pt in enumerate(p):
            d=unit(p[min(len(p)-1,i+1)]-p[max(i-1,0)])
            if vec is None:vec=Z if abs(d[2])<.9 else X
            vec=unit(vec-np.dot(d,vec)*d); ortho=np.cross(d,vec)
            if i:length+=np.linalg.norm(pt-p[i-1])
            for j in range(sides+1):
                u=j/sides; ang=u*math.tau
                n=math.cos(ang)*vec+math.sin(ang)*ortho
                k=len(a.v)
                a.point(pt+radii[i]*n*(1.+.037*math.cos(3*ang+length*2)),n,(u,length*.66),shade(color,i))
                if i and j:a.quad(k-sides-2,k-1,k,k-sides-1)
    def tri(self,a,b,c,color,normal=None):
        batch=self.get('blade')
        n=unit(np.cross(b-a,c-a)) if normal is None else unit(normal)
        for i,p in enumerate([a,b,c]):
            batch.t.append(len(batch.v))
            batch.point(p,n,(0,0),shade(color,i))
    def card(self,kind,base,tip,width,color='#ffffff',normal=None,bend=0.0,roll=0.0):
        batch=self.get(kind)
        axis=unit(tip-base)
        front=Z if abs(axis[1])>.75 else Y
        if kind=="fern":front=Y
        side=unit(np.cross(axis,front))
        normal0=np.cross(side,axis)
        across=(math.cos(roll)*side+math.sin(roll)*normal0)
        normal0=np.cross(across,axis)
        n=unit(normal if normal is not None else normal0)
        # Pixel coordinates of each hand-painted branchlet inside sprays.png.
        x0,y0,x1,y1,root={'pine':(0,0,629,600,303),'cherry':(638,0,1253,598,935),
            'maple':(0,610,630,1253,312),'silver':(720,607,1166,1247,914),
            'gold':(627,628,1253,1244,939),'oak':(0,629,624,1246,303),
            'azalea':(0,0,624,620,317),'fern':(628,0,1253,620,931)}[kind]
        steps=(4 if kind=="fern" else 2) if bend and self.lod<1 else 1
        for i in range(steps+1):
            t=i/steps; pos=base+(tip-base)*t+normal0*math.sin(math.pi*t)*bend
            for sign,x in [(-1,x0),(1,x1)]:
                batch.point(pos+across*width*((x-root)/(x1-x0)),unit(n+across*.13*sign),
                         (x/1254,(y1+(y0-y1)*t)/1254),shade(color,0))
            k=len(batch.v)
            if i:batch.quad(k-4,k-2,k-1,k-3)
    def write(self,path):
        with path.open('wb') as f:
            f.write(struct.pack('<I',len(self.b)))
            for key,b in self.b.items():
                vertices=np.array(b.v,dtype='<f4');indices=np.array(b.t,dtype='<u4')
                assert np.isfinite(vertices).all() and indices.max()<len(vertices)
                f.write(struct.pack('<III',len(key),len(vertices),len(indices))+key.encode())
                f.write(vertices.tobytes());f.write(indices.tobytes())
        print(path.name,sum(len(s.t)//3 for s in self.b.values()),flush=True)
if __name__=='__main__':
    out.mkdir(exist_ok=True)
    (out/".gdignore").touch()
    for name in sys.argv[1:] or ['pine','cherry','maple','silver','grass','flower','yellow','azalea','fern','oak','gold']:
        for lod in range(3):
            for i,seed in enumerate([42,189,321]):
                m=Mesh(lod)
                if name=='pine':pine.build(m,seed,lod)
                elif name in ['azalea','fern']:understory.build(m,seed,lod,kind=name)
                elif name in ['cherry','maple','gold','oak']:deciduous.build(m,seed,lod,kind=name)
                else:meadow.build(m,seed,lod,kind=name)
                m.write(out/f'{name}_{lod}_{i}.bin')
