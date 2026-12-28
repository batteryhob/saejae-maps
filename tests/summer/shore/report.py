"""Summarise the side-edge stream by uninterrupted arc length, keeping all raw cases."""
import math,json,sys
from itertools import groupby
from pathlib import Path
out=Path(sys.argv[1])
def read(p):return json.loads(p.read_bytes())
def at_wall(walls,p):
    scores=[]
    x,z=p
    for name,points in walls.items():
        for a,b in zip(points,points[1:]):
            dx=b[0]-a[0];dz=b[1]-a[1]
            t=max(0,min(1,((x-a[0])*dx+(z-a[1])*dz)/(dx*dx+dz*dz)))
            d=math.hypot(a[0]+t*dx-x,a[1]+t*dz-z)
            scores.append([d,name])
    return min(scores)
def reason(p):
    far=p["outer"][0]
    if far["water"].get("wet"):
        return "fall footprint" if far["water"].get("kind")=="fall" else "wet overlap"
    if far['min']<=0: return "crest intervenes"
    if p['in'].get('kind')=="fall" or p['near'].get('kind')=="fall":return "fall edge"
    if not p['in'].get('wet'):return 'no wet start'
    if p['in'].get('reach')!=p['reach']:return 'different upstream'
    return 'open'
def extent(a):
    return max([b["m"] for b in a['outer'] if not b['water'].get('wet') and b['min']>0]+[0])
def pieces(rows):
    for ind,group in groupby(enumerate(rows),key=lambda p:(p[1]['reach'],p[1]['bank'],p[1]['i']-p[0],reason(p[1]))):
        yield ind[-1],[r for _,r in group]
def span(seg,meta,why):
    name=seg[0]['reach']
    p=max(seg,key=lambda p:p["gap5"])
    pos=p['x'],p['z']
    wall_dist,wall=at_wall(meta["walls"],pos)
    out={"id":name,"bank":p["bank"],"label":why,"edge_m":sum(r['m']for r in seg),"run":[seg[0]['run'],seg[-1]['run']],
         "from":[seg[0]['x'],seg[0]['z']],"to":[seg[-1]['x'],seg[-1]['z']],
         "worst_xz":pos,"gap_at_bank":p['edge_gap'],"max_gap_5cm":p["gap5"],"gap_30cm":p["outer"][0]["gap"],
         "nearest_wall":wall,"wall_dist":wall_dist,"normal_dist_to_dry_max":max(map(extent,seg)),"reach_end_m":meta["reaches"][name]["last_run"]-p["run"],
         "normal_m_at_worst":extent(p),"floor_ids":sorted(set(b['floor'] for s in seg for b in s['outer'] if b['floor'])),
         "from_fall":next((fid for fid,f in meta["falls"].items() if f["from"]==name),None),
         "sample_count":len(seg),"wet_inside_floor":p['in'].get('kind'),"wet_5cm":p['near'].get('wet')}
    if out["from_fall"]:
        f=meta["falls"][out["from_fall"]]
        out["fall_top_dist"]=math.hypot(pos[0]-f['top'][0],pos[1]-f['top'][2])
        out["fall_half_width"]=f["width"]*.5
    return out
result={}
for m in "ghi":
    if not (out/(m+".json")).is_file():continue
    meta=read(out/(m+".json"))
    rows=[json.loads(line) for line in (out/(m+"-edge.jsonl")).read_text().splitlines()]
    result[m]={}
    for name,reach in meta['reaches'].items():
        samples=[p for p in rows if p["reach"]==name]
        spans=[span(seg,meta,reason)for reason,seg in pieces(samples)]
        sums={key:sum(s["edge_m"] for s in spans if s['label']==key)for key in sorted({s['label']for s in spans})}
        result[m][name]={"rows":reach['count'],"samples":sum(s["samples"]for s in reach['sides'].values()),
                         "length_m":sum(s["length"]for s in reach['sides'].values()),
                         "covered_at_5cm_m":sum(s["overlap"]for s in reach['sides'].values()),
                         "raw_m":sum(s["candidates"]for s in reach['sides'].values()),
                         "by_kind":sums,"spans":spans}
        print(name,len(samples),'raw',round(result[m][name]['raw_m'],2),'m',{k:round(v,3)for k,v in sums.items()})
        for s in sorted(spans,key=lambda s:-s["edge_m"]):
            if s['label']=='open' or s["max_gap_5cm"]>.12 or s["edge_m"]>.40:
                print(" %s %-15s L%.2f r%.1f-%.1f gap %+.2f/%+.2f/%+.2f at %.2f %.2f open %.2f wall %.1f end %.1f"%(s["bank"],s['label'],s["edge_m"],*s['run'],s["gap_at_bank"],s["max_gap_5cm"],s["gap_30cm"],*s['worst_xz'],s["normal_dist_to_dry_max"],s["wall_dist"],s["reach_end_m"]),s['floor_ids'])
(out/"summary.json").write_text(json.dumps(result,indent=2)+'\n')
