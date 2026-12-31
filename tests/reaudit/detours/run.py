#!/usr/bin/env python3
"""Replay and measure isolated route choices in the six Saejae maps."""
import argparse
import gzip
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import sys

sys.dont_write_bytecode=True
from plans import suite, ENTRIES
from metrics import (ANCHORS, ANCHOR_RADIUS_M, CELL_M, arenas, compare, finalize_pairs,
                     lines, require, trace_case)

HERE=Path(__file__).resolve().parent
DRIVER=Path('tests/spring/qa-travel')
SURVEY=Path('tests/reaudit/arenas.py')


def load(p):
    return json.loads(p.read_text(encoding="utf-8"))


def dump(p,value):
    tmp=p.with_suffix(p.suffix+'.tmp')
    tmp.write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n',encoding="utf-8")
    tmp.replace(p)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fingerprint(value):
    return hashlib.sha256(json.dumps(value,sort_keys=True,ensure_ascii=False).encode()).hexdigest()


def runtime_snapshot(play, source, out):
    play['copy_project'](source,out)
    hashed=play['fingerprint'](out)
    runtime=fingerprint({k:v for k,v in hashed.items() if Path(k).suffix not in ('.uid','.import','.pyc')
                         and '__pycache__' not in Path(k).parts})
    project=hashlib.sha256(''.join(f'project/{k} {v}\n' for k,v in sorted(hashed.items())).encode()).hexdigest()
    return runtime,project


def archive(folder):
    for path in folder.glob("20*/000-map/**/*.jsonl"):
        if path.stat().st_size>10000:
            with path.open('rb') as raw,gzip.open(str(path)+'.gz','xb',compresslevel=1) as packed:
                shutil.copyfileobj(raw,packed)
            path.unlink()


def replay(driver,dest,game,name,plan):
    dest.mkdir()
    dump(dest/'plan.json',plan)
    proc=subprocess.run([sys.executable,'-B',str(driver/'play.py'),str(dest/'plan.json'),
                         '--pad','--tail','--source',str(game),'--out',str(dest),
                         '--stage','1' if name[0]<'d' else '2'], text=True, capture_output=True)
    (dest/'run.log').write_text(proc.stdout+proc.stderr,encoding='utf-8')
    archive(dest)
    if proc.returncode:
        reason=(proc.stderr or proc.stdout).strip().splitlines()
        raise ValueError(reason[-1] if reason else f'play.py exited {proc.returncode}')
    (dest/'done').touch()
    return Path(proc.stdout.splitlines()[0])


def existing(roots,name,plan,project):
    for root in roots:
        dest=root/name
        if not (dest/'done').is_file():
            continue
        eligible=[]
        for run in dest.glob('20*'):
            if not (run/'manifest.json').exists() or load(run/'plan.json')!=plan:
                continue
            h=load(run/'manifest.json')['sha256']
            p=hashlib.sha256(''.join(f'{k} {v}\n' for k,v in sorted(h.items()) if k.startswith('project/')).encode())
            if p.hexdigest()==project:
                eligible.append(run)
        if eligible:
            require(len(eligible)==1,f'{name} duplicate frozen runs in {dest}')
            return eligible[0]
    raise ValueError(f'No completed archive matching {name}, plan, and game snapshot')


def analyze(name,plan,run,driver,review,measure,report):
    folder=run/'000-map'
    require(load(run/'plan.json')==plan,'archived plan differs')
    meta=load(run/'manifest.json')
    required={'play.py','transit.gd','spring.gd','pad.gd','tail_sight.gd'}
    if any(v['op']=='climb' for v in plan['runs'][0]['steps']):
        required.add('adapter.gd')
    for f in required:
        require(meta['sha256'][f]==sha(driver/f),'input adapter differs: '+f)
    observed=review(run)
    require(observed['project_sha256']==report['project_sha256'],'game version changed')
    require(observed['pad'] and not observed['partial'] and not observed['render'] and meta['tail'],
            'unexpected input/observation mode')
    require(observed['stage']==(1 if name[0]<'d' else 2),'wrong stage')
    phase,=observed['phases']
    require(phase['arrivals']==[[name[0],ENTRIES[name[0]]]] and not phase['portals'],'wrong initial arrival')
    geometry={name[0]:report['geometry'][name[0]]}
    contact=measure(folder,geometry)
    info,path=trace_case(name,folder,phase)
    info.update(contact,proof=phase,engine=observed['engine'],run=run.name,
                plan_sha256=observed['plan_sha256'],utc=meta['utc'])
    return info,path


