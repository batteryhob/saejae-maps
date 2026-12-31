"""Measure unchanged input traces. No writes to the Godot source or save files."""
import gzip
import json
from itertools import product
from math import dist, floor, hypot
import re

# Compare the same physical points, not a %, node index, or the end of an edited plan.
# These are authored route points from the 913a81f replay target (see README).
ANCHORS = {
    'a':((-48,-7.5,-14.5),(107,64.2,-180)),
    'b':((-4,-12,-92),(111,60.5,-369)),
    'c':((30,19,-153),(28,120.1,-472)),
    'd':((8,14.6,142),(6,123.2,-177)),
    'e':((10,33.6,134),(-18,178.65,-200)),
    'f':((0,30,-138),(-64,162,-337)),
}
PIVOTS = dict(zip("abcdef", ("a-low","b-valley","c-center","d-main","e-main","f-main")))
SIDE_REFS = {
    "b-stone-pad": "b-stone-valley",
    "c-west-fox":"c-west",
    "c-east-fox":"c-east",
    "d-loot":"d-streams",
    "f-turn":"f-walk",
    "f-drop":"f-walk",
    "f-regain":"f-walk",
}
# Point tolerances only control whether a same-endpoint comparison is supportable.
# Never infer a level-design verdict from these tolerances.
ANCHOR_RADIUS_M = 3.0
CELL_M = 1.5
OFFSETS = [v for v in product(range(-4,5),repeat=3) if sum(a*a for a in v)<=16]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def lines(path):
    with (path.open('rb') if path.exists() else gzip.open(str(path)+'.gz','rb')) as stream:
        for record in stream:
            yield json.loads(record)


def arenas(game):
    # Same grammar as tests/reaudit/arenas.py, with a second independent count of authored IDs.
    geometry = {}
    for key in "abcdef":
        data = (game/'maps'/f'{key}_data.gd').read_text()
        ids = re.findall(r'"id":\s*"('+key+r'_a\d+)"',data)
        pattern = (r'"id":\s*"(' + key + r'_a\d+)"[^{}]*?"floor":\s*"([^"]+)"[^{}]*?'
                   r'"center":\s*Vector3\(([^)]+)\),\s*"clear":\s*([0-9.]+)')
        parsed = re.findall(pattern,data)
        require(ids and len(ids)==len(set(ids)) and ids==[k for k,*_ in parsed],
                key+' arena inventory changed: inspect current map data grammar')
        geometry[key] = {k:dict(floor=f, center=list(map(float,p.split(','))),radius=float(r))
                         for k,f,p,r in parsed}
    return geometry


def segment(rows, start, end):
    a,b = rows[start],rows[end]
    return dict(first_tick=a['tick'], last_tick=b['tick'],
                from_floor=a['floor'],to_floor=b['floor'],
                start_pos=[round(v,3) for v in a['pos']],end_pos=[round(v,3) for v in b['pos']],
                metres=round(b['m']-a['m'],2), distance_xz=round(b['xz']-a['xz'],2),
                net_rise=round(b['pos'][1]-a['pos'][1],2), seconds=round((b['tick']-a['tick'])/60,2),
                climbed_ticks=b['climb']-a['climb'], run_ticks=b['running']-a['running'],
                still_ticks=b['still']-a['still'])


def nearest(rows, pos, start=0, end=None):
    if end is None:
        end=len(rows)-1
    gap,idx = min(((dist(rows[i]['pos'],pos),i) for i in range(start,end+1)
                  if rows[i]['ground']), default=(float('inf'),None))
    require(idx is not None, f'No grounded sample between {start} and {end}')
    return gap,idx


