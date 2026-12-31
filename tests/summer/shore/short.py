"""Flat table for the handoff. Preserve edge cases outside the lateral subset."""
from collections import Counter
import csv,json,sys
from pathlib import Path
out=Path(sys.argv[1])
rows=json.loads((out/'index.json').read_text())
for r in rows:
    if r['classification']!='dry open':
        r['group']=r['classification']
    elif r['reach']=='i_s4':
        r['group']='control'
    elif r['kind'] in ('lip proximity','plunge'):
        r['group']=r['kind']
    elif r['flow_dot_normal']**2>=.5:
        r['group']='longitudinal'
    else:
        r['group']='lateral'
    r['run_start_m'],r['run_end_m']=r['span']
    r['mapped_floor']='/'.join(r['closest_floor'])
    r['wall_hits']=len(r['wall'])
cols=['group','reach','bank','run_start_m','run_end_m','arc','run','x','z','up','inner','gap5','gap30','gap150','dry_through','flow_dot_normal','wall_hits','mapped_floor','initial_kind']
with (out/'coast.csv').open('w',newline='')as f:
    w=csv.writer(f,lineterminator='\n')
    w.writerow(cols)
    for r in sorted(rows,key=lambda a:(a["group"]!="lateral",a["group"],a["reach"],-a["arc"])):
        w.writerow([round(r[k],4)if type(r[k])is float else r[k] for k in cols])
print('Profiles',Counter(r["group"] for r in rows))
print('Lateral reaches',Counter(r['reach']for r in rows if r["group"]=="lateral"))
