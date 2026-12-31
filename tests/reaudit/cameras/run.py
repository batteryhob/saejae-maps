"""Render selected review moments on isolated game copies. No input or scene writes in source."""
import argparse
import gzip
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import time

from plans import TARGETS, assemble

HERE=Path(__file__).resolve().parent
SIZE=(1280,720)


def require(ok, why):
    if not ok:
        raise ValueError(why)


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def dump(path, obj):
    path.write_text(json.dumps(obj,ensure_ascii=False,indent=2,allow_nan=False)+'\n',encoding='utf-8')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fingerprint(source, tests=None):
    # Keep one inventory policy for the camera and space reports, including GLB imports.
    helper=HERE.parent/'space/run.py'
    if not helper.is_file():  # the detached diagnostic copy uses --tests
        helper=(tests or source/'tests')/'reaudit/space/run.py'
    space=runpy.run_path(str(helper))
    fields=''.join(k for k in TARGETS if (source/'maps'/f'{k}.tscn').is_file())
    return space['fingerprint'](space['sources'](source.resolve(), only=fields))


def load_driver(tests):
    path=tests/'spring/qa-travel/play.py'
    module=importlib.util.spec_from_file_location('travel',path)
    driver=importlib.util.module_from_spec(module)
    module.loader.exec_module(driver)
    return driver


def engine(game, base, cwd, stage, field, entry, script, log, timeout, env=None):
    home=cwd/'profile'
    home.mkdir()
    (home/'run').mkdir(mode=0o700)
    e=dict(os.environ, HOME=str(home),XDG_CACHE_HOME=str(cwd/'cache'),XDG_CONFIG_HOME=str(home/'cfg'),
           XDG_DATA_HOME=str(home/'data'),XDG_RUNTIME_DIR=str(home/'run'),TMPDIR=str(home),
           XDG_STATE_HOME=str(home/'state'),GODOT_SILENCE_ROOT_WARNING='1')
    e.pop('WAYLAND_DISPLAY',None)
    if env:
        e.update(env)
    cmd=['godot','--path',str(game),'--audio-driver','Dummy','--fixed-fps','60','--disable-render-loop',
         '--display-driver','x11','--resolution','1280x720','--rendering-method','gl_compatibility',
         '--script',str(base/script),'--','--stage='+str(stage),'--log='+str(cwd)]
    if entry:
        cmd.append('--entry='+entry)
    with log.open('w') as stream:
        r=subprocess.run(cmd,cwd=cwd,env=e,stdout=stream,stderr=subprocess.STDOUT,timeout=timeout)
    msg=log.read_text(errors='replace')
    require(not r.returncode and 'ERROR:' not in msg and 'SCRIPT ERROR' not in msg,
            f"{field} {script} exit {r.returncode}, see {log.name}\n"+msg[-1100:])


def verify_images(views, folder, dest):
    for row in views:
        p=folder/(row['label']+'.png')
        require(p.is_file(),f'Missing frame {p.name}')
        with p.open('rb') as stream:
            h=stream.read(24)
        require(h[:8]==b'\x89PNG\r\n\x1a\n' and tuple(int.from_bytes(h[i:i+4],'big') for i in [16,20]) == SIZE,'Expected 1280x720 PNG')
        row['sha256']=sha(p)
        shutil.copyfile(p,dest/p.name)


