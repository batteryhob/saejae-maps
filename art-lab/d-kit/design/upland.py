"""Generate D's extended woodland. Run AFTER river.py. Units are game metres.
Species habitat *proxies*. No abundance target or conversion from a field inventory.
"""
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
from pathlib import Path
from collections import Counter
import os,json,math,sys,csv,shutil

D=Path(__file__).parent/'field'
out=Path(sys.argv[1]) if len(sys.argv)>1 else D.parent.parent/'patch/art/d/site'
info=json.load(open(D/'routes.json'))
ledger=json.load(open(out/'ledger.json'))
X,Z=info['origin']
terrain=np.fromfile(D/'terrain.bin','<f').reshape(info['size'][::-1])
shape=(1452,948)
Zs,Xs=np.mgrid[:shape[0],:shape[1]].astype('f')*.5+.25
Zs+=Z; Xs+=X
def grid(name):
 return np.fromfile(D/(name+'.bin'),'u1').reshape(*shape,4).astype('f')/255.
land=grid('site')
hab=grid('habitat')
wash=grid('wash')
rows=[r.copy() for key in sorted(ledger) for r in ledger[key]]
def ground(u,v):
 return ndi.map_coordinates(terrain,[(v-Z)/info['cell'],(u-X)/info['cell']],order=1,mode='nearest')
def at(x,z):
 return int((z-Z)*2),int((x-X)*2)
def angle(axis):
 return np.arctan2(-axis[1],axis[0])
def mark(buf,x,z,w,a):
 i,j=at(x,z);n=math.ceil(3*w)
 s=np.s_[max(i-n,0):i+n+1,max(j-n,0):j+n+1]
 np.maximum(buf[s],a*np.maximum(0.,1.-((Xs[s]-x)**2+(Zs[s]-z)**2)/(w*w))**1.5,out=buf[s])
rock_keys=['shard','slab','stream','tor','bedrock','talus','gravel']
assert not any(r[0] in ['zelkova','hornbeam','willow'] for r in rows), "must follow river.py"
trees=[r for r in rows if r[0] not in rock_keys]
rocks=[r for r in rows if r[0] in rock_keys]
assert len(trees)+len(rocks)==len(rows)
treepoints=np.array([r[1:3] for r in trees])
rockpoints=np.array([r[1:3] for r in rocks])
y=ground(Xs,Zs)
gz,gx=np.gradient(y,.5)
steep=np.hypot(gx,gz)
path=(1.-land[:,:,0])*4.5
wet=land[:,:,1]>.5
# Beyond 10 m the signed-distance texture saturates. Expand it with an EDT here.
bank=np.where(land[:,:,1]>.01,(.5-land[:,:,1])*20.,ndi.distance_transform_edt(~wet)*.5)
slope=ndi.gaussian_filter(steep,1.4)
light=land[:,:,2]
mosaic=np.sin(.118*Xs+.076*Zs)+.72*np.cos(.192*Zs-.063*Xs)+.49*np.sin(.272*Xs+.174*Zs)
allow=hab[:,:,1]>.5
# Keep existing approach buffers, crest and waterfall sightlines clear.
allow &= (Xs<X+470)&(Zs<Z+720)&(Xs>X+3)&(Zs>Z+3)
allow &= ~((Xs>-38)&(Xs<23)&(Zs>-175)&(Zs<-110))
allow &= ~((Xs>-36)&(Xs<19)&(Zs>-113)&(Zs<-82)&(np.abs(Xs-3.-.36*(Zs+69))<6.))
for u,v,r,name in info['free']:
 i,j=at(u,v);n=math.ceil((r+4)*2)
 s=np.s_[max(i-n,0):i+n+1,max(j-n,0):j+n+1]
 allow[s]&=((Xs[s]-u)**2+(Zs[s]-v)**2)>(r+.8)**2
rng=np.random.default_rng(632820)
# -- choose --
# Reidentify overlapping tree types rather than stack crowns on steep slopes.
# Preserve a mixed bank and a layered stand on the leeward side.
for row in trees:
 k,u,v,s,phi,w=row
 a=at(u,v)
 if not allow[a] or path[a]<4.:continue
 d,b,n,sl=bank[a],y[a],mosaic[a],slope[a]
 if 2.8<d<13 and sl<.82 and b<73 and (n>-.47 or k=='deciduous') and k!='pine':
  row[0]='zelkova'
  row[3]=round(.82+.21*(s-.68)/.55,3)
 elif d>5. and 17<b<123 and sl<1.38 and n>.135 and (light[a]<.62 or d<27) and k in ('deciduous','oak'):
  row[0]='hornbeam'
 elif d>11. and 30<b<106 and sl<1.26 and n>1.3 and light[a]<.47 and k=='pine':
  row[0]='hornbeam'
