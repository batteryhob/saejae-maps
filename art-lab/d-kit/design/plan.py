"""Generate site attributes and a stable object ledger from the actual Godot height grid.
All distances in metres. Only art placement data and field coordinates are authored.
"""
from pathlib import Path
import numpy as np, json, math, sys
from scipy.spatial import cKDTree
from scipy.ndimage import map_coordinates, gaussian_filter
from collections import Counter
here=Path(__file__).parent
out=Path(sys.argv[1]) if len(sys.argv)>1 else here.parent/'patch/art/d/site'
out.mkdir(parents=True,exist_ok=True)
data=json.load(open(here/'field/routes.json'))
terrain=np.fromfile(here/'field/terrain.bin','<f').reshape(data['size'][::-1])
X,Z=data['origin']
assert (X,Z)==(-240,-432)
px=2
H,W=726*px,474*px
z,x=np.mgrid[:H,:W].astype('f')/px
x+=X+.5/px;z+=Z+.5/px
def height(x,z):
 return map_coordinates(terrain,[(z-Z)/data['cell'],(x-X)/data['cell']],order=1,mode='nearest')
y=height(x,z)
gz,gx=np.gradient(y,1/px)
steep=np.hypot(gx,gz)
# Illumination proxy. Sun vector in the hero foliage material, sampled against
# the actual ground at 7 ranges. Overhanging trees and separate cliff meshes
# are deliberately not included in this estimate.
sun=np.clip((.734+.386*gx-.559*gz)/np.sqrt(1+gx*gx+gz*gz),0,1)
for r in [2,4,8,14,24,40,65]:
 sky=(height(x-.386*r,z+.559*r)-y)/r
 sun*=np.clip((.86-sky)*5,.25,1.)
sun=gaussian_filter(sun,2)
route=np.full(x.shape,32.,'f'); water=np.full_like(route,32.);flow=np.zeros_like(route)
def ribbon(points,iswater=False):
 a=np.array(points)
 for l in range(0,len(a)-1,70):
  q=a[l:l+71]
  if len(q)<2:continue
  # Localised search over 25 cm samples. No grid patterns across tile joins.
  ix,iz=np.floor((q[:,:2].min(axis=0)-[X,Z]-15)*px).astype(int).clip(0)
  jx,jz=np.ceil((q[:,:2].max(axis=0)-[X,Z]+15)*px).astype(int)
  sel=np.s_[iz:jz,ix:jx]
  distances,idx=cKDTree(q[:,:2]).query(np.stack((x[sel],z[sel]),axis=2))
  if iswater:
   dist=distances-q[idx,2]
   update=dist<water[sel]
   water[sel][update]=dist[update]
   tangent=np.gradient(q[:,:2],axis=0)[idx]
   flow[sel][update]=np.arctan2(tangent[:,:,0],tangent[:,:,1])[update]
  else:route[sel]=np.minimum(route[sel],distances)
for key,f in data['floors'].items():
 a=np.array(f['rows'])
 if f['kind']=='stream':
  widths=.304*(a[:,4]+a[:,5])*(1.+.097*np.cos(.36*a[:,3])+.07*np.sin(.89*a[:,3]))
  ribbon(np.c_[a[:,0],a[:,2],widths],True)
 else:ribbon(a[:,[0,2]])
def link(q):
 a=np.array(q)
 p=[np.linspace(u,v,max(3,int(np.linalg.norm(u-v)*5)),endpoint=False) for u,v in zip(a,a[1:])]
 ribbon(np.vstack(p),True)
# Two art-only connections over pad floors. No edit to the underlying route data.
link([[-25.5,-137.3,6.65],[-22.1,-133.7,7.63],[-16.1,-130.2,6.36],[-11.8,-128,5.64],[-9,-123.3,4.35],[-5.5,-117.8,3.54],[-2,-109,2.4]])
link([[6,20,2.48],[10.95,25.9,1.52],[13.2,32,1.48],[14.5,39.4,1.95],[14,50,2.55]])
wet=water<0
flow=gaussian_filter(flow,1.0)
damp=np.exp(-np.maximum(water,0)*.20)
clear=np.full_like(y,50.)
for i,j,r,id in data['free']:clear=np.minimum(clear,np.hypot(x-i,z-j)-r)
# Exact wall lines, keep the player-side toe unobstructed. Do not scatter
# on sky-facing caps whose elevation differs from the heightfield.
wall=np.full_like(y,50.)
for lines in data['walls']:
 for l,r in zip(lines,lines[1:]):
  p=np.array(l[:2]);v=np.array(r[:2])-p
  t=np.clip(((x-p[0])*v[0]+(z-p[1])*v[1])/(v@v),0.,1.)
  wall=np.minimum(wall,np.hypot(x-p[0]-v[0]*t,z-p[1]-v[1]*t))
