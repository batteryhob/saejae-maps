from pathlib import Path
import numpy as np,sys,json
m=sys.argv[1]
w,h,x,z=map(int,json.loads(Path(m+'.info').read_text()))
out={'origin':np.array([x,z]),'step':np.float32(1.)}
with open(m+'.land','rb') as f:
 for k,dt in [('safe',bool),('y','<f4'),('slope','<f4'),('edge','<f4'),('loose',bool)]:
  v=np.fromfile(f,dtype=dt,count=w*h)
  if not len(v): continue
  out[k]=v.reshape(h,w)
assert np.isfinite(out['y']).all()
with open(m+'.tmp','wb') as f:np.savez(f,**out)
Path(m+'.tmp').replace(m+'.npz')
print(m,w,h,out['safe'].sum(),out.get('loose',np.array([])).sum())