def keep_failure(row,path):
    candidates=list(path.glob('20*/000-map/result.json'))
    if len(candidates)!=1:
        return
    result=load(candidates[0])
    last=result.get('last_frame',{})
    row.update(game_message=result.get('error'),step=result.get('step'),tick=result.get('ticks'),
               at={k:last.get(k) for k in ('pos','state','wall','floor','focus','carried')},
               run=candidates[0].parent.parent.name)


def inventory(report):
    observed={}
    keys={name[0] for name in report['selected']}
    for field in sorted(keys):
        for key in sorted(report['geometry'][field]):
            observed[key]=[
                name for name,row in report['cases'].items()
                if row.get('matched') and row['arenas'].get(key,{}).get('inside_ticks')
            ]
    report['arena_paths']=observed
    report['untouched_arenas']=[key for key,paths in observed.items() if not paths]


def markdown(report):
    compared=report.get('baseline')
    title=['# 여섯 맵 패드 입력 점검', '',
           '이 검사는 이동 입력과 관측 구간을 다룬다. 초행자의 선택, 적 전투, 아트 승인은 별도 검토가 필요하다.',
           '',f"검사 빌드 `{report['runtime']}`"]
    if compared:
        title.append(f"비교 빌드 `{compared}`")
    title+=['', '첫 갈림과 재합류 사이는 고정된 3차원 지점에 가장 가까운 지상 표본으로 측정했다. '
            '전체 거리는 각 시험의 종료 지점까지다. 구간 시간에는 대기 및 조작이 포함된다. '
            '이격은 해당 구간에서 비교 경로와 약 6m 이상 떨어져 걸은 누적 거리다.',
            '', '|경로|입구→갈림 m|갈림→합류 m / 초|전체 m|비교 경로|이격 m|전투터 진입|전후 구간 차이 m / 초|',
            '|---|---:|---:|---:|---|---:|---|---:|']
    for name,row in report['cases'].items():
        if not row.get('matched'):
            reason=row.get('failure','기준점 불일치')
            title.append('|'+name+'|'+reason.replace('|','/').replace('\n',' ')+'|—|—|—|—|—|—|')
            continue
        hits=','.join(k for k,a in row['arenas'].items() if a['inside_ticks']) or '없음'
        diff=row.get('deltas',{}).get('choice')
        delta=f"{diff['metres']:+.2f} / {diff['seconds']:+.2f}" if diff else '—'
        title.append(f"|{name}|{row['to_fork']['metres']:.2f}|{row['choice']['metres']:.2f} / "
                     f"{row['choice']['seconds']:.2f}|{row['full']['metres']:.2f}|{row.get('ref','—')}|"
                     f"{row.get('away_m','—')}|{hits}|{delta}|")
    if compared:
        title+=['','## 기준판 대비 변화','',
                '음수는 후보에서 줄어든 수치다. 이격과 전투터 진입은 양쪽 빌드 모두 비교 단면에 도달했을 때만 산출한다.',
                '', '|경로|입구→갈림 m|합류 이후 m|전체 m|이격 m|전투터 빠짐|전투터 추가|',
                '|---|---:|---:|---:|---:|---|---|']
        for name,row in report['cases'].items():
            delta=row.get('deltas',{})
            if not delta or delta.get('unmatched'):
                title.append(f'|{name}|비교 불가|—|—|—|—|—|')
                continue
            gaps=[f"{delta[k]['metres']:+.2f}" for k in ('to_fork','after_merge','full')]
            gaps.append(f"{delta['away_m']:+.2f}" if 'away_m' in delta else '—')
            hits=[','.join(delta[k]) or '없음' for k in ('lost_arenas','gained_arenas')]
            title.append('|'+'|'.join([name]+gaps+hits)+'|')
    title+=['','## 추가 검사','','|경로|구간|거리 m|시간 초|낙차 m|','|---|---|---:|---:|---:|']
    for name,row in report['cases'].items():
        for key,label in (('second_stone','두 번째 돌 운반'),('south_to_pad','남쪽 여울→마당'),
                          ('south_spur','남쪽 지류 왕복'),('pad_to_north','마당→북쪽 여울'),('excursion','마른 골 진입부터 복귀'),
                          ('after_fruit','곶감 회수 후 복귀'),('second_ascent','낙차 후 재등반')):
            if not row.get('matched') or key not in row:
                continue
            s=row[key]
            if key in ('excursion','after_fruit'):
                label+=' (EF)' if name=='f-drop' else ' (두 번째 전투터)'
            drops=[-d['net_rise'] for d in row['drops'] if s['first_tick']<=d['first_tick']<=s['last_tick']]
            title.append(f"|{name}|{label}|{s['metres']}|{s['seconds']}|{max(drops) if drops else '—'}|")
    title+=['','두 여울은 양편에서 서로 다른 마당 지점을 지난다. E의 산삼 회수에는 채집 뒤 재등반이 포함된다. '
            'F의 낙차 후 EF 복귀는 전투터 왕복과 목적지가 다르다. 낙차는 구간 내 최대 비등반 공중 이동의 지면 고도 차이다.',
            '', 'C는 이전 맵의 수업 이력을 이어받지 않는다. 중앙 시험만 두 수업을 마치며 나머지는 잠금 안내까지 검사한다. '
            '전투터 진입은 지정 바닥 위에서 중심 반경에 들어선 경우다. 실제 적과의 전투 여부를 나타내지 않는다.','']
    title+=['## 전투터별 진입 경로','',
            '선택한 시험에서 비교 지점을 모두 지난 경로만 집계한다. 여기에 빠진 전투터도 다른 경로로 진입할 수 있다.',
            '', '|전투터|진입 경로|','|---|---|']
    for key,paths in report['arena_paths'].items():
        title.append('|'+key+'|'+(', '.join(paths) if paths else '미관측')+'|')
    return '\n'.join(title+[''])


