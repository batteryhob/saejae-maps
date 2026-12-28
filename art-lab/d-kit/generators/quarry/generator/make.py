"""Generate metre-scale support surfaces using deterministic profiles and plane cuts."""
import math, json, os
from pathlib import Path
import numpy as np
from scipy.spatial import ConvexHull
base=Path(__file__).parent
# shoulder plan, height, depth factor, ridge shear, top taper and selective cuts
shapes=[
 ('slab',0,.268,.71,.12,-.06,.08, .74, (-.92,-.94,.97,-.88,.95,.97,-.92,.55)),
 ('slab',1,.352,.84,-.14,.11,-.25, .66, (-.94,-.83,.85,-.87,.94,.74,-.69,.99)),
 ('slab',2,.208,.58,.075,.09,.09, .78, (-.96,-.44,.74,-.99,.96,.78,-.84,.85)),
 ('stream',0,.43,.83, .06,-.07,-.12,.47, ()),
 ('stream',1,.39,.66, -.05,.08,.08,.46, ()),
 ('stream',2,.568,.94,.03,-.11,.22,.46, ()),
 ('shard',0,.899,.54,-.22,.08,-.33, .39, (-.92,-.95,.74,-.45,.95,.94,-.99,.63)),
 ('shard',1,.622,.71,.21,.03,.24,.63, (-.97,-.61,.71,-.94,.97,.75,-.77,.98)),
 ('shard',2,.76,.82,.22,-.13,-.11,.5, (-1,-.08,.72,-.99,.9,.91,-.71,.75))]
def geom(name,k,h,d,sx,sz,slant,taper,plan):
    r=np.random.default_rng(1086+67*k+199*['slab','stream','shard'].index(name))
    cloud=[]
    if name=='stream':
        # The same joint faces are worn down into round shoulders on alluvial stones.
        power=[.84,.72,.92][k]
        for j,cnt in enumerate([8,12,13,12,10,7]):
            f=[-.91,-.619,-.175,.28,.67,.91][j]
            for i in range(cnt):
                angle=math.tau*(i+r.uniform(-.13,.13)+.52*(j%2))/cnt
                a=f+r.uniform(-.067,.067)
                def powerf(v): return math.copysign(abs(v)**power,v)
                x=powerf(math.cos(angle)*math.sqrt(1-a*a))
                z=powerf(math.sin(angle)*math.sqrt(1-a*a))
                u=powerf(a)
                x+=u*sx+.046*math.sin(3*angle+.33*k)
                z+=u*sz+.053*math.sin(2*angle+.18*k)
                cloud.append([x,u+slant*x+.032*z+r.uniform(-.038,.038),z*d])
    else:
        verts=np.array(plan).reshape(4,2)
        pts=[]
        for idx,c in enumerate(verts):
            # One broad chamfer, with uneven ends cut at each joint.
            pts.append(.69*c+.31*verts[idx-1])
            pts.append(.92*c+.08*verts[(idx+1)%4])
        slab=name=='slab'
        for i,(rx,rz) in enumerate(pts):
            joint=r.uniform(-.095,.055)
            extent=r.uniform(.945,1.08)
            for j,(scale,a) in enumerate([(.79,-1.),(1.,-.39),(.9 if slab else .83,.54), (taper,1.)]):
                w=scale*extent*(1+r.uniform(-.067,.067))
                x=rx*w+sx*a+rz*.066
                z=rz*w+sz*a+joint
                lean=slant*x+(.093 if k==1 else -.063)*z+.024*rx*rz
                uy=a+lean+r.uniform(-.021,.021) if j==3 else a+.74*lean+r.uniform(-.134,.134)
                cloud.append([x,uy,d*z])
        if not slab:
            cloud.append([sx*1.17,1.24 if k!=1 else 1.095,sz])
    cloud=np.array(cloud)
    bounds=cloud.max(axis=0)-cloud.min(axis=0)
    cloud-=.5*(cloud.max(axis=0)+cloud.min(axis=0))
    cloud[:,[0,2]]/=max(bounds[0],bounds[2])
    cloud[:,1]=(cloud[:,1]/bounds[1]+.5)*(h+.10)-.10
    hull=ConvexHull(cloud)
    verts=hull.vertices
    xyz=cloud[verts]
    normal=np.zeros_like(xyz)
    remap={v:i for i,v in enumerate(verts)}
    faces=[]
    edges={}
    for face,plane in zip(hull.simplices,hull.equations):
        f=np.array([remap[v] for v in face])
        n=plane[:3]
        p,q,t=xyz[f]
        if np.dot(np.cross(q-p,t-p),n)>0:f=f[::-1]
        for i in range(3):
            a,b,c=f[i],f[(i+1)%3],f[(i+2)%3]
            u=xyz[b]-xyz[a]
            v=xyz[c]-xyz[a]
            w=math.atan2(np.linalg.norm(np.cross(u,v)),np.dot(u,v))
            normal[a]+=w*n
            edges[(a,b)]=1
        faces.append(f.tolist())
    assert len(edges)==3*len(faces) and all((b,a) in edges for a,b in edges)
    normal/=np.linalg.norm(normal,axis=1)[:,None]
    return dict(name=name+'_'+str(k),kind=['slab','stream','shard'].index(name),variant=k,
        points=xyz.tolist(),normals=normal.tolist(),indices=sum(faces,[]),top=h)
(base/'source.json').write_text(json.dumps([geom(*shape) for shape in shapes]))
