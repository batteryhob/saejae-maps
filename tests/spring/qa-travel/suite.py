#!/usr/bin/env python3
"""Replay a frozen batch of S2 controller routes, one isolated profile per plan."""
from argparse import ArgumentParser
from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
import play
import review
import combined


GROUPS = ('d','e','f','cross')


def select(args, source):
    groups = args.group or GROUPS
    plans = []
    for group in dict.fromkeys(groups):
        paths = sorted((play.ROOT / 'plans' / group).glob('*.json'))
        if args.only:
            paths = [p for p in paths if p.stem in args.only]
        if not paths:
            raise SystemExit('No matching plans in group '+group)
        for path in paths:
            plan = json.loads(path.read_text(encoding='utf-8'))
            play.validate(plan,2)
            fields = play.required_maps(plan,2,args.partial)
            if group != 'cross' and any(r['start']=='map' and r['map']!=group for r in plan['runs']):
                raise SystemExit('Plan starts on another map: '+str(path))
            for field in fields:
                for suffix in ('.tscn','_data.gd'):
                    if not (source / 'maps' / (field+suffix)).is_file():
                        raise SystemExit(f'Missing map {field}{suffix}.')
            plans.append((group,path))
    missing = set(args.only or []) - {p.stem for _,p in plans}
    if missing:
        raise SystemExit('Plans not found: '+str(sorted(missing)))
    return plans


def execute(args, batch, group, path):
    key = group + '-' + path.stem
    command = [sys.executable,'-B',str(args.driver or batch / 'tools' / 'play.py'),
               str(batch / 'tools' / 'plans' / group / path.name),
               '--stage',str(args.stage),'--pad','--tail','--source',str(batch / 'game'),
               '--out',str(batch),'--timeout',str(args.timeout)]
    if args.partial:
        command.append('--partial')
    log = batch / (key+'.log')
    with log.open('w',encoding='utf-8') as stream:
        process = subprocess.run(command,stdout=stream,stderr=subprocess.STDOUT,
                                 env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'))
    if process.returncode:
        raise ValueError(f'playback exit {process.returncode}, see {log.name}')
    run = Path(log.read_text(encoding='utf-8').splitlines()[0])
    result = review.review(run)
    if group=='cross' and args.stage==2:
        result['evidence'] = combined.inspect(run, result, path.stem)
    play.dump(batch / (key+'.review.json'),result)
    return dict(plan=key,run=run.name,project_sha256=result['project_sha256'],
                engine=result['engine'],review=key+'.review.json',
                frames=sum(p['ticks'] for p in result['phases']),
                fields=sorted({m for p in result['phases'] for m in p['unpaused_ticks']}),
                gates=[g for p in result['phases'] for g in p['gate']],
                transitions=[t for p in result['phases'] for t in p['portals']],
                saves=[s for p in result['phases'] for s in p['saves']],
                resumes=sum(p['resume_checks'] for p in result['phases']),
                foxes=sum(len(p['fox_audit']) for p in result['phases']),
                rock_cases=sum(len(p['rock_cases']) for p in result['phases']))


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path)
    parser.add_argument('--out',type=Path,help='Parent of the new batch directory, outside the project.')
    parser.add_argument('--group',choices=GROUPS,action='append',help='Repeat to select groups. Default requires all groups.')
    parser.add_argument('--only',action='append',help='Replay the specified plan stem in the selected group.')
    parser.add_argument('--partial',action='store_true',help='Direct one-field starts plus same-profile resumes only.')
    parser.add_argument('--check',action='store_true',help='Validate plan format and map presence only. Does not launch Godot.')
    parser.add_argument('--timeout',type=int,default=1800,help='Wall seconds per engine process.')
    args = parser.parse_args()
    args.stage, args.driver = 2, None
    if args.timeout<=0:
        parser.error('timeout must be positive')
    if args.only and not args.group:
        parser.error('--only requires --group')
    source = play.find_project(args.source)
    plans = select(args,source)
    if args.check:
        print(f'{len(plans)} plan files validated. No playback.')
        return
    replay(args,source,plans)


def replay(args, source, plans):
    """Freeze the game once, play every (group, path) in args.stage and write summary.json."""
    output = play.output_root(args.out,source)
    batch = Path(tempfile.mkdtemp(prefix=f'saejae-s{args.stage}-',dir=output))
    print(batch,flush=True)
    play.copy_project(source,batch/'game')
    tools = batch / 'tools'
    tools.mkdir()
    for path in play.ROOT.iterdir():
        if path.suffix in ('.py','.gd'):
            (tools / path.name).write_bytes(path.read_bytes())
    if args.driver:
        # A wrapper such as tests/winter/run.py loads ../spring/qa-travel/play.py. Freeze both in that layout.
        for folder,dest in ((play.ROOT,tools/'driver/spring/qa-travel'),(args.driver.parent,tools/'driver'/args.driver.parent.name)):
            dest.mkdir(parents=True)
            for path in folder.iterdir():
                if path.suffix in ('.py','.gd'):
                    (dest / path.name).write_bytes(path.read_bytes())
        args.driver = dest / args.driver.name
    for group,path in plans:
        dest = tools / 'plans' / group / path.name
        dest.parent.mkdir(parents=True,exist_ok=True)
        dest.write_bytes(path.read_bytes())
    play.dump(batch/'tools.json',play.fingerprint(tools))
    done = []
    failed = []
    report = dict(complete=False,partial=args.partial,expected=len(plans),
                  passed=done,failed=failed,headless=True,pad=True,tail=True)
    play.dump(batch/'summary.json',report)
    for count,(group,path) in enumerate(plans,1):
        key = group + '-' + path.stem
        print(f'[{count}/{len(plans)}] {key}',flush=True)
        try:
            row = execute(args,batch,group,path)
            if done and (row['project_sha256'],row['engine']) != (done[0]['project_sha256'],done[0]['engine']):
                raise ValueError('game or engine changed during playback')
            done.append(row)
        except (OSError,ValueError,TypeError,KeyError,IndexError) as error:
            failed.append(dict(plan=key,error=str(error)))
            print(f'FAILED {key}: {error}',file=sys.stderr,flush=True)
        play.dump(batch/'summary.json',report)
    report['complete'] = len(done)==len(plans) and bool(done) and not failed
    play.dump(batch/'summary.json',report)
    print(f'{len(done)}/{len(plans)} passed. {batch / "summary.json"}')
    if not report['complete']:
        raise SystemExit(1)


if __name__=='__main__':
    main()
