"""Measure four GPU states, within one game tick. Exclude HUD at upper right for stats."""
import csv,sys,json,hashlib
from pathlib import Path
from PIL import Image
import numpy as np
base=Path(sys.argv[1])
seasons=sys.argv[2:]
expect=[row[0] for row in json.loads(Path(__file__).with_name('mountain.json').read_text())]
modes=['off','surface','palette','all']
summary=[]
proof=[]
def patch(a):
    mask=np.full(a.shape[:2],True)
    mask[:242,1035:]=False
    mask[0:22]=False
    mask[670:]=False
    return a[mask]
for season in seasons:
    pages={}
    for line in (base/(season+'.log')).read_text().splitlines():
        if not line.startswith('VARIANT '):continue
        row=json.loads(line[8:]);key=row['row'][0]
        name=row.pop('mode')
        assert row['state']=='ground' and row['floor']
        pages.setdefault(key,{})[name]=row
    assert list(pages)==expect
    for key,states in pages.items():
        assert list(states)==modes
        start=states['off']
        stack=[]
        for k,r in states.items():
            assert r==start,(key,r,start)
            pic=base/season/(key+'-'+k+'.png')
            a=np.array(Image.open(pic).convert('RGB')).astype('f')
            assert a.shape==(720,1280,3)
            proof.append([season,key,k,r['tick'],r['player'],r['cam'],hashlib.sha256(pic.read_bytes()).hexdigest()])
            stack.append(patch(a))
        for k,a in zip(modes,stack):
            delta=np.max(np.abs(a-stack[0]),axis=-1)
            y=a@np.array([.213,.715,.072])
            sat=100*(a.max(axis=-1)-a.min(axis=-1))/a.max(axis=-1).clip(1,None)
            summary.append([season,key,k,round(float(np.mean(delta>9)*100),2),round(float(np.median(sat)),2),round(float(np.std(y)),2),round(float(np.mean(a.min(axis=-1)>=250)*100),3)])
        assert np.mean(np.abs(stack[3]-stack[0]))>1.0,(season,key)
for name,rows,labels in [('states',proof,'season location layer tick actor camera sha256'),('summary',summary,'season location layer delta_at_least10_pct hsv_median_pct luma_std white250_pct')]:
    with (base/(name+'.csv')).open('w',newline='') as f:
        w=csv.writer(f);w.writerow(labels.split());w.writerows(rows)
print('verified',len(proof),'frames for',seasons)