def trace_case(name, folder, phase):
    key=name[0]
    rows=[]
    carry=[]
    focus={}
    actions={}
    m=xz=0.0
    climb=running=still=0
    crew=[]
    airborne=None
    for f in lines(folder/'frames.jsonl'):
        if 'pos' not in f:
            continue
        require(f['map']==key and not f['paused'],'map switch/pause during single-map test')
        p=f['pos']
        if rows:
            old=rows[-1]
            require(f['tick']==old['tick']+1,'gap in positioned frames')
            gap=dist(old['pos'],p)
            m+=gap
            xz+=hypot(old['pos'][0]-p[0],old['pos'][2]-p[2])
            still+=gap<.001
        grounded=f['on_floor'] and f['state']=='ground'
        climb+=f['state']=='climb'
        running+=f['hold'].get('run',0)>0
        if f['carried'] and grounded and f['floor'] and (not carry or carry[-1]!=f['floor']):
            carry.append(f['floor'])
        if f['focus']:
            obs=focus.setdefault(f['focus'],dict(first_tick=f['tick'],first_m=round(m,2),ticks=0))
            obs.update(last_tick=f['tick'],ticks=obs['ticks']+1)
        if f['step'] not in actions:
            actions[f['step']]=len(rows)
        if rows and not f['on_floor'] and f['state']!='climb':
            if airborne is None and rows[-1]['ground']:
                airborne=len(rows)-1
        elif airborne is not None:
            if grounded and rows[airborne]['pos'][1]-p[1]>.5:
                crew.append((airborne,len(rows)))
            airborne=None
        rows.append(dict(tick=f['tick'],pos=p,m=m,xz=xz,ground=grounded,step=f['step'],floor=f['floor'],
                         climb=climb,running=running,still=still,carried=f['carried']))
    require(abs(m-phase['metres'])<=.012, 'frame/review mileage mismatch')
    info=dict(focus=focus, carried_floors=carry, full=segment(rows,0,len(rows)-1),
              drops=[segment(rows,i,j) for i,j in crew])
    first,merge=ANCHORS[key]
    # F regain traverses the pass a second time. Compare only the first ascent.
    cutoff=actions[25]-1 if name in ('f-turn','f-regain','f-drop') else len(rows)-1
    # D's southern tributary crosses the same ford twice, as can routes in later revisions.
    # Limit the fork to the first visit, never silently take a closer return sample.
    entry=next((k for k in range(cutoff+1) if rows[k]['ground']
                and dist(rows[k]['pos'],first)<=ANCHOR_RADIUS_M),None)
    stop=cutoff
    if entry is not None:
        stop=next((k for k in range(entry+1,cutoff+1) if dist(rows[k]['pos'],first)>ANCHOR_RADIUS_M),cutoff)
    df,i=nearest(rows,first,end=stop)
    dm,j=nearest(rows,merge,start=i,end=cutoff)
    info.update(fork_gap_m=round(df,3),merge_gap_m=round(dm,3), to_fork=segment(rows,0,i),
                choice=segment(rows,i,j), after_merge=segment(rows,j,len(rows)-1),
                matched=df<=ANCHOR_RADIUS_M and dm<=ANCHOR_RADIUS_M and i<j)
    if name.startswith('b-stone'):
        held=[k for k,r in enumerate(rows) if r['carried']=='b_stone2']
        require(held and held[-1]-held[0]+1==len(held),'second stone not carried continuously')
        info['second_stone']=segment(rows,held[0],held[-1])
        if name=='b-stone-pad':
            seq=iter(carry)
            require(all(mark in seq for mark in ['b_p10','b_f4','b_p5']),
                    'return from the second stone missed b_p10→b_f4→b_p5')
    if key=='d' and name!='d-walk':
        # The two sides reach different spots on the same courtyard, so split at pad entry/exit.
        pad=[k for k,r in enumerate(rows) if r['ground'] and r['floor']=='d_p1']
        if name=='d-loot':
            gap,back=nearest(rows,first,start=actions[6],end=actions[7]-1)
            info['south_spur']=segment(rows,i,back)
            info['south_spur']['back_gap_m']=round(gap,3)
            info['matched'] &= gap<=ANCHOR_RADIUS_M
        if pad:
            _,north=nearest(rows,(-2,38.8,-60),start=pad[-1])
            info['south_to_pad']=segment(rows,i,pad[0])
            info['pad_to_north']=segment(rows,pad[-1],north)
            info['north_gap_m']=round(dist(rows[north]['pos'],(-2,38.8,-60)),3)
        else:
            info['matched']=False
    if name in ('f-turn','f-regain','f-drop'):
        marker=(-180,126.8,-288)
        gap,left=nearest(rows,marker,start=actions[20],end=actions[22]-1)
        if name=='f-drop':
            marker=(-47,2,89)
        gap2,back=nearest(rows,marker,start=actions[29])
        info['excursion']=segment(rows,left,back)
        info['after_fruit']=segment(rows,actions[29],back)
        info['excursion'].update(return_to='EF' if name=='f-drop' else 'arena',
                                 start_gap=round(gap,3),end_gap=round(gap2,3))
        info['matched'] &= max(gap,gap2)<=ANCHOR_RADIUS_M and back>actions[29]
        if name!='f-turn':
            require(any(a>=actions[29] for a,b in crew),'no measured drop on the gully exit')
        if name=='f-regain':
            info['second_ascent']=segment(rows,actions[32],back)
    return info,quantize(rows,i,j)


