"""Measure terrain beneath D's *painted* stream centre lines, in metres.
Rerun after design/build.sh. Samples of the height field, not water simulation.
"""
from pathlib import Path
import csv, sys, json, os
os.environ['OPENBLAS_NUM_THREADS']='1'
import numpy as np
from scipy import ndimage as ndi

base,out=map(Path,sys.argv[1:3])
info=json.loads((base/'routes.json').read_text())
y=np.fromfile(base/'terrain.bin','<f').reshape(info['size'][::-1])
X,Z=info['origin']
branch=np.loadtxt(base/'west.csv',delimiter=',',skiprows=1)
checks=[]
def profile(key,points,subsample=False):
 pts=np.array(points)
 # Include the 3rd coordinate (radius) to reproduce the same step count as river.link.
 if subsample:
  pts=np.vstack([np.linspace(u,v,max(3,int(np.linalg.norm(u-v)*6)),endpoint=False) for u,v in zip(pts,pts[1:])]+[pts[-1:]])
 q=pts[:,:2]
 h=ndi.map_coordinates(y, [(q[:,1]-Z)/info['cell'],(q[:,0]-X)/info['cell']],order=1,mode='nearest')
 rises=h-np.minimum.accumulate(h)
 r=rises.argmax()
 checks.append([key,len(h),np.linalg.norm(np.diff(q,axis=0),axis=1).sum(),h[0],h[-1],float(rises[r]),*(q[r] if rises[r] else [None,None])])
def smooth(a,b,s):
 t=np.clip((s-a)/(b-a),0,1);return t*t*(3-2*t)
for key,f in info['floors'].items():
 if f['kind']!='stream':continue
 a=np.array(f['rows'])
 q=a[:,[0,2]]
 if key=='d_f5':
  t=smooth(2,12,a[:,3]);q[:,0]+=4.96*(1.-t);q[:,1]+=2.16*(1.-t)
  q=q[a[:,3]<a[-1,3]-3.2]
 if key=='d_s2':q[:,0]+=1.93*smooth(231.,243.,q[:,1])
 profile(key,q)
profile('west_in',[[-49.,99.61,1.56],[-47.7,99.25,1.32],branch[0,:3]],True)
profile('west_branch',branch)
profile('west_join',[branch[-1,:3],[4.4,143.5,1.28],[5.3,143.8,1.56]],True)
profile('pool_out',[[-25.5,-137.3,6.65],[-22.1,-133.7,7.63],[-16.1,-130.2,6.36],[-11.8,-128,5.64],[-9,-123.3,4.35],[-5.5,-117.8,3.54],[-2,-109,2.4]],True)
profile('south_link',[[6,20,2.48],[10.95,25.9,1.52],[13.2,32,1.48],[14.5,39.4,1.95],[14,50,2.55]],True)
profile('south_out',[[3.93,246,1.12],[3.15,247.29,1.09],[2.65,248.2,.86],[2.3,249.63,.69],[2.0,250.3,.41]],True)
out.mkdir(parents=True,exist_ok=True)
with (out/'grades.csv').open('w',newline='') as fp:
 w=csv.writer(fp)
 w.writerow(['painted_line','samples','length_m','start_y','end_y','max_rise_above_previous_low_m','rise_x','rise_z'])
 for row in checks:w.writerow([round(float(x),6) if isinstance(x,(float,np.floating)) else x for x in row])
assert all(r[5]<=.0001 for r in checks if r[0].startswith('west_')), "Recheck the western confluences"