# Stable stones in the original stay in place. New clusters are sampled by habitat.
base_rock=cKDTree(rockpoints)
base_tree=cKDTree(treepoints)
sizes=np.array([r[3] for r in rocks])
newtree=[]
def sample_grid(eligible):
 a=np.argwhere(eligible)
 rng.shuffle(a)
 return a
# Do not leave crowns on the climb, the arena or the line through the waterfall.
free_trees=allow&(path>3.74)&(y<73)&(bank>1.02)&(slope<.68)&(bank<9)
free_trees&=~((Xs>-29)&(Xs<24)&(Zs>12)&(Zs<55)&(np.hypot(Xs+4,Zs-36)<20))
free_trees&=~((Xs>-21)&(Xs<20)&(Zs>-102)&(Zs<-54))
for kind,ok,separation in [('willow',(bank<2.58)&(slope<.44)&(mosaic<-.38),11.),('zelkova',(bank>2.9)&(mosaic>-.12),10.)]:
 for i,j in sample_grid(free_trees&ok):
  u,v=float(Xs[i,j]),float(Zs[i,j])
  if base_tree.query([u,v])[0]<4.25:continue
  dist,id=base_rock.query([u,v])
  if dist<.6+sizes[id]*.55:continue
  if newtree and min(math.hypot(u-x,v-z) for _,x,z,*_ in newtree)<separation:continue
  scale=rng.uniform(.68,.87) if kind=='willow' else rng.uniform(.87,1.14)
  newtree.append([kind,u,v,round(scale,3),round(rng.random()*math.tau,3),int(rng.integers(3))])
