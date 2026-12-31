"""zones.py가 허락한 자리에 큰 나무와 큰 바위를 빽빽이 세운 비교판을 만들고, 같은 입력에서 앞길이 얼마나 가리는지 견준다. 맵에는 놓지 않는다.

비교판은 저장소 밖에만 둔다. 세운 나무와 바위는 몸과 카메라를 막지 않는 레이어(64)에 있어 두 판의 틱과 카메라가 같다.
watch.gd는 WATCH_MASK=65일 때만 그 레이어에 가린 것을 센다. 잎 사이로 비치는 것은 세지 않는다. 수관은 꽉 찬 덩어리다.

plant    나무와 바위를 고르고 비교판을 만든다. --bad는 시선이나 카메라 때문에 비운 자리에 세운다. 재는 도구가 가림을 잡는지 보는 대조판이다
track    패드 기록에서 땅을 밟은 자리를 3 m마다 뽑아 볼 자리 목록(길)에 더한다
road     watch.py의 결과 둘. 틱마다 앞으로 5초 동안 밟을 자리가 보이는지 센다

python3 -B tests/river/grove.py plant --zones ZONES.npz --out ../work/river/var/leafy
python3 -B tests/river/grove.py track --run REPLAY/d-main --goals tests/river/watch/d.json --out GOALS.json
python3 -B tests/river/grove.py road 없음=WATCH/d-main 무성=WATCH_LEAFY/d-main
"""
import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from dry import frames  # noqa: E402
import variant  # noqa: E402
import watch  # noqa: E402

SOLIDS = 'src/geo/solids.gd'
SOON = 300  # 앞으로 이만큼의 틱 동안 밟을 자리를 본다


