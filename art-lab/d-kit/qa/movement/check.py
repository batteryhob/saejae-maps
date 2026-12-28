"""Audit 12 independent short player action replays. No pixel comparisons."""
from pathlib import Path
import collections,csv,hashlib,json,math,sys
out=Path(sys.argv[1])
modes=sys.argv[2:]
assert modes
samples=json.loads(Path(__file__).with_name('chosen.json').read_text())
seats=[r[0] for r in samples]
def load(k):
    root=out/'trials'/k
    txt=(root/'walk.log').read_text()
    assert 'ERROR:' not in txt
    if k!='raw':assert 'D FIELD '+k in txt and 'D STYLE light / '+k in txt
    rows=(root/'trace.jsonl').read_bytes()
    split=collections.defaultdict(list)
    for line in rows.splitlines():
        p=json.loads(line)
        split[p['site']].append(p)
    assert list(split)==seats
    json_hashes={}
    binary={}
    for name in seats:
        sec=split[name]
        assert [f['tick'] for f in sec]==list(range(-82,121))
        phase=[f for f in sec if f['tick']>0]
        assert sum('move_forward' in f['inputs'] for f in phase)>=26
        assert sum('move_back' in f['inputs'] for f in phase)>=26
        assert sum('look_left' in f['inputs'] for f in phase)==12
        assert sum('look_right' in f['inputs'] for f in phase)==12
        assert all(f['hud']['visible'] for f in sec)
        json_hashes[name]=hashlib.sha256(json.dumps(sec,separators=(',',':'),sort_keys=True).encode()).hexdigest()
    for line in txt.splitlines():
        if line.startswith("SECTION "):
            _,name,g,b=line.split()
            binary[name]=b
    assert list(binary)==seats
    b=[line.split()[-1] for line in txt.splitlines() if line.startswith('BINARY ')]
    assert len(b)==1
    return split,dict(sha256=hashlib.sha256(rows).hexdigest(),binary_sha256=b[0],sections=binary,canonical_json=json_hashes)

reference,raw=load('raw')
hashes={'raw':raw}
diff=collections.defaultdict(dict)
for m in modes:
    groups,stats=load(m)
    hashes[m]=stats
    for name in seats:
        for i,(before,after) in enumerate(zip(reference[name],groups[name])):
            if before!=after:
                diff[m][name]=[i-82,[k for k in before if before[k]!=after[k]]]
                break
        if name not in diff[m] and raw['sections'][name]!=stats['sections'][name]:
            diff[m][name]=[-999,['binary camera or stage snapshot']]
    if raw!=stats and not diff[m]:diff[m]['unclassified']=True
with (out/'starts.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['site','player_x','player_y','player_z','camera_x','camera_y','camera_z','pitch_degrees','yaw_degrees','roll_degrees','fov_degrees','grounded','state'])
    for name in seats:
        p=reference[name][82]
        assert p['tick']==0
        w.writerow([name,*p['player']['pos'],*p['camera']['pos'],*p['camera']['degrees'],p['camera']['fov'],p['on_floor'],p['player']['state']])
# Capture runner's VIEW uses Godot Vector3 strings (rounded at print time).
snapshots=json.loads(Path(__file__).with_name('expected_views.json').read_text())
assert [r['row'] for r in snapshots['views']]==samples
with (out/'camera_match.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['site','player_max_axis_error_m','camera_max_axis_error_m','rotation_max_axis_error_deg','state','floor'])
    for row in snapshots['views']:
        name=row['row'][0]
        p=reference[name][82]
        assert row['state']==p['player']['state'] and row['floor']==p['on_floor']
        diffs=[]
        for key,target in [('player',p['player']['pos']),('cam',p['camera']['pos']),('rot',p['camera']['degrees'])]:
            values=[float(s) for s in row[key].strip('()').split(',')]
            assert len(values)==3
            diffs.append(max(abs(x-y) for x,y in zip(values,target)))
        assert max(diffs)<=.0001,(name,diffs)
        w.writerow([name,*(f'{v:.8f}' for v in diffs),row['state'],row['floor']])

fields='site movement_ticks floor_ticks on_wall_ticks attached_ticks wall_mesh_ticks hud_visible_ticks path_m max_distance_m start_x start_y start_z end_x end_y end_z min_y max_y max_slope_deg poses_hash'.split()+modes
results=[]
for name,rows in reference.items():
    phase=[x for x in rows if x['tick']>0]
    pos=[x['player']['pos'] for x in rows if x['tick']>=0]
    init=pos[0]
    arc=sum(math.dist(a,b) for a,b in zip(pos,pos[1:]))
    offset=max(math.dist(a,init) for a in pos)
    y=[p[1] for p in pos]
    result=[name,len(phase),sum(x['on_floor'] for x in phase),sum(x['on_wall'] for x in phase),
      sum(bool(x['player']['wall']) for x in phase),sum(any(c['path'].startswith("Pieces/d_w") for c in x['slides']) for x in phase),
      sum(x['hud']['visible'] for x in phase)]
    result.extend(round(float(v),5) for v in [arc,offset,*init,*pos[-1],min(y),max(y),max(x['player']['slope'] for x in phase)])
    result.append(raw['sections'][name])
    result.extend('DIFF' if name in diff[m] else 'MATCH' for m in modes)
    results.append(result)
    print(result[:9])
with (out/'sites.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(fields);w.writerows(results)
summary={'scene':'res://maps/d.tscn','hz':60,'viewports':[1280,720],'sites':seats,'per_map':{'warmup_not_recorded':235,'setup_recorded':996,'action_recorded':1440,'floor_action':sum(x[2] for x in results),'on_wall_action':sum(x[3] for x in results),'climb_action':sum(x[4] for x in results),'wall_body_action':sum(x[5] for x in results),'hud_action':sum(x[6] for x in results)},'matches':all(v==raw for v in hashes.values()),'differences':dict(diff),'runs':hashes}
(out/'result.json').write_text(json.dumps(summary,indent=2,ensure_ascii=False)+'\n')
print(summary['per_map'],summary['matches'],raw['sha256'])
raise SystemExit(0 if summary['matches'] else 2)
