"""두 재생의 틱 기록을 견준다. 언제까지 같은 입력이었고, 어느 틱부터 자리가 갈라졌고, 각각 어디서 끝났는지 적는다.

옛 입력을 고쳐 다시 돌린 결과를 원래 입력의 통과로 읽지 않으려고 쓴다. 입력은 눌린 스틱과 단추, 자리는 발의 좌표(1 mm)다.

../river/tests/river/same.py에서 가져왔다.

python3 -B tests/ridge/run.py tests/ridge/same.py DIR0/b-west DIR1/b-west [--json OUT]
"""
import argparse
import json
import math
from pathlib import Path

from dry import records


def first(a, b, differ):
    return next((i for i, (p, q) in enumerate(zip(a, b)) if differ(p, q)), None)


def tail(rows):
    f = rows[-1]
    hits = sorted({str(h.get('id') or h.get('name') or h) if isinstance(h, dict) else str(h) for r in rows[-30:] for h in r.get('hits', [])})
    return dict(tick=f['tick'], step=f.get('step'), at=[round(v, 2) for v in f['pos']], yaw=round(f['cam_yaw'], 1), hits=hits)


def compare(a, b):
    n = min(len(a), len(b))
    far = [math.dist(p['pos'], q['pos']) for p, q in zip(a, b)]
    push = first(a, b, lambda p, q: p['hold'] != q['hold'])
    move = next((i for i, d in enumerate(far) if d > 0.001), None)
    return dict(ticks=[len(a), len(b)], shared=n, input_same_until=n if push is None else push, place_same_until=n if move is None else move,
                apart_max=round(max(far), 3), ends=[tail(a), tail(b)])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('runs', type=Path, nargs=2)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    pair = [list(records(folder)) for folder in a.runs]
    out = dict(runs=[str(r) for r in a.runs], **compare(*pair))
    print(f"틱 {out['ticks'][0]} / {out['ticks'][1]}, 같은 입력 {out['input_same_until']}틱까지, 같은 자리 {out['place_same_until']}틱까지, 가장 크게 벌어진 거리 {out['apart_max']} m")
    for name, end in zip(out['runs'], out['ends']):
        print(' ', name, end)
    if a.json:
        a.json.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