forbid=(wall<5.4)|((x>-38)&(x<-22)&(z>-161)&(z<-142))|((x>-12)&(x<16)&(z>-163)&(z<-145))|((x>26)&(x<46)&(z<-340)&(z>-365))
# Leave a 9 m sightline for the cliff and a broad view of the plunge pool.
canyon=(z< -85)&(z> -146)&(x> -36)&(x<23)
rng=np.random.default_rng(72881)
def field(n):
 from scipy.ndimage import zoom
 a=rng.standard_normal((H//n+1,W//n+1))
 return zoom(a,(H/a.shape[0],W/a.shape[1]),order=3).astype('f')
flock=field(17)+.37*field(6)
meadow=field(31)
exposure=np.clip((y-77)/55.,0,1)
rgb=np.stack([1.-route/4.5,.5-water/20.,sun,flow/(2*np.pi)+.5],axis=2)
(np.clip(rgb,0,1)*255+.5).astype('u1').tofile(here/'field/site.bin')
# Big objects use invariant positions and scale. Ground cover remains streamed.
valid=(clear>0)&(~forbid)&(x<X+470)&(z<Z+720)
tree_ok=valid&(route>4.65)&(water>3.1)&(steep<1.38)&(flock>-.81)&(~canyon)
tree_ok&=~((x>-30)&(x<25)&(z>12)&(z<55)&(np.hypot(x+4,z-36)<20))
leg=[]
def put(name,i,j,scale,rot=None,k=None):
 leg.append([name,round(float(x[i,j]),2),round(float(z[i,j]),2),round(float(scale),3),round(float(rng.uniform(0,6.28) if rot is None else rot),3),int(rng.integers(3) if k is None else k)])
treegrid=np.zeros(x.shape,bool)
rockgrid=np.zeros_like(treegrid)
def nearest(grid,i,j,r):
 n=int(np.ceil(r*px))
 return grid[max(0,i-n):i+n+1,max(0,j-n):j+n+1].any()
def locs(test,n):
 ids=np.argwhere(test)
 return ids[rng.choice(len(ids),min(n,len(ids)),replace=False)]
for i,j in locs(tree_ok,24000):
 f=flock[i,j]
 if nearest(treegrid,i,j,3.2 if f>.23 else 4.2):continue
 if rng.random()<.54*exposure[i,j] and meadow[i,j]<-.3:continue
 treegrid[i,j]=True
 # The common lower-canopy oak, slender birch near water, ridgeline pines.
 a=rng.random()
 chance=.085+.36*exposure[i,j]+.20*min(1.,steep[i,j])+.075*f
 if water[i,j]<9.5 and a<.55:kind='birch'
 elif a<chance:kind='pine'
 elif a>.95:kind='birch'
 elif meadow[i,j]>.42 or a>.81:kind='deciduous'
 else:kind='oak'
 put(kind,i,j,rng.uniform(.68,1.23))
# Thin the one canopy blocking the channel. Keep the two edge stands.
def locate(u,v):
 return int((v-Z)*px),int((u-X)*px)
for row in list(leg):
 k,u,v=row[:3]
 if k in ["deciduous","pine","birch","oak"] and -85<v<-72 and abs(u-3.-.36*(v+69.))<3.6:
  leg.remove(row)
  treegrid[locate(u,v)]=False
 if k=='birch' and 3.8<u<5. and -70.<v<-67.:
  row[3]=.565
# Asymmetrical outcrops beside the plunge pool.
for u,v,s,phi,k,name in [(-9.5,-136.6,1.22,1.18,1,'pine'),(-13.1,-140.6,.83,-.27,0,'pine'),(-5.4,-133.5,.87,3.8,2,'birch'),(-26.1,-124.4,1.18,.34,2,'pine'),(-23.2,-121.4,.85,-.44,2,'deciduous')]:
 i,j=locate(u,v)
 if valid[i,j] and water[i,j]>3.1 and route[i,j]>4.65 and steep[i,j]<1.38 and not nearest(treegrid,i,j,3.2):
  treegrid[i,j]=True
  put(name,i,j,s,phi,k)
# Stone sets follow the bank normal and slope class. One root plus chips.
# width is already the maximum footprint in metres, not a radius.
def deposit(i,j,kind,s,rot=None,k=None):
 if i<0 or j<0 or i>=H or j>=W:return False
 if not valid[i,j] or route[i,j]<1.64+.57*s or clear[i,j]<s*.59 or steep[i,j]>1.37:return False
 if water[i,j]<-1.10 and s>1.0:return False
 if nearest(treegrid,i,j,.4+.28*s) or nearest(rockgrid,i,j,.24*s):return False
 put(kind,i,j,s,rot,k)
 rockgrid[i,j]=True
 return True
# Landmark slabs hold the near bank without crossing the pool or the trail.
for u,v,s,phi,k in [(-14,-119.5,3.7,1.2,0),(-15.6,-120.4,2.21,1.5,1),(-3.3,-125.9,3.41,.7,2),(-2.2,-125.2,2.23,.9,1),(-19.1,-123.,3.92,.88,2),(-10.7,-115.3,2.7,.3,0),(19.9,-22.3,2.85,.4,0),(28,-23.9,2.26,.9,1),(29.2,-25.1,2.6,.6,2),(4.7,148.8,2.3,.7,0),(14.6,141,2.45,-.65,2),(2.3,142.8,3.15,-.4,0),(32.4,-359.9,3.4,.8,0),(43.5,-360.6,3.3,-.24,2)]:
 i,j=round((v-Z)*px),round((u-X)*px)
 if 26<u<46 and v<-350:valid[i,j]=True
 deposit(i,j,'slab',s,phi,k)
for group,allowed,n in [('bank',(water>-.67)&(water<3.45),1550),('edge',(steep>.34)&(steep<1.14)&(route<13.),1410),('floor',(route>2.2)&(route<6.5)&(steep<.37),665)]:
 for i,j in locs(valid&allowed,n):
  if nearest(rockgrid,i,j,2.3 if group=='bank' else 3.8):continue
  if group=='bank':
   kind='slab' if water[i,j]>.22 and rng.random()<.36 else 'stream'
   size=rng.uniform(1.34,3.35) if kind=='slab' else rng.uniform(.47,1.37)
  elif group=='edge':
   kind='shard' if rng.random()<.68 else 'slab'
   size=rng.uniform(.66,2.95)
  else:
   kind='slab' if rng.random()<.64 else 'shard'
   size=rng.uniform(.42,1.64)
  if not deposit(i,j,kind,size):continue
  for _ in range(rng.integers(2,7)):
   offset=rng.uniform(.5,1.22)*size
   a=rng.uniform(0,6.283)
   deposit(i+round(math.sin(a)*offset*px),j+round(math.cos(a)*offset*px),'stream' if group=='bank' else kind,size*rng.uniform(.19,.62))
from scipy.ndimage import distance_transform_edt
canopy=distance_transform_edt(~treegrid)/px
# Lower slabs on the right, steeper fractured stone at the wet wall.
for u,v,s,phi,k,name in [(-14.6,-138,5.1,.1,2,"shard"),(-12.2,-135.2,3.6,1.2,0,"slab"),(-8.,-131.3,4.3,.54,1,"slab"),(-6.,-129.,2.8,.33,1,"shard"),(-24.4,-126.8,5.2,.3,2,"slab"),(-28.5,-129.4,4.9,1.6,0,"shard"),(-20.2,-124.,3.7,2.1,2,"shard")]:
 i,j=locate(u,v)
 deposit(i,j,name,s,phi,k)
stones=distance_transform_edt(~rockgrid)/px
# Habitat data. Canopy distance, permission, cluster pressure, rock distance.
allowed=~forbid&(clear>-.25)
eco=np.stack([canopy/9.,allowed,.49+.22*flock,stones/3.2],axis=2)
(np.clip(eco,0,1)*255+.5).astype('u1').tofile(here/'field/habitat.bin')
ledger={}
for row in leg:
 k='%d,%d'%(math.floor(row[1]/10.),math.floor(row[2]/10.))
 ledger.setdefault(k,[]).append(row)
json.dump(ledger,open(out/'ledger.json','w'),separators=(',',':'),sort_keys=True)
tot=Counter(r[0] for r in leg)
print('ledger',len(leg),dict(tot))
