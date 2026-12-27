import os,sys,json,numpy as np
from pathlib import Path
src=Path(sys.argv[1]).read_text().splitlines()
tris=np.array(json.loads(next(f[4:] for f in src if f.startswith('TRI ')))).reshape(-1,3,3)
g=np.array([json.loads(f.split(' ',2)[2]) for f in src if f.startswith('MAP ')])
u,v=np.meshgrid(np.arange(14,53)*.5,np.arange(-48,3)*.5)
gov=g.copy()
for tri in tris:
    a,b,c=tri
    dh=np.stack([b-a,c-a])
    if abs(np.linalg.det(dh[:,:2]))<1e-5: continue
    pts=np.stack([u-a[0],v-a[1]],axis=-1)@np.linalg.inv(dh[:,:2])
    s=(pts[:,:,0]>=0)&(pts[:,:,1]>=0)&(pts.sum(axis=-1)<=1)
    y=(pts@dh[:,2])+a[2]
    g[s]=np.maximum(g[s],y[s])
print('     ', ' '.join('%6.2f'%x for x in u[0,6:-5:2]))
for ys,y in zip(v[:,0],g):
 print('%5.2f'%ys,' '.join('      ' if x<117 else '%6.2f'%x for x in y[6:-5:2]))

