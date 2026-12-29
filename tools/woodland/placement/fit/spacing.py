from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree
import json,csv,re,sys,struct
DIMS={}
for row in Path('../dims.log').read_text().splitlines():
 if '[' in row:
  DIMS[row.split()[0]]=np.array(re.findall(r'\d+\.\d+',row),float).reshape(-1,2).max(0)
def ids(x,z):return struct.pack('<ff',float(x),float(z))
for m in sys.argv[1:] or 'abcdef':
 rows=list(csv.DictReader(open(m+'.csv')))
 by={ids(r['src_x'],r['src_z']):i for i,r in enumerate(rows)}
 key=np.array([r['key'].split('_')[0]+r['key'][-1] for r in rows])
 height=np.array([DIMS.get(k,(3,10))[1]*float(r['height']) for r,k in zip(rows,key)])
 moved=set()
 p=np.array([(r['orig_x'],r['orig_z']) for r in rows],np.float32).astype(float)
 old=p.copy()
 for x,z,dx,dy,dz in json.load(open(f'../game/art/shared/groves/{m}.json')):
  i=by[ids(x,z)]
  p[i]=np.array([dx,dz],np.float32)
  moved.add(i)
 tree=cKDTree(p)
 closest=tree.query(p[list(moved)],2)[0][:,1]
 issues=[]
 for i in sorted(moved):
  for j in tree.query_ball_point(p[i],5.4):
   if i==j:continue
   near=key[i]==key[j]
   small=min(height[i],height[j])<4
   lim=1.78 if small else ((4.35 if m=='d' else 5.4) if near else (1.93 if m=='d' else 2.45))
   diff=np.linalg.norm(p[i]-p[j])
   if diff < lim-1e-5:
    issues.append((diff,lim,key[i],key[j],i,j,*(round(float(x),2) for x in [*old[i],*p[i],*p[j]])))
 print(m,len(moved),'moves, min',round(closest.min(),3),'m,',len(issues),'spacing outliers')
 for r in sorted(issues)[:8]:print(' ',r)

 if issues:raise SystemExit(1)
