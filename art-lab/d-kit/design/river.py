"""A separate art study. Rerun after plan.py. Do not write to the map/ground."""
import numpy as np
from pathlib import Path
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
import json,csv,math,sys
D=Path(__file__).parent/'field'
out=Path(sys.argv[1]) if len(sys.argv)>1 else D.parent.parent/'patch/art/d/site'
info=json.load(open(D/'routes.json'))
ledger=json.load(open(out/'ledger.json'))
X,Z=info['origin']
assert [X,Z]==[-240,-432]
height=np.fromfile(D/'terrain.bin','<f').reshape(info['size'][::-1])
shape=(1452,948)
Zs,Xs=np.mgrid[:shape[0],:shape[1]].astype('f')*.5+.25
Zs+=Z; Xs+=X
base=np.fromfile(D/'site.bin','u1').reshape(*shape,4).astype('f')/255.
hab=np.fromfile(D/'habitat.bin','u1').reshape(*shape,4).astype('f')/255.
wet=np.full(shape,72.,'f')
path=wet.copy()
bearing=np.zeros((*shape,2),'f')
def sample(p):
 return ndi.map_coordinates(height, [(p[:,1]-Z)/info['cell'],(p[:,0]-X)/info['cell']],order=1,mode='nearest')
def unit(a):return a/np.maximum(np.linalg.norm(a,axis=1,keepdims=True),.0001)
def emit(q,width=None):
 speed=unit(np.gradient(q,axis=0))
 # Closest of overlapping batches. A tangent based on the full line is continuous across batch boundaries.
 for start in range(0,len(q),90):
  end=start+98
  seg=q[start:end]
  x0,z0=np.maximum(0,np.floor((seg.min(axis=0)-[X,Z]-15)*2).astype(int))
  x1,z1=np.ceil((seg.max(axis=0)-[X,Z]+15)*2).astype(int)
  sel=np.s_[z0:z1,x0:x1]
  dist,ix=cKDTree(seg).query(np.stack((Xs[sel],Zs[sel]),axis=2))
  ix=ix+start
  if width is None:
   np.minimum(path[sel],dist,out=path[sel])
  else:
   depth=dist-width[ix]
   closer=depth<wet[sel]
   wet[sel][closer]=depth[closer]
   bearing[sel][closer]=speed[ix][closer]
def link(points):
 a=np.array(points)
 p=np.vstack([np.linspace(u,v,max(3,int(np.linalg.norm(u-v)*6)),endpoint=False) for u,v in zip(a,a[1:])]+[a[-1:]])
 emit(p[:,:2],p[:,2])
 return p
def smooth(a,b,s):
 t=np.clip((s-a)/(b-a),0,1)
 return t*t*(3-2*t)
branch=np.empty((0,3))
for key,f in info['floors'].items():
 a=np.array(f['rows'])
 q=a[:,[0,2]]
 if f['kind']=='stream':
  wid=.304*(a[:,4]+a[:,5])*(1.+.097*np.cos(.36*a[:,3])+.07*np.sin(.89*a[:,3]))
  if key=='d_f5':
   # The two original termini are away from the meadow centre and the kick target.
   t=smooth(2,12,a[:,3])
   wid*=.37+.63*t
   wid*=.45+.55*smooth(0.,9.,a[-1,3]-a[:,3])
   q[:,0]+=4.96*(1.-t)
   q[:,1]+=2.16*(1.-t)
   keep=a[:,3]<a[-1,3]-3.2
   q=q[keep];wid=wid[keep]
  if key=='d_s2':
   # The original prop is at (2.5,243). A narrow gravel bank stays visible beneath it.
   t=smooth(231.,243.,q[:,1])
   q[:,0]+=1.93*t
   wid=(1.-t)*wid+t*1.12
  emit(q,wid)
 elif key=='d_f1':
  # Left side looking up the pass is water. Opposite shoulder is the yellow earth track.
  j=np.argmin(((q-[8,142])**2).sum(axis=1))
  i=np.argmin(((q-[-45,97])**2).sum(axis=1))
  t=a[i,3]-a[:,3]
  active=smooth(-4,8,t)*(1-smooth(t[j]-5,t[j]+2,t))
  v=unit(np.gradient(q,axis=0))
  normal=np.column_stack([v[:,1],-v[:,0]])
  emit(q-normal*((.91+.14*np.sin(t*.27))*active)[:,None])
  rows=np.arange(i-11,j+13,-1)
  s=t[rows]
  off=1.48+.38*np.sin(s*.279+.59)+.15*np.sin(s*.59)
  center=q[rows]+normal[rows]*off[:,None]
  width=1.065+.18*np.sin(.35*s)+.17*np.sin(.69*s+.72)
  branch=np.column_stack([center,width])
  emit(center,width)
  link([[-49.,99.61,1.56],[-47.7,99.25,1.32],[*center[0],width[0]]])
  link([[*center[-1],width[-1]],[4.4,143.5,1.28],[5.3,143.8,1.56]])
 else:emit(q)
