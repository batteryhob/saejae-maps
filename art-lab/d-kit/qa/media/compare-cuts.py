"""Reconcile D's first take with its new motion review. No image processing."""
import csv, sys, ast
from pathlib import Path
src=Path(sys.argv[1])
dst=Path(sys.argv[2])
def read(src,season,cut):
    with (src/(season+'-log.csv')).open(encoding='utf-8-sig') as f:
        return [r for r in csv.DictReader(f) if r['cut']==cut]
with (dst/'review-poses.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['season','cut','frame','tick','actor_axis_diff_m','camera_axis_diff_m','rotation_axis_diff_deg'])
    for season,cut in [('spring','verge'),('summer','creek'),('autumn','high'),('winter','snow')]:
        a=read(src,season,cut)
        b=read(dst,season,cut)
        assert len(a)==len(b)==100
        seen=[]
        for i,(x,y) in enumerate(zip(a,b)):
            for k in ('cut','dt','frame','state','floor','tick'):
                assert x[k]==y[k],(k,x,y)
            assert int(x['frame'])==i and int(x['tick'])==(i+1)*3 and x['floor']=='True'
            delta=[]
            for field in ('player','cam','rot'):
                u,v=ast.literal_eval(x[field]),ast.literal_eval(y[field])
                assert len(u)==len(v)==3
                delta.append(max(abs(m-n) for m,n in zip(u,v)))
            seen.append(delta)
            w.writerow([season,cut,i,x['tick'],*(f'{e:.9f}' for e in delta)])
        print(season,cut,'max/axis',*[round(max(v),9) for v in zip(*seen)])
