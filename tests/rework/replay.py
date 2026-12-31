"""패드 입력 계획 여러 장을 함께 돌리고 한 줄씩 적는다. 입력기는 tests/spring/qa-travel/play.py 그대로다."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import gzip
import json
from math import dist
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
QA = HERE.parents[1]
DRIVER = QA / 'tests/spring/qa-travel/play.py'


def find(name):
    """f/main은 봄 계획, sight-a는 1스테이지 계획, rework/f-slot은 여기서 새로 쓴 계획이다."""
    head, _, tail = name.rpartition('/')
    if head == 'rework':
        return HERE / 'plans' / f'{tail}.json'
    if head == 'sightline':
        return QA / 'tests/spring/qa-sightline' / f'{tail}.json'
    if head:
        return QA / 'tests/spring/qa-travel/plans' / head / f'{tail}.json'
    return QA / 'tests/plans' / f'{tail}.json'


def stage(plan, name):
    for run in plan['runs']:
        if 'map' in run:
            return 1 if run['map'] in 'abc' else 2
    return 2 if name.startswith('cross/') else 1


def samples(folder):
    """표본마다 그때까지 간 거리와 틱."""
    out, metres, last, book = [], 0.0, None, {}
    with (folder / 'frames.jsonl').open() as rows:
        for line in rows:
            f = json.loads(line)
            if 'pos' not in f:
                last = None
                continue
            if last is not None:
                metres += dist(last, f['pos'])
            last = f['pos']
            book[f['tick']] = metres
    with (folder / 'events.jsonl').open() as rows:
        for line in rows:
            e = json.loads(line)
            if e['event'] == 'sample':
                f = e['data']['frame']
                out.append(dict(tag=e['data']['tag'], tick=f['tick'], m=round(book.get(f['tick'], 0), 2),
                                pos=[round(v, 2) for v in f['pos']], floor=f['floor'], yaw=round(f['cam_yaw'], 3),
                                stamina=round(f['stamina'], 1)))
    return out


def one(name, source, out, extra):
    path = find(name)
    plan = json.loads(path.read_text(encoding='utf-8'))
    dest = out / name.replace('/', '-')
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    run = subprocess.run([sys.executable, '-B', str(DRIVER), str(path), '--pad', '--tail', '--stage',
                          str(stage(plan, name)), '--source', str(source), '--out', str(dest), *extra],
                         text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (dest / 'run.log').write_text(run.stdout, encoding='utf-8')
    row = dict(name=name, exit=run.returncode, phases=[])
    for folder in sorted(dest.glob('20*/[0-9][0-9][0-9]-*')):
        result = folder / 'result.json'
        if not result.is_file():
            row['phases'].append(dict(error='no result', log=str(folder / 'engine.log')))
            continue
        r = json.loads(result.read_text())
        last = r.get('last_frame', {})
        phase = dict(error=r['error'], step=r['step'], seconds=round(r['seconds'], 2), metres=round(r['distance_m'], 2),
                     carry=round(r['carry_m'], 2), pos=[round(v, 2) for v in last.get('pos', [])],
                     state=last.get('state'), floor=last.get('floor'), wall=last.get('wall'), samples=samples(folder))
        row['phases'].append(phase)
        for log in folder.rglob('*.jsonl'):
            with log.open('rb') as raw, gzip.open(str(log) + '.gz', 'wb', compresslevel=1) as packed:
                shutil.copyfileobj(raw, packed)
            log.unlink()
    for game in dest.glob('20*/project'):
        shutil.rmtree(game)
    if run.returncode and not any(p.get('error') for p in row['phases']):
        row['tail'] = run.stdout.strip().splitlines()[-1:]
    return row


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('names', nargs='+', help='f/main, sight-a, rework/f-slot. f/*처럼 묶어도 된다')
    p.add_argument('--source', type=Path, default=QA)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--jobs', type=int, default=4)
    p.add_argument('--samples', action='store_true', help='표본마다 거리와 시각을 적는다')
    p.add_argument('--extra', nargs='*', default=[], help='play.py에 그대로 넘길 옵션')
    args = p.parse_args()
    names = []
    for name in args.names:
        if '*' in name:
            anchor = find(name)
            names += [name.rpartition('/')[0] + '/' + q.stem if '/' in name else q.stem
                      for q in sorted(anchor.parent.glob(anchor.name))]
        else:
            names.append(name)
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    with ThreadPoolExecutor(args.jobs) as pool:
        for row in pool.map(lambda n: one(n, args.source.resolve(), out, args.extra), names):
            rows.append(row)
            ok = row['exit'] == 0
            for i, phase in enumerate(row['phases']):
                note = '' if ok else f"  step {phase.get('step')} {phase.get('error')} @ {phase.get('pos')} {phase.get('state')} {phase.get('floor')}"
                print(f"{'ok  ' if ok else 'FAIL'} {row['name']}[{i}] {phase.get('seconds')} s {phase.get('metres')} m"
                      f" carry {phase.get('carry')} end {phase.get('pos')}{note}", flush=True)
                if args.samples:
                    for s in phase.get('samples', []):
                        print(f"     {s['tag']:<22} {s['tick'] / 60:8.2f} s {s['m']:8.2f} m {s['pos']} {s['floor']} yaw {s['yaw']}"
                              f" st {s['stamina']}", flush=True)
            if not row['phases'] or 'tail' in row:
                print('FAIL', row['name'], row.get('tail'), flush=True)
    (out / 'summary.json').write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding='utf-8')
    bad = [r['name'] for r in rows if r['exit']]
    print(f'{len(rows) - len(bad)}/{len(rows)} ok', *bad)
    raise SystemExit(1 if bad else 0)


if __name__ == '__main__':
    main()
