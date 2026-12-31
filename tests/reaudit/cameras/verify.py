"""Re-read raw replay evidence from a finished batch. Never assign art approval."""
import argparse
import gzip
import hashlib
import json
import math
from pathlib import Path
from compare import NAMES, check, views,read
from run import dump,require,sha

CASES={'a':{'high-left','gate-left'},'b':{'stones-loop','stones-waterfall'},'c':{'hidden','found'},
       'd':{'main','streams'},'e':{'main','ginseng','walk'},'f':{'drop','return'}}
PAIRS={'a':[('a-fork','a-fork-control')], 'b':[('b-crossing','b-east-crossing')],
       'c':[('c-hidden-'+n,'c-found-'+n) for n in ('approach','fork','atlas','closed','left')],
       'd':[('d-west-approach','d-east-approach')],
       'e':[('e-fork','e-walk-fork')], 'f':[('f-court','f-return')]}
HERE=Path(__file__).resolve().parent


def raw(folder,case,kind):
    digest=hashlib.sha256()
    stem=case['field']+'-'+case['name']+'-'+kind+'.jsonl.gz'
    with gzip.open(folder/stem,'rb') as data:
        for record in data:
            digest.update(record)
            yield json.loads(record)
    require(digest.hexdigest()==case[kind],f'Raw {stem} checksum')


def trace(folder,case):
    stem=case['field']+'-'+case['name']
    require(sha(folder/(stem+'-plan.json'))==case['plan'],stem+' plan checksum')
    indexed={v['tick']:v for v in case['views']}
    require(len(indexed)==len(case['views']),stem+' duplicated tick')
    labels=[v['label'] for v in case['views']]
    events=[e for e in raw(folder,case,'events') if e['event']=='view']
    require([e['data']['label'] for e in events]==labels,stem+' wrong capture order')
    for item,raw_view in zip(case['views'],events):
        require(raw_view['data']=={k:v for k,v in item.items() if k!='sha256'},stem+' view disagrees with event stream')
        check(folder/(item['label']+'.png'),item)
    ground=None
    falling=False
    falls=[]
    n=0
    for frame in raw(folder,case,'frames'):
        n+=1
        require(frame['tick']==n,stem+' non-contiguous ticks')
        if n in indexed:
            v=indexed.pop(n)
            require(frame==v['frame'] and math.dist(v['actor'],frame['pos'])<1e-4,stem+' view disagrees with actor')
            require(v['full']==frame['paused'],stem+' pause state')
        if case['name']!='drop' or n < events[0]['data']['tick']:
            continue
        if frame['on_floor']:
            if falling:
                falls.append(dict(start=ground['pos'],end=frame['pos'],start_tick=ground['tick'],
                                  end_tick=n,air_ticks=n-ground['tick']-1,drop_m=ground['pos'][1]-frame['pos'][1],
                                  landing_floor=frame['floor']))
            ground=frame
            falling=False
        elif ground:
            falling=True
    require(not indexed and case['ticks']==n,stem+' tick count')
    return dict(name=case['name'],ticks=n,metres=round(case['metres'],3),views=labels,falls=falls)


def compare_pair(v,w):
    return {'labels':[v['label'],w['label']],
            'player_m':round(math.dist(v['actor'],w['actor']),4),'camera_m':round(math.dist(v['origin'],w['origin']),4),
            'yaw_deg':round(abs((w['yaw_deg']-v['yaw_deg']+180)%360-180),4),
            'pitch_deg':round(abs(v['pitch_deg']-w['pitch_deg']),4),'same_png':v['sha256']==w['sha256']}


def inspect(folder,report,field,partial):
    group=report['fields'][field]
    if not partial:
        require(set(group['runs'])==CASES[field],field+' incomplete cases')
    runs=[]
    for case in group['runs'].values():
        require(case['field']==field and case['source']==report['runtime'],field+' version mismatch')
        runs.append(trace(folder,case))
    shots={v['label']:v for v in views(group)}
    require(len(shots)==sum(len(run['views']) for run in runs),'duplicate label in '+field)
    pairs=[]
    for a,b in PAIRS[field]:
        if a in shots and b in shots:
            pairs.append(compare_pair(shots[a],shots[b]))
    refs={v['label']:v for v in group['fixed']}
    if not partial:
        require(set(refs)=={k for k,v in shots.items() if not v['full']},field+' incomplete fixed views')
    total_crowns=0
    changed=[]
    for name,v in refs.items():
        check(folder/'fixed'/(name+'.png'),v)
        if 'no_crown' in v:
            total_crowns+=1
            check(folder/'fixed'/(name+'-bare.png'),dict(v,sha256=v['no_crown']))
            if v['no_crown']!=v['sha256']:
                changed.append(name)
        if not report.get('baseline') and name in shots:
            orig=shots[name]
            require(math.dist(orig['origin'],v['origin'])<1e-4 and all(math.dist(x,y)<1e-4 for x,y in zip(orig['basis'],v['basis'])),
                    name+' diagnostic pose differs from live')
    rows={}
    for name,v in shots.items():
        framed=[k for k,t in v['targets'].items() if t['framed_clear']]
        rows[name]=dict(actor=v['actor'],yaw=v['yaw_deg'],pitch=v['pitch_deg'],clear=framed,
                        ledges={k:[t['reached'],t['framed'],len(t['samples'])] for k,t in v.get('faces',{}).items()})
    return dict(runs=runs,pairs=pairs,live=len(shots),fixed=len(refs),crown_comparisons=total_crowns,
                crown_differences=changed,crown_meshes=next(iter(refs.values()),{}).get('crown_meshes'),frames=rows)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,required=True,help='Capture output')
    parser.add_argument('--fields',nargs='+',choices=NAMES)
    parser.add_argument('--partial',action='store_true',help='Allow explicitly partial or fixed-only evidence')
    args=parser.parse_args()
    folder=args.out.resolve()
    data=read(folder)
    require(not data['errors'],'Capture errors must be resolved first')
    fields=args.fields or sorted(data['fields'])
    if not args.partial and not args.fields:
        require(set(fields)==set(NAMES),'Incomplete map coverage')
    report={'runtime':data['runtime'],'godot':data['godot'],'partial':args.partial,'fields':{}}
    for f in fields:
        row=inspect(folder,data,f,args.partial)
        print(f, 'raw',sum(r['ticks'] for r in row['runs']), 'ticks',row['live'],'play',row['fixed'],'static',row['crown_comparisons'],'without crown')
        report['fields'][f]=row
    dump(folder/'verified.json',report)


if __name__=='__main__':
    main()
