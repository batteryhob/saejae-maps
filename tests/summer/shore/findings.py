"""One-cell followups + script and motion overlap references. Read the raw file for all candidates."""
import hashlib,json,math,sys
from pathlib import Path
out=Path(sys.argv[1])
def read(p):return json.loads(Path(p).read_text())
D=read(out/'summary.json')
if len(sys.argv)>2:
    runs=read(sys.argv[2])
    for key,h in runs["source_sha256"].items():
        assert hashlib.sha256(Path(key).read_bytes()).hexdigest()==h
    banks={}
    for mode in ("pad","motor"):
        for key,z in runs[mode]["fords"].items():
            ends=[]
            for e in z['crossings']:
                for p in (e['dry_in'],e['dry_out']):
                    ends.append(dict(leg=e.get('plan',e.get('trial')),pos=p['pos'],tick=p['tick'],floor=p.get('floor',p.get('trial_path')),shore_m=p['shore_m'],below_nearest=p['surface_m']-p['bed_m'],side="left" if p["side_m"]>0 else "right",run=p["run_m"],reach=p["reach"]))
            banks.setdefault(key,{})[mode]=max(ends,key=lambda e:e['below_nearest']) if ends else {}
    (out/'bank-matches.json').write_text(json.dumps(banks,indent=2))
    print("Largest dry-reference differences in pad traces",[(key,round(b["pad"]["below_nearest"],3))for key,b in sorted(banks.items(),key=lambda kv:-kv[1]["pad"]["below_nearest"])])
totals={}
idx=[]
for m in "ghi":
    meta=read(out/(m+".json"))
    totals[m]=dict()
    for key,reach in D[m].items():
        row={k:round(reach[k],4) for k in ('length_m','covered_at_5cm_m','raw_m','samples')}
        row.update({name:round(length,4)for name,length in sorted(reach['by_kind'].items())})
        totals[m][key]=row
    print(m,"samples",sum(s["samples"] for s in D[m].values()),"length",round(sum(s["length_m"] for s in D[m].values()),1),"raw",round(sum(s["raw_m"] for s in D[m].values()),1))
    path=out/(m+"-profiles.json")
    if not path.exists():continue
    for q in read(path):
        span=q['profile']
        outer=span[7:32]
        barriers=[h for h in q['wall'] if h["dist"]<=1.5]
        length=0
        for p in span[7:]:
            if p.get('wet') or p['gap']<=0:break
            length=p['at']
        cls="dry open"
        if barriers:cls="wall"
        elif not all(p['gap']>0 for p in span[1:32]):cls="ridge"
        elif any(p.get('wet') for p in outer):cls="overlap"
        if q["initial_kind"]=="plunge":group="plunge"
        elif q["initial_kind"]=="ford":group="ford"
        elif any(f["from"]==q["reach"]and meta["reaches"][q["reach"]]["last_run"]-q["run"]<f["width"]for f in meta["falls"].values()):group="lip proximity"
        else:group=q["initial_kind"]
        mini={k:q[k]for k in q if k not in ('profile',)}
        mini.update(kind=group,classification=cls,min_gap_inside_to_cell=min(p["gap"]for p in span[:32]),dry_through=length,closest_floor=sorted({p['floor'] for p in outer if p["floor"]}),gap30=span[7]["gap"],gap150=span[31]["gap"],inner=span[0].get('depth',0),gap3m=span[-1]['gap'])
        idx.append(mini)
        if cls=="dry open"and q["arc"]>=1.5:
            print("%s %-5s %-12s L%5.2f xz%7.2f%8.2f r%6.1f wet%.2f 5/30/150/300 %+.2f/%+.2f/%+.2f/%+.2f dot%+.2f"%(q["reach"],q["bank"],group,q['arc'],q['x'],q['z'],q['run'],mini["inner"],q["gap5"],mini["gap30"],mini["gap150"],mini["gap3m"],q["flow_dot_normal"]),mini["closest_floor"])
print("selected",len(idx),"groups",{k:sum(r["classification"]==k for r in idx) for k in {r['classification']for r in idx}})
(out/'index.json').write_text(json.dumps(idx,indent=2))
(out/'totals.json').write_text(json.dumps(totals,indent=2))