def live(driver, src, tmp, dest, field, case, run, args, runtime):
    stage=1 if field in 'abc' else 2
    plans=dict(runs=[run])
    driver.validate(plans,stage)
    label=field+'-'+case
    root=tmp/label
    root.mkdir()
    hashes=driver.freeze(src,root,plans,pad=True)
    require(fingerprint(root/'project',args.tests)==runtime,'Game changed while freezing')
    driver.import_copy(root/'project',args.timeout,hashes)
    for f in ('live.gd','probe.gd'):
        shutil.copyfile(HERE/f,root/f)
    folder=root/'entry'
    folder.mkdir()
    config=dict(run, fields=driver.FIELDS[stage], stage=stage,first_map=driver.FIELDS[stage][0],
                tail=False,targets=TARGETS[field])
    dump(folder/'run.json',config)
    dump(dest/(label+'-plan.json'),plans)
    start=time.monotonic()
    try:
        engine(root/'project',root,folder,stage,field,run.get('entry'),'live.gd',dest/(label+'.log'),args.timeout)
    finally:
        if (folder/'result.json').is_file():
            dump(dest/(label+'-end.json'),read(folder/'result.json'))
    result=read(folder/'result.json')
    audit=read(folder/'audit.json')
    require(not result['error'] and result['step']==len(run['steps'])-1,'Incomplete command stream')
    events=[]
    with (folder/'events.jsonl').open() as stream:
        for record in map(json.loads,stream):
            if record['event'] in ('view','fox_audit','use','boss_reached'):
                events.append(record)
    views=[e['data'] for e in events if e['event']=='view']
    expected=[]
    for s in run['steps']:
        expected.extend(check['label'] for check in s.get('views',[]))
        if 'view' in s:
            expected.append(s['view'])
    require([v['label'] for v in views]==expected and views and all(v['field']==field for v in views),'Missing or incorrect shot')
    verify_images(views,folder,dest)
    frame_count=0
    with (folder/'frames.jsonl').open() as stream:
        for line in stream:
            frame_count+=1
    require(frame_count==result['ticks'],'Missing physics samples')
    require(fingerprint(root/'project',args.tests)==runtime,'Runtime changed during test')
    for raw in ('frames','events'):
        src_name=folder/(raw+'.jsonl')
        with src_name.open('rb') as raw_in, gzip.open(dest/(label+'-'+raw+'.jsonl.gz'),'wb',compresslevel=2) as raw_out:
            shutil.copyfileobj(raw_in,raw_out)
    if field=='f':
        require(not result['boss_events'],'Gate encountered during F study')
        if case=='drop':
            require(all(v['frame']['on_floor'] for v in views if v['label'].startswith('f-edge')),'Left the ground before the edge study')
            require(views[-1]['frame']['floor']=='f_f1','F landing is not on f_f1')
        else:
            require(views[-1]['frame']['floor']=='f_p2','F return did not reach the court')
    if field=='b':
        require(all(v['frame']['carried']=='b_stone2' for v in views),'Not carrying second stone')
    if field=='c':
        pair={'c_stone1','c_midboss'}
        require(all(pair.intersection(v['pins']) == (pair if case=='found' else set()) for v in views),'C atlas mismatched')
        if case=='found':
            checks=[e for e in events if e['event']=='fox_audit']
            require(len(checks)==1 and checks[0]['data']['unchanged_fog'],'Fog changed')
    record=dict(name=case,field=field,source=runtime,mode='live-pad',start=run['start'],entry=run.get('entry','title'),
                portals=result['portals'], plan=sha(root/'plan.json'),ticks=frame_count,
                frames=sha(folder/'frames.jsonl'),events=sha(folder/'events.jsonl'),metres=result['distance_m'],
                audit=audit,fox=[e for e in events if e['event']=='fox_audit'],views=views)
    dump(dest/(label+'.json'),record)
    print(label,'OK',len(views),'frames',frame_count,'ticks',round(time.monotonic()-start,1),'sec',flush=True)
    shutil.rmtree(root)
    return record


