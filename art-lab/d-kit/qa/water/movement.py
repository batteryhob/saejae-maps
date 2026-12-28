"""Frame-to-frame movement proxy, same pixel rectangles and fixed camera."""
from PIL import Image
import numpy as np
from pathlib import Path
import csv
root=Path(__file__).resolve().parent
sample={}
for view in ['before','after']:
    frames=np.array([np.asarray(Image.open(root/f'{view}{i}.png').convert('RGB'),dtype=float) for i in range(4)])
    assert frames.shape==(4,378,672,3)
    sample[view]=frames
with (root/'motion.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['test','box','pair_0_1','pair_1_2','pair_2_3','mean_abs_rgb_8bit'])
    for key,v in sample.items():
        for label,region in [('water',v[:,100:270,240:430]),('bank',v[:,40:110,22:112])]:
            signal=np.abs(np.diff(region,axis=0)).mean(axis=(1,2,3))
            w.writerow([key,label,*signal,signal.mean()])
    err=np.abs(sample['before']-sample['after'])
    print('same-time bank MAE',err[:,40:110,22:112].mean())
