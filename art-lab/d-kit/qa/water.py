"""Connected colour masks only. Pixel spacing 0.5 m, centre sampling."""
from pathlib import Path
import numpy as np,json,csv,sys
from scipy import ndimage as ndi
base=Path(sys.argv[1])
dest=Path(sys.argv[2])
mask=np.fromfile(base/'site.bin','u1').reshape(1452,948,4)
wet=mask[:,:,1]>=128
xx=np.loadtxt(base/'west.csv',delimiter=',',skiprows=1)
rr=xx[:,:2]
dist=np.sqrt((np.diff(rr,axis=0)**2).sum(axis=1))
dy=np.diff(xx[:,3])
coverage=wet[((rr[:,1]+432)*2).astype(int),((rr[:,0]+240)*2).astype(int)]
data={'four_neighbors':ndi.label(wet)[1],'eight_neighbors':ndi.label(wet,np.ones((3,3)))[1],
 'cells':int(wet.sum()),'pixel_spacing_m':.5,'width_min_m':round(2*xx[:,2].min(),3),
 'width_max_m':round(2*xx[:,2].max(),3),'added_centerline_m':round(dist.sum(),3),
 'samples':len(xx),'samples_inside':int(coverage.sum()),'height_loss_m':round(xx[0,3]-xx[-1,3],3),
 'positive_steps_1cm':int((dy>.01).sum()),'positive_steps_any':int((dy>0).sum()),
 'total_ascent_m':round(dy.clip(0).sum(),3),'local_rebound_m':round(np.max(xx[:,3]-np.minimum.accumulate(xx[:,3])),3)}
assert data['eight_neighbors']==1 and coverage.all()
print(json.dumps(data,indent=2))
(dest/'water.json').write_text(json.dumps(data,indent=2))