def fixed(driver,src,tmp,dest,field,poses,args,runtime):
    stage=1 if field in 'abc' else 2
    root=tmp/(field+'-fixed')
    root.mkdir()
    driver.copy_project(src,root/'game')
    driver.import_copy(root/'game',args.timeout)
    for f in ('fixed.gd','probe.gd'):
        shutil.copyfile(HERE/f,root/f)
    out=dest/'fixed'
    out.mkdir(exist_ok=True)
    folder=root/'entry'
    folder.mkdir()
    config=root/'views.json'
    dump(config,dict(field=field,views=poses,targets=TARGETS[field],out=str(folder),ablate=args.crowns))
    engine(root/'game',root,folder,stage,field,driver.ENTRIES[field][0],'fixed.gd',out/(field+'.log'),args.timeout,dict(VISION_CONFIG=str(config)))
    require(fingerprint(root/'game',args.tests)==runtime,'Fixed probe runtime mismatch')
    views=read(folder/'fixed.json')
    verify_images(views,folder,out)
    if len(views)>1:
        require(len(set(v['sha256'] for v in views))>1,'Every static frame is identical')
    if args.crowns and views and views[0]['crown_meshes']>0:
        bare=[{'label':v['label']+'-bare'} for v in views]
        verify_images(bare,folder,out)
        for v,comp in zip(views,bare):
            v['no_crown']=comp['sha256']
    expected=[p for p in poses if not p['full']]
    require(len(views)==len(expected) and views,'Missing static pose')
    for row,ref in zip(views,expected):
        require(row['label']==ref['label'] and math.dist(row['origin'],ref['origin'])<0.0001 and abs(row['fov']-ref['fov'])<0.0001
                and all(math.dist(a,b)<0.0001 for a,b in zip(row['basis'],ref['basis'])),'Static pose mismatch')
    dump(out/(field+'.json'),views)
    print(field,'fixed',len(views),flush=True)
    shutil.rmtree(root)
    return views


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,default=Path.cwd())
    parser.add_argument('--tests',type=Path,help='Tests root for stripped-down game copies')
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--fields',nargs='+',type=str.lower,choices=list(TARGETS),default=list(TARGETS))
    parser.add_argument('--only',nargs='+',help='Only these plan names, one selected field')
    parser.add_argument('--before',type=Path,help='Reference output folder with playback poses')
    parser.add_argument('--crowns',action='store_true',help='Also render fixed angles with existing blockout crowns hidden')
    parser.add_argument('--fixed',action='store_true',help='Also render unoccupied diagnostic views')
    parser.add_argument('--fixed-only',action='store_true',help='Only render diagnostic views from --before')
    parser.add_argument('--timeout',type=int,default=1200)
    args=parser.parse_args()
    require(not args.crowns or args.fixed or args.fixed_only, '--crowns requires --fixed or --fixed-only')
    require(os.getenv('DISPLAY'),'Set DISPLAY or use xvfb-run')
    src=args.source.resolve()
    tests=(args.tests or (src/'tests' if (src/'tests').is_dir() else Path(__file__).resolve().parents[2])).resolve()
    dest=args.out.resolve()
    require((src/'project.godot').exists() and not dest.is_relative_to(src) and not dest.exists(),'Use game source and a fresh external output path')
    require(len(set(args.fields))==len(args.fields) and (not args.only or len(args.fields)==1),'Duplicate or ambiguous fields')
    require(not args.fixed_only or args.before, '--fixed-only needs --before')
    driver=load_driver(tests)
    runtime=fingerprint(src,tests)
    dest.mkdir(parents=True)
    before=read(args.before/'report.json') if args.before else None
    report=dict(runtime=runtime,godot=subprocess.check_output(['godot','--version'],text=True).strip(),
                fields={},errors=[],tools={p.name:sha(p) for p in HERE.iterdir() if p.name in ('run.py','plans.py','probe.gd','live.gd','fixed.gd')},
                baseline=before['runtime'] if before else None)
    if before:
        require(report['godot']==before['godot'],'Mixed Godot versions')
    dump(dest/'report.json',report)
    for field in args.fields:
        plans=assemble(tests,field)
        if before and not args.only:
            plans={name:plans[name] for name in before['fields'][field]['runs']}
        if args.only:
            plans={name:plans[name] for name in args.only}
        row=dict(runs={},fixed=[])
        report['fields'][field]=row
        with tempfile.TemporaryDirectory(dir=dest,prefix='test-') as name:
            for case,run in plans.items():
                if args.fixed_only:
                    continue
                try:
                    with driver.display_lock(True):
                        data=live(driver,src,Path(name),dest,field,case,run,args,runtime)
                    if before:
                        prior=before['fields'][field]['runs'][case]
                        require(data['plan']==prior['plan'],'Baseline input differs')
                        data['drift_m']={v['label']:round(math.dist(v['origin'],w['origin']),4) for v,w in zip(data['views'],prior['views'])}
                    row['runs'][case]=data
                except (ValueError,RuntimeError,subprocess.TimeoutExpired,OSError) as exc:
                    report['errors'].append([field,case,str(exc).splitlines()[0]])
                    print('FAIL',field,case,str(exc)[:780],file=sys.stderr,flush=True)
                dump(dest/'report.json',report)
            if args.fixed or args.fixed_only:
                refs=before['fields'][field] if before else row
                poses=[v for case,entry in refs['runs'].items() if case in plans for v in entry['views']]
                if poses:
                    with driver.display_lock(True):
                        row['fixed']=fixed(driver,src,Path(name),dest,field,poses,args,runtime)
                dump(dest/'report.json',report)
    require(fingerprint(src,tests)==runtime,'Source changed during batch')
    require(all(sha(HERE/f)==digest for f,digest in report['tools'].items()),'Tool changed during batch')
    if report['errors']:
        sys.exit('Incomplete test. Inspect report.json.')


if __name__=='__main__':
    main()