def cli():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source',type=Path,required=True,help='Godot project root (read only)')
    p.add_argument('--qa-source',type=Path,help='Saejae tree with tests. Defaults to --source, cwd or a kit ancestor.')
    p.add_argument('--out',type=Path,required=True,help='New or empty external folder')
    match=p.add_mutually_exclusive_group()
    match.add_argument('--fields',nargs='+',choices=list('abcdef'))
    match.add_argument('--cases',nargs='+')
    p.add_argument('--baseline',type=Path,help='Earlier report.json or its directory')
    mode=p.add_mutually_exclusive_group()
    mode.add_argument('--ingest',nargs='+',type=Path,help='Revalidate previously captured, compressed replay roots')
    mode.add_argument('--check',action='store_true',help='Only validate plans, snapshot, and QA prerequisites')
    return p.parse_args()


def main():
    args=cli()
    source=args.source.resolve()
    out=args.out.resolve()
    qa=next((tree.resolve() for tree in ([args.qa_source] if args.qa_source else [source,Path.cwd(),*HERE.parents])
             if (tree/DRIVER/'play.py').exists() and (tree/SURVEY).exists()),None)
    require(qa and (source/'project.godot').exists(),'Pass a Godot project and --qa-source with tests')
    driver=qa/DRIVER
    require(all(not out.is_relative_to(tree) for tree in (source,qa,HERE)), 'Use an external output folder')
    require(not out.exists() or (out.is_dir() and not any(out.iterdir())), 'Output folder must be empty')
    configs=suite(qa)
    if args.cases:
        require(set(args.cases)<=configs.keys(),'Available cases: '+', '.join(configs))
    selected={k:v for k,v in configs.items() if (not args.cases or k in args.cases)
              and (not args.fields or k[0] in args.fields)}
    play=runpy.run_path(str(driver/'play.py'))
    review=runpy.run_path(str(driver/'review.py'))['review']
    # Preserve the project's validator and decode compressed JSONL at the I/O boundary only.
    review.__globals__['lines']=lines
    measure=runpy.run_path(str(qa/SURVEY))['measure']
    for name,plan in selected.items():
        play['validate'](plan,1 if name[0]<'d' else 2)
    tools={f:sha(driver/f) for f in ('play.py','review.py','spring.gd','transit.gd','pad.gd','adapter.gd','tail_sight.gd')}
    tools['arenas.py']=sha(qa/SURVEY)
    tools['metrics.py']=sha(HERE/'metrics.py')
    tools['plans.py']=sha(HERE/'plans.py')
    tools['run.py']=sha(HERE/'run.py')
    method=fingerprint(tools)
    before=None
    if args.baseline:
        before=load(args.baseline/'report.json' if args.baseline.is_dir() else args.baseline)
        require(before.get('method')==method,'QA input definitions changed. Re-ingest or re-run baseline.')
        for name,plan in selected.items():
            previous=before.get('cases',{}).get(name,{})
            encoded=(json.dumps(plan,ensure_ascii=False,indent=2)+'\n').encode()
            require(previous.get('plan_sha256')==hashlib.sha256(encoded).hexdigest(),
                    'Missing or changed baseline input plan: '+name)
    out.mkdir(mode=0o700,parents=True,exist_ok=True)
    game=out/'game'
    runtime,project=runtime_snapshot(play,source,game)
    report=dict(method=method,driver_sha256=tools,runtime=runtime,project_sha256=project,
                anchors=ANCHORS,anchor_radius_m=ANCHOR_RADIUS_M,comparison_cell_m=CELL_M,
                geometry=arenas(game),selected=list(selected),case_inventory=list(configs),cases={})
    if before:
        report['baseline']=before['runtime']
    dump(out/'inputs.json',dict(report,plans=selected))
    if args.check:
        print(runtime,len(selected),'plans checked only. No inputs sent.')
        return 0
    paths={}
    for name,plan in selected.items():
        now=datetime.now(timezone.utc).isoformat(timespec='seconds')
        print(now,name,flush=True)
        dest=out/name
        row=dict(plan_sha256=hashlib.sha256((json.dumps(plan,indent=2,ensure_ascii=False)+'\n').encode()).hexdigest())
        try:
            if args.ingest:
                run=existing([v.resolve() for v in args.ingest],name,plan,project)
                dest=run.parent
            else:
                run=replay(driver,dest,game,name,plan)
            info,paths[name]=analyze(name,plan,run,driver,review,measure,report)
            row.update(info)
            print('match' if row['matched'] else 'unmatched',row['fork_gap_m'],row['merge_gap_m'],
                  row['choice']['metres'],'m',flush=True)
        except (ValueError,OSError,KeyError,TypeError,IndexError,EOFError) as exc:
            row.update(failure=str(exc),matched=False)
            keep_failure(row,dest)
            print('FAILED',name,row.get('game_message') or exc,flush=True)
        report['cases'][name]=row
        dump(out/'partial.json',report)
    finalize_pairs(report,paths)
    inventory(report)
    if before:
        compare(report,before)
    report['unmatched']=[k for k,v in report['cases'].items() if not v.get('matched') or
                          v.get('deltas',{}).get('unmatched')]
    dump(out/'report.json',report)
    (out/'report.md').write_text(markdown(report),encoding='utf-8')
    (out/'partial.json').unlink()
    print('Results',out/'report.md','unmatched:',report['unmatched'] or 'none',flush=True)
    return int(bool(report['unmatched']))


if __name__=='__main__':
    try:
        sys.exit(main())
    except (ValueError,FileNotFoundError) as e:
        raise SystemExit(str(e))
