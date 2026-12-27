"""Measure coordinate differences between two 20 Hz creek cut logs."""
import csv, sys, ast
def rows(p):
    with open(p, encoding='utf-8-sig') as f:
        return [r for r in csv.DictReader(f) if r['cut']=='creek']
a,b = map(rows,sys.argv[1:3])
assert len(a)==len(b)==100
w=csv.writer(sys.stdout)
w.writerow(['frame','tick','actor_max_abs_m','camera_max_abs_m','rotation_max_abs_deg'])
for i,(x,y) in enumerate(zip(a,b)):
    assert int(x['frame'])==i
    for k in ('dt','frame','state','floor','tick'):
        assert x[k]==y[k],(k,x,y)
    assert x['state']=='ground' and x['floor']=='True'
    errors=[]
    for k in ('player','cam','rot'):
        u,v=ast.literal_eval(x[k]),ast.literal_eval(y[k])
        assert len(u)==len(v)==3
        errors.append(max(abs(m-n) for m,n in zip(u,v)))
    w.writerow([i,x['tick'],*(f'{e:.9f}' for e in errors)])
