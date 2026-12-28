import numpy as np, json, csv,collections
from pathlib import Path
from scipy.spatial import cKDTree
out=Path('out')
grid=np.fromfile('design/field/site.bin',dtype='u1').reshape(1452,948,4)/255.
data=json.load(open('patch/art/d/site/ledger.json'))
modes=collections.Counter()
stat=collections.defaultdict(list)
variants=collections.defaultdict(collections.Counter)
trees=[];stones=[]
for tile,parts in data.items():
 for k,x,z,s,angle,v in parts:
  r,g,light,a=grid[int((z+432)*2),int((x+240)*2)]
  bank=(.5-g)*20
  modes[k]+=1
  stat[k].append([s,bank,light,(1-r)*4.5])
  variants[k][v]+=1
  point=[x,z]
  if k in ['stream','slab','shard','gravel','talus','bedrock','tor']:stones.append(point)
  else:trees.append(point)
mins=cKDTree(trees).query(trees,2)[0][:,1]
print(len(trees),len(stones),'tree spacing m',np.percentile(mins,[0,50,100]))
with open(out/'ledger-audit.csv','w',encoding='utf-8-sig',newline='') as f:
 w=csv.writer(f)
 w.writerow('family roots v0 v1 v2 min_scale median_scale max_scale bank_3.5m bank_9.5m min_path_clamped_4.5m'.split())
 for k in sorted(modes):
  s,b,l,p=np.array(stat[k]).T
  w.writerow([k,modes[k]]+[variants[k][i] for i in [0,1,2]]+[round(x,3) for x in [s.min(),np.median(s),s.max(),(b<=3.5).sum(),(b<=9.5).sum(),p.min()]])
