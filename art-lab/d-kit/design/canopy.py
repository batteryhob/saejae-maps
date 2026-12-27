"""Offline tree assignment for the D surface layer. No runtime pair queries.
The old variant is a biological seed for stand(), so keep ledger.json intact.
Outputs only changes, keyed by stable world root (X,Z), in surveyed order.
"""
import json, csv, math, sys
from pathlib import Path
from collections import Counter
import numpy as np
from scipy.spatial import cKDTree

KINDS=('oak','deciduous','pine','zelkova','hornbeam','birch','willow')
SEASONS=('spring','summer','autumn','winter')
PINS={(20.25,-17.75),(-8.25,-60.75),(10.75,-14.75),(107.25,27.75),
      (4.25,-67.75),(-13.25,-140.75),(39.25,-339.75),(-12.75,13.75),(-17.75,13.75)}
def stand(r):
 k,x,z,_,_,v=r
 p=math.sin(.127*x+.067*z)+math.cos(.083*z-.038*x)
 if k=='deciduous':return ('cherry','oak','maple' if p<.48 else 'gold','birch')
 if k=='oak':
  prayer=abs(x-37)<4.5 and -341<z<-337
  a=k if prayer or (p<=.37 and v!=1) else 'gold' if p>.94 else 'maple'
  return ('cherry' if p>.78 else k,'oak',a,'pine')
 return (k,)*4
def solve(ledger):
 trees=sorted((r for g in ledger.values() for r in g if r[0] in KINDS),key=lambda a:(a[1],a[2]))
 n=len(trees)
 # Fixed scenery at the shrine and three authored lookouts outside the tile ledger.
 extra=[['pine',x,z,1.,0.,0] for x,z in [(19.5,26.),(20.5,-273.),(49.,-343.5)]]
 rim=[(0,8.67,-151.82,'cherry',1),(0,-2.82,-149.9,'pine',1),(0,-7.76,-151.82,'cherry',0),
      (1,-3.18,-149.9,'oak',2),(1,-7.76,-151.82,'pine',2),
      (2,8.72,-151.82,'maple',1),(2,-3.18,-149.9,'gold',2),(2,-7.76,-151.82,'pine',1),
      (3,8.13,-151.82,'pine',2),(3,-3.18,-149.9,'pine',1),(3,-7.76,-151.82,'pine',0)]
 allrows=trees+extra+[[k,x,z,1.,0.,v] for _,x,z,k,v in rim]
 spec=[stand(r) for r in trees+extra]+[tuple(k if i==s else '' for i in range(4)) for s,_,_,k,_ in rim]
 N=len(allrows)
 xy=[tuple(r[1:3]) for r in allrows]
 fixed={i for i in range(N) if i>=n or xy[i] in PINS}
 old=[r[5] for r in allrows]
 yaw=[r[4] for r in allrows]
 scale=[r[3] for r in allrows]
 neighbors=[[] for _ in range(N)]
 for i,j in sorted(cKDTree(xy).query_pairs(18.)):
  if i>=n:continue
  share=sum(k==m and k!='' for k,m in zip(spec[i],spec[j]))
  if not share:continue
  d=math.dist(xy[i],xy[j])
  delta=abs(math.remainder(yaw[i]-yaw[j],math.tau))
  look=(abs(scale[i]-scale[j])<.17 and delta<.85)
  # A single assignment shared by the four seasons. Near contacts dominate.
  w=(110000 if d<=6 else 2000 if d<=8 else 35 if d<=10 else 4 if d<=13 else .45)
  w*= (6./max(2,d))**2*(1+.25*(share-1))*(1.9 if look else 1.)
  neighbors[i].append((j,d,w))
  neighbors[j].append((i,d,w))
 movable=set(range(n))-fixed
 # Deterministic greedy, followed by local pair recoloring. Avoid an
 # artificial 0-1-2 sequence along a path. Keep a sampled form on ties.
 order=sorted(movable,key=lambda i:(-sum(w for j,d,w in neighbors[i]),i))
 c=[old[i] if i in fixed else -1 for i in range(N)]
 def scores(i,omit=-1):
  a=[.75,.75,.75];a[old[i]]=0.
  for j,d,w in neighbors[i]:
   if c[j]>=0 and j!=omit:a[c[j]]+=w
  return a
 for i in order:
  a=scores(i);c[i]=min(range(3),key=a.__getitem__)
 for cycle in range(16):
  changed=0
  for i in order if cycle%2==0 else reversed(order):
   a=scores(i);t=min(range(3),key=a.__getitem__)
   if a[t]+1e-8<a[c[i]]:c[i]=t;changed+=1
   for j,d,w in neighbors[i]:
    if j<=i or j in fixed or d>10:continue
    ai=scores(i,j);aj=scores(j,i)
    energy=lambda u,v:ai[u]+aj[v]+w*(u==v)
    val,u,v=min((energy(u,v),u,v) for u in range(3) for v in range(3))
    if val+1e-8<energy(c[i],c[j]):c[i]=u;c[j]=v;changed+=1
  if not changed:break
 # If a dense stand needs the same mesh twice, vary the branch axis and
 # crown envelope as a unit. Leaves, trunk and all LODs receive one profile.
 profile=[0 if i in fixed else -1 for i in range(N)]
 for i in sorted(movable,key=lambda i:(-sum(1 for j,d,w in neighbors[i] if c[i]==c[j] and d<=12),i)):
  a=[0.,.75,.8]
  for j,d,w in neighbors[i]:
   if c[i]==c[j] and profile[j]>=0 and d<=14:
    a[profile[j]]+=w
  profile[i]=min(range(3),key=a.__getitem__)
 # Rotate repeated branch planes away from parallel. Do not rotate
 # protected specimens, move a root or change an instance's overall size.
 for i in order:
  peers=[(j,d) for j,d,w in neighbors[i] if c[i]==c[j] and d<=15]
  def cost(r):
   return sum((16.-d)*max(0.,1.40-abs(math.remainder(yaw[j]-r,math.tau)))**2 for j,d in peers)+.06*abs(math.remainder(r-yaw[i],math.tau))
  if peers and cost(yaw[i])>.08:
   yaw[i]=min([yaw[i]]+[round(math.tau*j/24,4) for j in range(24)],key=cost)
 return [[*xy[i],c[i],yaw[i],profile[i]] for i in range(n) if c[i]!=old[i] or profile[i]!=0 or yaw[i]!=trees[i][4]]
def bake(path):
 data=json.loads((path/'ledger.json').read_text())
 result=solve(data)
 (path/'silhouettes.json').write_text(json.dumps(result,separators=(',',':'))+'\n')
 print('Tree overrides',len(result),'crown profiles',dict(Counter(r[4] for r in result)))
if __name__=='__main__':bake(Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]/'patch/art/d/site')
