"""replay.py가 남긴 기록에서 사건과 위치를 뽑아 본다. 멈춘 까닭을 찾을 때 쓴다."""
import argparse
import gzip
import json
from math import dist
from pathlib import Path


def rows(path):
    with gzip.open(path, 'rt') as raw:
        for line in raw:
            yield json.loads(line)


def title(step):
    parts = [step.get('op', '?'), step.get('id') or step.get('wall') or step.get('sample') or '']
    if step.get('op') == 'floor':
        parts.append(f"{step.get('from', 0.0)}-{step.get('to', 1.0)}")
    if step.get('op') == 'go':
        parts.append(str(step.get('at')))
    return ' '.join(p for p in parts if p)


def steps(folder):
    """계획의 단계마다 걸린 시간, 달린 거리, 등반 상태였던 시간, 그리고 처음부터 쌓인 값."""
    begins = [(e['tick'], e['map'], e['step'], e['data']) for e in rows(folder / 'events.jsonl.gz') if e['event'] == 'begin']
    marks, metres, held, last, here = [], 0.0, 0, None, 0
    for f in rows(folder / 'frames.jsonl.gz'):
        while here < len(begins) and begins[here][0] <= f['tick']:
            marks.append((begins[here], metres, held))
            here += 1
        if 'pos' not in f:
            last = None
            continue
        metres += dist(last, f['pos']) if last and dist(last, f['pos']) < 5 else 0.0
        held += f.get('state') == 'climb'
        last, end = f['pos'], f['tick']
    marks.append(((end, '', -1, {}), metres, held))
    for ((tick, key, n, data), at, was), ((after, *_), then, now) in zip(marks, marks[1:]):
        print(f'  {n:>3} {key} {title(data):<46} {(after - tick) / 60:7.2f} s {then - at:8.2f} m  등반 {(now - was) / 60:6.2f} s   | {tick / 60:7.2f} s {at:8.2f} m')
    print(f'      끝 {end / 60:.2f} s {metres:.2f} m 등반 {held / 60:.2f} s')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True, help='replay.py의 --out')
    p.add_argument('--name', required=True, help='rework/e-maru-back')
    p.add_argument('--tail', type=int, default=6)
    p.add_argument('--every', type=int, default=0, help='이 틱마다 위치를 적는다')
    p.add_argument('--span', type=int, nargs=2, help='이 틱 구간만 적는다')
    p.add_argument('--steps', action='store_true', help='단계마다 시간과 거리를 적는다')
    args = p.parse_args()
    for folder in sorted((args.out / args.name.replace('/', '-')).glob('20*/[0-9][0-9][0-9]-*')):
        print(folder.name)
        if args.steps:
            steps(folder)
            continue
        for e in list(rows(folder / 'events.jsonl.gz'))[-args.tail:]:
            print('  ', json.dumps(e, ensure_ascii=False)[:600])
        if args.every:
            metres, last = 0.0, None
            for f in rows(folder / 'frames.jsonl.gz'):
                if 'pos' not in f:
                    last = None
                    continue
                metres += dist(last, f['pos']) if last else 0.0
                last = f['pos']
                if f['tick'] % args.every == 0 and (not args.span or args.span[0] <= f['tick'] <= args.span[1]):
                    print(f"  {f['tick']:>6} {[round(v, 2) for v in f['pos']]} {f['state']} {f['floor']} yaw {f['cam_yaw']:.2f}"
                          f" pitch {f.get('cam_pitch', 0):.2f} st {f['stamina']:.0f} {metres:.1f} m")


if __name__ == '__main__':
    main()