trees.extend(newtree)
rows.extend(newtree)
tree_db=cKDTree([r[1:3] for r in trees])
newstone=[]
bins={}
def crowd(x,z,s,min_gap):
 ix,iz=int(x//6),int(z//6)
 for j in range(iz-2,iz+3):
  for i in range(ix-2,ix+3):
   for _,u,v,w,*_ in bins.get((i,j),[]):
    if (u-x)**2+(v-z)**2<max(min_gap,(s+w)*.72)**2:return True
 return False
def new_rocks(name,sel,gap,low,high):
 candidates=sample_grid(allow&sel&(path>1.14+low*.54))
 points=np.stack((Xs[tuple(candidates.T)],Zs[tuple(candidates.T)]),axis=1)
 d_t=tree_db.query(points)[0]
 d_r,ids=base_rock.query(points,k=3)
 for l,(i,j) in enumerate(candidates):
  u,v=points[l].astype(float)
  s=round(float(rng.uniform(low,high)),3)
  if path[i,j]<1.2+s*.54 or d_t[l]<.45+s*.56:continue
  if np.any(d_r[l]<(s+sizes[ids[l]])*.43):continue
  if crowd(u,v,s,gap):continue
  if name in ('bedrock','gravel'):
   rot=float(land[i,j,3])*math.tau-math.pi*.5+rng.uniform(-.292,.292)
  else:rot=math.atan2(gx[i,j],gz[i,j])+rng.uniform(-.47,.47)
  # reject roots suspended above bent or highly uneven ground
  ph=np.arange(0,math.tau,.7854)
  xx=u+s*.39*np.cos(ph);zz=v+s*.39*np.sin(ph)
  errors=ground(xx,zz)-y[i,j]-gx[i,j]*(xx-u)-gz[i,j]*(zz-v)
  if np.min(errors)<-.029*s-.028:continue
  if not all(allow[at(x,z)] for x,z in zip(xx,zz)):continue
  if any(math.hypot(u-xx,v-zz)<r+s*.56 for xx,zz,r,_ in info['free']):continue
  a=[name,float(u),float(v),s,round(rot,4),int(rng.integers(3))]
  newstone.append(a)
  bins.setdefault((int(u//6),int(v//6)),[]).append(a)
# Flat lenses run along the flow. Gravel trails off at the low margin.
new_rocks('bedrock',(bank>.95)&(bank<3.64)&(slope<.37)&(mosaic>-.61),9.5,2.,4.)
new_rocks('gravel',(bank>.11)&(bank<1.16)&(slope<.35),1.69,.67,1.58)
# Debris fans cluster below rock breaks. Tors keep a clear margin from trails.
new_rocks('tor',(slope>.31)&(slope<.89)&(y>52)&(mosaic>.79)&(bank>4.5)&(path>=4.48),16.,2.46,5.02)
new_rocks('talus',(slope>.27)&(slope<.87)&(bank>3.3)&(path<4.48)&(mosaic<.15),6.2,1.26,2.95)
rocks.extend(newstone)
rows.extend(newstone)
# After sampling, move just three trees out of the surveyed camera orbits.
# Keep the sampled stone layout, variants, scales and shrine tree unchanged.
# Apply before indexing tiles and before baking root clearance and canopy shade.
relocated={}
for family,old,u,v,turn in [
 ('zelkova',(3.75,-62.25),-8.25,-60.75,None),  # waterfall approach
 ('zelkova',(29.25,-11.25),10.75,-14.75,1.96), # bury all nine root tips
 ('oak',(98.25,14.75),107.25,27.75,None),       # autumn shelf
]:
 [tree]=[t for t in trees if t[0]==family and tuple(t[1:3])==old]
 a=at(u,v)
 assert allow[a] and path[a]>=4. and slope[a]<.82
 if family=='zelkova':assert 2.8<bank[a]<13 and y[a]<73
 assert all(t is tree or math.hypot(u-t[1],v-t[2])>=4.25 for t in trees)
 assert all(math.hypot(u-t[1],v-t[2])>=.6+.56*t[3] for t in rocks)
 relocated[old]=(u,v)
 tree[1:3]=[u,v]
 if turn is not None:tree[4]=turn
print('extended',len(rows),'trees',len(trees),Counter(r[0] for r in trees),'new',Counter(r[0] for r in newtree),flush=True)
print('rocks',len(rocks),Counter(r[0] for r in rocks),flush=True)
# Bake new rooting distance, dark grounding and canopy occlusion, retaining
# the first layer for the exact same camera with D_ECO=off.
for key in ('wash','habitat'):shutil.copyfile(D/(key+'.bin'),D/('early_'+key+'.bin'))
shutil.copyfile(out/'ledger.json',out/'early.json')
# Rebuild the base layer from the unchanged early ledger, translating only
# those original shadows. Max-blended canopies cannot be subtracted in place.
from ground_shade import ground_shade
def original_footprints():
 for batch in ledger.values():
  for k,x,z,*rest in batch:
   yield (k,*relocated.get((x,z),(x,z)),*rest)
wash[:,:,2],wash[:,:,3]=ground_shade(original_footprints(),Xs,Zs,at)
wash[:,:,2:]=np.floor(wash[:,:,2:]*255+.5)/255.
grass=np.ones(shape,bool);rubble=np.ones(shape,bool)
for k,u,v,s,*_ in trees:
 grass[at(u,v)]=False
 if k in ['zelkova','willow','hornbeam']:
  mark(wash[:,:,2],u+1*s,v-1*s,(4.72 if k=='zelkova' else 3.75)*s,.91)
  mark(wash[:,:,3],u,v,1.31*s,.86)
for k,u,v,s,*_ in rocks:
 rubble[at(u,v)]=False
 if k in rock_keys[3:]:
  mark(wash[:,:,3],u,v,s*.58,(.41 if k=='gravel' else .86))
hab[:,:,0]=ndi.distance_transform_edt(grass)/18.
hab[:,:,3]=ndi.distance_transform_edt(rubble)/6.4
for key,a in [('habitat',hab),('wash',wash)]:
 (np.clip(a,0,1)*255+.5).astype('u1').tofile(D/(key+'.bin'))
ledger={}
for r in rows:
 ledger.setdefault('%d,%d'%(math.floor(r[1]/10),math.floor(r[2]/10)),[]).append(r)
json.dump(ledger,open(out/'ledger.json','w'),separators=(',',':'),sort_keys=True)
with (D/'niches.csv').open('w',newline='') as f:
 w=csv.writer(f)
 w.writerow(['group','root_x','root_z','scale','form','map_height','bank_signed_m','path_m_clipped_4.5','slope_rise_run','light_proxy'])
 for k,u,v,s,_,idx in rows:
  a=at(u,v)
  w.writerow([k,u,v,s,idx]+[round(float(t[a]),4) for t in (y,bank,path,slope,light)])
assert len(trees)==len(set(tuple(t[1:3]) for t in trees))

# Bake only after the final world roots, shade and ecological seed are fixed.
from canopy import bake as bake_silhouettes
bake_silhouettes(out)
