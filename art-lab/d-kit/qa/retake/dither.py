"""Measure fine bands on near occluding bough at t=12s vs the dither function in clear.gdshaderinc."""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
import json
root=Path(__file__).resolve().parents[1]
def compare(im):
 # Coordinates in the top-left system of the stored screenshots.
 y,x=np.indices((720,1280),dtype='f')
 def grid(yy):
  v=(x*.06711056+yy*.00583715)%1
  return (v*52.9829)%1
 a=im[:,:,0].astype('f')-im[:,:,1]
 a-=gaussian_filter(a,2.0)
 def r(p,q):
  p=p.astype('d').flatten()
  q=q.astype('d').flatten()
  p-=p.mean();q-=q.mean()
  return float((p*q).sum()/np.sqrt((p*p).sum()*(q*q).sum()))
 result={}
 # Right-hand branch, clear ground, open foliage.
 for title,box in [('limb',[692,449,800,540]),('trail',[303,417,474,496]),('canopy',[642,92,755,182])]:
  x1,y1,x2,y2=box
  sub=np.s_[y1:y2,x1:x2]
  result[title]={'bounds':box,'uv':r(a[sub],grid(y)[sub]),'flip':r(a[sub],grid(719-y)[sub])}
 return result