def quantize(rows,a,b):
    # Per-ending-cell trajectory length. A revisited cell accrues the repeated travel.
    cells={}
    for i in range(a+1,b+1):
        p=rows[i]
        key=tuple(floor(v/CELL_M+.5) for v in p['pos'])
        cells[key]=cells.get(key,0)+p['m']-rows[i-1]['m']
    return cells


def outside(path,reference):
    result=0.0
    for (x,y,z),travel in path.items():
        if not any((x+i,y+j,z+k) in reference for i,j,k in OFFSETS):
            result+=travel
    return round(result,2)


def finalize_pairs(report, paths):
    for name,row in report['cases'].items():
        ref=SIDE_REFS.get(name,PIVOTS[name[0]])
        if ref==name:
            continue
        row['ref']=ref
        if not all(report['cases'].get(k,{}).get('matched') and k in paths for k in (name,ref)):
            continue
        other=report['cases'][ref]
        row.update(away_m=outside(paths[name],paths[ref]), ref_away_m=outside(paths[ref],paths[name]),
                   extra_m=round(row['choice']['metres']-other['choice']['metres'],2),
                   extra_s=round(row['choice']['seconds']-other['choice']['seconds'],2))


def compare(report,base):
    require(base['method']==report['method'],'different QA methods: rerun old source with this kit')
    for name,now in report['cases'].items():
        old=base['cases'].get(name)
        require(old and old['plan_sha256']==now['plan_sha256'],'different or missing plan: '+name)
        if not now.get('matched') or not old.get('matched'):
            now['deltas']={'unmatched':True}
            continue
        require(old['engine']==now['engine'],'Godot version differs: '+name)
        def hits(row):
            return {k for k,v in row['arenas'].items() if v['inside_ticks']>0}
        delta=dict(lost_arenas=sorted(hits(old)-hits(now)), gained_arenas=sorted(hits(now)-hits(old)))
        for key in ('to_fork','choice','full','after_merge','second_stone','excursion','after_fruit',
                    'second_ascent','pad_to_north','south_to_pad','south_spur'):
            if key in old and key in now:
                delta[key]={k:round(now[key][k]-old[key][k],2)
                            for k in ('metres','seconds','net_rise','distance_xz','climbed_ticks')}
        for key in ('away_m','ref_away_m','extra_m','extra_s'):
            if key in old and key in now:
                delta[key]=round(now[key]-old[key],2)
        delta['focus_lost']=sorted(set(old['focus'])-set(now['focus']))
        delta['focus_gained']=sorted(set(now['focus'])-set(old['focus']))
        now['deltas']=delta
