"""Measure fixed image regions in the D-map frames, including background."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image
from visible import lab

root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).parent
print("version,first_tick,region,mean_delta_L,mean_abs_delta_L,bright_delta_pp")
for key in ('before','after'):
    for a,b in [(14,15),(92,93)]:
        frames=[]
        for tick in (a,b):
            with Image.open(root/('map-'+key)/f'grove-{tick:03d}.png') as capture:
                assert capture.size==(640,360)
                frames.append(np.asarray(capture)[:,:,:3])
        for tree,x,y,x2,y2 in [('pine',241,20,322,109),('birch',327,63,377,150)]:
            p,q=[lab(img[y:y2,x:x2])[:,:,0] for img in frames]
            print(key,a,tree,round(np.mean(q-p),2),round(np.abs(q-p).mean(),2),
                  round(((q>=75).mean()-(p>=75).mean())*100,2),sep=',')