link([[-25.5,-137.3,6.65],[-22.1,-133.7,7.63],[-16.1,-130.2,6.36],[-11.8,-128,5.64],[-9,-123.3,4.35],[-5.5,-117.8,3.54],[-2,-109,2.4]])
link([[6,20,2.48],[10.95,25.9,1.52],[13.2,32,1.48],[14.5,39.4,1.95],[14,50,2.55]])
link([[3.93,246,1.12],[3.15,247.29,1.09],[2.65,248.2,.86],[2.3,249.63,.69],[2.0,250.3,.41]])
# Reinforce the softly rounded inlet with a stone canopy on the far edge of the pad.
manual=[
(-144.68,-30.60,2.32,1.7,2,'slab'),(-143.5,-30.88,1.94,.7,1,'shard'),(-146.09,-30.22,1.22,.84,0,'stream'),(-143.97,-29.17,.82,1.,2,'stream'),
(1.17,250.6,2.46,.11,2,'slab'),(2.42,250.61,2.17,2.09,0,'slab'),(3.35,249.63,1.77,.67,0,'shard'),(1.01,249.22,.84,.91,1,'stream'),(4.44,249.42,1.52,.47,1,'stream'),
(-49.75,98.25,1.32,.08,1,'slab'),(-49.29,98.54,.63,1.,0,'stream')]
def in_clear(x,z,s):
 return all((x-u)**2+(z-v)**2>=(r+s*.52)**2 for u,v,r,k in info['free'])
def at(x,z):
 return int((z-Z)*2),int((x-X)*2)
records=[r for k in sorted(ledger) for r in ledger[k]]
old=len(records)
trees=[r for r in records if r[0] not in ('stream','shard','slab')]
for r in list(records):
 k,x,z,s,_,_=r
 # Clear the line of sight from the shallow below the lip.
 if k=='stream' and (x,z)==(-15.25,-123.25):r[1:4]=[-14.64,-123.24,.471]
 if k=='stream' and (x,z)==(-14.25,-122.75):r[1:4]=[-14.03,-122.51,.419]
 if k in ('stream','shard','slab') and any(math.hypot(x-u,z-v)<.28*(size+s) for u,v,size,*_ in manual):records.remove(r)
rng=np.random.default_rng(202612)
def stamp(x,z,s,phi,k,name):
 if not in_clear(x,z,s):return False
 if min((math.hypot(x-a[1],z-a[2]) for a in trees if abs(x-a[1])<4),default=100)<max(1.,.51*s):return False
 records.append([name,round(float(x),3),round(float(z),3),round(float(s),3),round(float(phi),4),int(k)])
 return True
for a in manual:print('stamp',a[:2],stamp(*a))
tangents=unit(np.gradient(branch[:,:2],axis=0))
i=0
while i<len(branch):
 bx,bz,width=branch[i]; dx,dz=tangents[i]
 side=1 if rng.random()<.57 else -1
 dist=width*rng.uniform(.78,1.5)
 x=bx-dz*dist*side;z=bz+dx*dist*side
 s=rng.uniform(.33,1.18) if side==1 else rng.uniform(.26,.65)
 for count in range(rng.integers(2,5)):
  u=x+rng.normal()*.27*s;v=z+rng.normal()*.39*s
  size=s*(1 if not count else rng.uniform(.28,.65))
  if path[at(u,v)]>1.24+.52*size:
   stamp(u,v,size,rng.random()*6.28,rng.integers(3),'stream' if size<1. else 'slab')
 i+=rng.integers(8,21)
# Ambient contact, top-down shade and stones. Keep the two physical surfaces separate.
from ground_shade import ground_shade
can,contact=ground_shade(records,Xs,Zs,at)
rocks=np.zeros(shape,bool)
ledger={}
for r in records:
 k,x,z,s,phi,_=r
 ledger.setdefault('%d,%d'%(math.floor(x/10),math.floor(z/10)),[]).append(r)
 if k in ('slab','stream','shard'):rocks[at(x,z)]=True
hab[:,:,3]=ndi.distance_transform_edt(~rocks)/6.4
bearing=ndi.gaussian_filter(bearing,(1.13,1.13,0))
base[:,:,0]=1.-path/4.5
base[:,:,1]=.5-wet/20
base[:,:,3]=np.arctan2(bearing[:,:,0],bearing[:,:,1])/(np.pi*2)+.5
extra=np.dstack([.5+.5*bearing[:,:,0],.5+.5*bearing[:,:,1],can,contact])
for key,a in [('site',base),('habitat',hab),('wash',extra)]:
 (np.clip(a,0,1)*255+.5).astype('u1').tofile(D/(key+'.bin'))
json.dump(ledger,open(out/'ledger.json','w'),separators=(',',':'),sort_keys=True)
np.savetxt(D/'west.csv',np.c_[branch,sample(branch)],delimiter=',',header='X,Z,half_m,ground_y',fmt='%.4f',comments='')
print('art ledger',old,len(records),'trees',len(trees),'reach',branch[[0,-1]],'channel count',ndi.label(wet<=0,np.ones((3,3)))[1])
