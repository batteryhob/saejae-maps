"""막힌 자리에서 여러 쪽으로 민 기록(plans.py의 sweep)을 읽어 어느 쪽이 막히고 어디까지 갔는지, 돌아오는 데 얼마나 걸렸는지 적는다.

민 쪽은 기록된 스틱과 시점에서 되짚는다. 각도는 시점과 같은 규칙이다(0 북, 90 서, 180 남, -90 동).
간 거리는 민 동안 가장 멀어진 수평 거리, 멈춘 틱은 끝에서 거꾸로 세어 1 cm도 못 움직인 틱이다. 끼면 재생이 실패하므로 여기까지 오지 않는다.

python3 -B tests/river/nook.py ../work/river/replay/DIR/river-d-nook-low --json OUT
"""
import argparse
import gzip
import json
from math import atan2, degrees, hypot
from pathlib import Path


def read(folder, name):
    path = next(iter(sorted(folder.rglob(name + '*'))))
    with (gzip.open(path, 'rt') if path.suffix == '.gz' else path.open()) as rows:
        return [json.loads(line) for line in rows]


def pushes(folder):
    plan = json.loads(next(iter(sorted(folder.rglob('plan.json')))).read_text())['runs'][0]['steps']
    by = {}
    for f in read(folder, 'frames.jsonl'):
        by.setdefault(f['step'], []).append(f)
    out, name, stood = {}, None, None
    for n, step in enumerate(plan):
        tag, before = step.get('sample', ''), stood
        stood = by[n][-1] if n in by else stood  # 이미 와 있는 자리로 가는 단계는 한 틱도 쓰지 않는다
        if tag.endswith('_in'):
            name, home = tag[:-3], by[n][-1]['pos']
            out[name] = dict(at=[round(v, 2) for v in home], ways=[])
        elif tag.endswith('_out'):
            name = None
        elif name and step['op'] == 'hold' and step.get('hold'):
            rows, push = by[n], step['hold']
            x = push.get('move_right', 0) - push.get('move_left', 0)
            y = push.get('move_forward', 0) - push.get('move_back', 0)
            way = (rows[0]['cam_yaw'] + degrees(atan2(-x, y)) + 180) % 360 - 180
            home, still = before['pos'], 0
            for a, b in zip(rows[::-1], rows[-2::-1]):
                if hypot(a['pos'][0] - b['pos'][0], a['pos'][2] - b['pos'][2]) > 0.01:
                    break
                still += 1
            end, back = rows[-1]['pos'], by.get(n + 1, [])
            out[name]['ways'].append(dict(
                yaw=round(way, 1), far=round(max(hypot(f['pos'][0] - home[0], f['pos'][2] - home[2]) for f in rows), 2), still=still,
                end=[round(v, 2) for v in end], floor=rows[-1]['floor'], states=sorted({f['state'] for f in rows}), back=len(back)))
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('runs', type=Path, nargs='+')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    book = {}
    for folder in a.runs:
        book.update(pushes(folder))
    for name, r in book.items():
        stuck = [w for w in r['ways'] if w['still'] >= 10]
        print(f'{name} {tuple(r["at"])}: {len(r["ways"])}쪽, 막혀 선 쪽 {len(stuck)}, 가장 먼 거리 {max(w["far"] for w in r["ways"])} m, 돌아오는 데 가장 오래 {max(w["back"] for w in r["ways"])}틱')
        for w in r['ways']:
            print(f'   {w["yaw"]:7.1f}° {w["far"]:5.2f} m 끝 ({w["end"][0]}, {w["end"][1]}, {w["end"][2]}) {w["floor"] or "바닥 밖":7} 멈춘 {w["still"]:2}틱, 돌아옴 {w["back"]}틱 {"/".join(w["states"])}')
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