def pick(mask, away, H, x0, z0, step, reach, apart, taken=()):
    """길에 가까운 자리부터 apart m 넘게 떼어 고른다."""
    k, i = np.nonzero(mask & (away <= reach))
    order = np.argsort(away[k, i], kind='stable')
    out, near = [], {}
    for x, z in taken:
        near.setdefault((int(x // apart), int(z // apart)), []).append((x, z))
    for n in order:
        x, z = x0 + (i[n] + 0.5) * step, z0 + (k[n] + 0.5) * step
        a, b = int(x // apart), int(z // apart)
        if any(math.hypot(x - p, z - q) < apart for u in (-1, 0, 1) for v in (-1, 0, 1) for p, q in near.get((a + u, b + v), [])):
            continue
        near.setdefault((a, b), []).append((x, z))
        out.append([round(x, 2), round(float(H[k[n], i[n]]) - 0.1, 2), round(z, 2), round((x * 37 + z * 53) % 360, 1)])
    return out


def rows(name, kind, size, spots):
    at = ', '.join('[%g, %g, %g, %g]' % tuple(s) for s in spots)
    return '\t\t{"id": "%s", "kind": "%s", "size": Vector3(%g, %g, %g), "at": [%s]},\n' % (name, kind, *size, at)


def plant(a):
    book = np.load(a.zones)
    away, H = book['away'], book['H']
    part = '가림' if a.bad else ''
    names = [f'{n}_{part}'.rstrip('_') for n in ('큰_나무', '큰_바위')]
    trees = pick(book[names[0]], away, H, *a.corner, 0.25, a.reach, a.apart)
    rocks = pick(book[names[1]], away, H, *a.corner, 0.25, a.reach, a.apart + 2, [(t[0], t[2]) for t in trees])
    text = (a.source / f'maps/{a.map}_data.gd').read_text()
    if text.count('\t"solids": [\n') != 1:
        raise SystemExit('solids를 여는 줄이 하나가 아니다')
    edits = [dict(file=f'maps/{a.map}_data.gd', old='\t"solids": [\n', new='\t"solids": [\n' + rows('x_tree', 'pine', (*a.tree, a.tree[0]), trees) + rows('x_rock', 'boulder', (*a.rock, a.rock[0]), rocks)),
             dict(file=SOLIDS, old='_attach(piece, "solid", 1, id, kind, solid)', new='_attach(piece, "solid", 64 if id.begins_with("x_") else 1, id, kind, solid)'),
             dict(file=SOLIDS, old='_attach(piece, "crown", 0, id, kind, crown)', new='_attach(piece, "crown", 64, id, kind, crown)'),
             dict(file=SOLIDS, old='\tshape.set_faces(faces)\n', new='\tshape.set_faces(faces)\n\tshape.backface_collision = layers == 64\n')]
    a.out.parent.mkdir(parents=True, exist_ok=True)
    file = a.out.with_suffix('.edits.json')
    file.write_text(json.dumps(edits, ensure_ascii=False, indent=1) + '\n')
    a.out.with_suffix('.json').write_text(json.dumps(dict(trees=trees, rocks=rocks, tree=a.tree, rock=a.rock, reach=a.reach, apart=a.apart, bad=a.bad), ensure_ascii=False) + '\n')
    sys.argv = ['variant.py', '--source', str(a.source), '--out', str(a.out), '--edits', str(file)]
    variant.main()
    print(f'나무 {len(trees)}그루({a.tree[0]:g}×{a.tree[1]:g} m), 바위 {len(rocks)}개({a.rock[0]:g}×{a.rock[1]:g} m), 길에서 {a.reach:g} m 안, 사이 {a.apart:g} m')


def track(a):
    goals = json.loads(a.goals.read_text())
    at, ticks, last, run = [], [], None, 0.0
    for tick, x, y, z, state in frames(a.run):
        if state != 'ground':
            last = None
            continue
        run = run + math.dist(last, (x, y, z)) if last else 3.0
        last = (x, y, z)
        if run >= 3.0:
            at.append([round(x, 2), round(y + 0.5, 2), round(z, 2)])
            ticks.append(tick)
            run = 0.0
    goals['길'] = dict(at=at, tick=ticks)
    a.out.write_text(json.dumps(goals, ensure_ascii=False) + '\n')
    print(a.out, len(at), '자리')


def road(folder, ticks):
    """틱마다 앞으로 밟을 자리의 (수, 보이는 수, 화면 안에서 가린 수). 땅 위의 틱만 센다."""
    names = json.loads((Path(folder) / 'names.json').read_text())
    mine = [k for k, n in enumerate(names) if n == '길']
    ticks = np.array(ticks)
    out = {}
    for eye, pos, state, metres, step in watch.rows(folder):
        if state != 'ground':
            continue
        k = np.nonzero((ticks > eye[0] + 30) & (ticks <= eye[0] + SOON))[0]
        if len(k) >= 3:
            got = [eye[8][mine[n]] for n in k]
            out[eye[0]] = (len(k), sum(g == 2 for g in got), sum(g == 1 for g in got), pos, metres, max((n + 1 for n, g in enumerate(got) if g == 2), default=0))
    return out


def spans(ticks, gap=1):
    out = []
    for t in ticks:
        if out and t - out[-1][1] <= gap:
            out[-1][1] = t
        else:
            out.append([t, t])
    return out


def compare(a):
    ticks = json.loads(a.goals.read_text())['길']['tick']
    book, base = {}, None
    for text in a.runs:
        name, folder = text.split('=', 1)
        got = road(folder, ticks)
        rate = [r[1] / r[0] for r in got.values()]
        lost = [t for t, r in got.items() if r[1] == 0]
        row = book[name] = dict(ticks=len(got), seen=round(float(np.mean(rate)), 4), none=len(lost), none_spans=[s for s in spans(lost) if s[1] - s[0] >= 12][:20],
                                hidden=round(float(np.mean([r[2] / r[0] for r in got.values()])), 4))
        print(f"{name}: 땅 위 {row['ticks']}틱, 앞으로 5초 동안 밟을 자리가 보인 비율 {row['seen']:.1%}, 화면 안에서 가린 비율 {row['hidden']:.1%}, 한 자리도 안 보인 틱 {row['none']} {row['none_spans'][:8]}")
        if base is None:
            base = got
            continue
        if set(base) != set(got) or any(math.dist(base[t][3], got[t][3]) > 1e-6 for t in got):
            print('  두 판의 틱이나 자리가 다르다')
        worse = {t: base[t][1] - got[t][1] for t in got if t in base and got[t][1] < base[t][1]}
        row['worse'] = len(worse)
        row['half'] = len([t for t in worse if got[t][1] < base[t][1] / 2])
        row['worst'] = sorted(([*s, max(worse[t] for t in range(s[0], s[1] + 1) if t in worse), [round(v, 1) for v in got[s[0]][3]]] for s in spans(sorted(worse), 6)), key=lambda s: s[0] - s[1])[:12]
        print(f"  덜 보인 틱 {row['worse']} / {len(got)}, 절반도 안 남은 틱 {row['half']}. 긴 구간부터 [처음, 끝, 잃은 자리 수, 몸의 자리] {row['worst'][:6]}")
    if a.json:
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['plant', 'track', 'road'])
    p.add_argument('runs', nargs='*', metavar='이름=폴더')
    p.add_argument('--zones', type=Path)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--map', default='d')
    p.add_argument('--corner', type=float, nargs=2, default=[-240, -432], help='맵 bounds의 북서쪽 귀퉁이')
    p.add_argument('--tree', type=float, nargs=2, default=[6, 10])
    p.add_argument('--rock', type=float, nargs=2, default=[5, 3])
    p.add_argument('--reach', type=float, default=10.0)
    p.add_argument('--apart', type=float, default=6.0)
    p.add_argument('--bad', action='store_true')
    p.add_argument('--run', type=Path)
    p.add_argument('--goals', type=Path)
    p.add_argument('--out', type=Path)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    dict(plant=plant, track=track, road=compare)[a.what](a)


if __name__ == '__main__':
    main()
