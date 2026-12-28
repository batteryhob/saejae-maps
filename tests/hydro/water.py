"""src/geo/water.gd와 land.gd가 연 맵에서 주는 값을 검사한다. 맵을 복제하지 않고 이 사본을 그대로 연다. 엔진의 사용자 폴더만 임시 폴더에 둔다.

check  물길의 이음, 수면의 튐, 젖은 가운데 줄, 길이 젖는 자리를 잰다. --before가 있으면 앞선 기록과 견준다
look   네모 안의 땅 높이와 수면을 글자로 찍는다

python3 -B tests/river/run.py tests/hydro/water.py check --save ../work/hydro/api/query6.json --before ../work/hydro/api/query5.json
python3 -B tests/river/run.py tests/hydro/water.py look --box -14 142 -2 152
"""
import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GRID = 0.1  # 훑는 간격
EVEN = 0.003  # 이보다 크게 남으면 튀는 것이다
# 합류부를 가로세로로 지나는 1 cm 간격의 선. 첫 줄은 5차에서 12.31 cm와 6.40 cm의 단차가 나온 121점이다
LINES = [[-10.4, 150.6, -9.2, 150.6, 0.01]] + [[-20, z, 4, z, 0.01] for z in (143, 144, 145, 146, 147, 148, 149, 150, 150.6, 151, 152, 153)] \
    + [[x, 138, x, 158, 0.01] for x in (-13, -12, -11, -10, -9, -8, -7, -6, -5, -4)]


def ask(job, key='d', timeout=1800):
    """job을 이 사본에서 돌린다. water.gd가 남긴 줄들."""
    with tempfile.TemporaryDirectory(prefix='water-') as folder:
        path = Path(folder) / 'job.json'
        path.write_text(json.dumps(dict(job, map=key)))
        env = dict(os.environ, HOME=folder, WATER=str(path), **{f'XDG_{n}_HOME': f'{folder}/{n.lower()}' for n in ('DATA', 'CACHE', 'CONFIG')})
        done = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(ROOT), '--script', str(HERE / 'water.gd'), '--',
                               '--stage=' + ('1' if key in 'abc' else '2')], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        if done.returncode or 'WATER_DONE' not in done.stdout or 'ERROR' in done.stdout:
            raise SystemExit(done.stdout[-4000:])
        return [json.loads(line) for line in Path(f'{path}.out').read_text().splitlines()]


def measure():
    """물 전체와 훑은 결과를 한 장으로."""
    book, scan, lines, paths, marks, tail = ask(dict(scan=GRID, lines=LINES, paths=True, land=[4000, 7]))
    # 단면의 점들이 at()에서도 젖어 있는지 묻는다. 단면이 있어야 물을 수 있으므로 한 번 더 연다
    keys = [k for k in ('axis', 'center', 'bed') if k in next(iter(book['sections'].values()))[0]]
    asked = [(k, i, n) for i, rows in book['sections'].items() for n in range(len(rows)) for k in keys]
    got = ask(dict(points=[[book['sections'][i][n][k][0], book['sections'][i][n][k][2]] for k, i, n in asked]))[1:-1]
    dots = {}
    for (k, i, n), here in zip(asked, got):
        s = book['sections'][i][n]
        dots.setdefault(k, []).append([i, round(s['run'], 2), bool(here.get('wet')), round(here['surface'] - s['surface'], 4) if here.get('wet') else None, round(s['depth'], 4)])
    return dict(book=book, scan=scan, lines=lines, paths=paths, marks=marks, dots=dots, ms=tail['ms'], same=tail['same'])


def groups(jumps, near=3.0):
    """가까이 모인 튐을 한 자리로 묶는다. 큰 것부터."""
    out = []
    for j in jumps:
        for g in out:
            if math.hypot(g[0][1] - j[1], g[0][2] - j[2]) < near:
                g.append(j)
                break
        else:
            out.append([j])
    return out


def report(m, before=None):
    """숫자를 찍고, 문서에 남길 만큼 줄인 것을 돌려준다."""
    out = {}
    scan = m['scan']
    top = scan['jumps'][0] if scan['jumps'] else [0.0]
    spots = groups(scan['jumps'])
    out['scan'] = dict(grid_m=GRID, cells=scan['cells'], wet=scan['wet'], jumps=scan['count'], worst_cm=round(top[0] * 100, 2), parts=len(scan['parts']),
                       places=[dict(cm=round(g[0][0] * 100, 2), at=[round(v, 2) for v in g[0][1:3]], a=[g[0][3], round(g[0][4], 1)], b=[g[0][5], round(g[0][6], 1)], cells=len(g)) for g in spots[:12]])
    print(f"훑음 {GRID} m 격자 {scan['cells']}칸, 젖은 칸 {scan['wet']}, 이어진 덩이 {len(scan['parts'])}, 수면이 튀는 자리 {scan['count']}, 가장 큰 튐 {top[0] * 100:.2f} cm")
    for p in scan['parts'][1:6]:
        print(f'   떨어진 덩이 {p[0]}칸 ({p[1]:.1f}, {p[2]:.1f})')
    for p in out['scan']['places']:
        print(f"   {p['cm']:6.2f} cm {p['at']} {p['a']} | {p['b']} 곁의 {p['cells']}곳")
    worst = max(m['lines'], key=lambda r: r[1])
    out['lines'] = dict(count=len(LINES), step_m=0.01, first_cm=round(m['lines'][0][1] * 100, 2), worst_cm=round(worst[1] * 100, 2), at=[round(v, 2) for v in worst[2:]])
    print(f"합류부의 1 cm 선 {len(LINES)}개: z=150.60에서 가장 큰 차이 {m['lines'][0][1] * 100:.2f} cm (x {m['lines'][0][2]:.2f}), 모든 선에서 {worst[1] * 100:.2f} cm {out['lines']['at']}")
    out['dots'] = {}
    for key, rows in m['dots'].items():
        dry = [r for r in rows if not r[2]]
        off = max((abs(r[3]) for r in rows if r[2]), default=0.0)
        out['dots'][key] = dict(count=len(rows), dry=len(dry), off_mm=round(off * 1000, 1), dry_at=[[r[0], r[1], r[4]] for r in dry[:8]])
        print(f"단면의 {key} {len(rows)}개 가운데 at()이 마르다고 답한 것 {len(dry)}, 젖은 것의 수면 차이 최대 {off * 1000:.1f} mm {out['dots'][key]['dry_at']}")
    out['reaches'] = {}
    for key, rows in m['book']['sections'].items():
        up = max((b['surface'] - a['surface'] for a, b in zip(rows, rows[1:])), default=0.0)
        deep = sorted(r['depth'] for r in rows)
        hop = max(math.dist(a['center'][::2], b['center'][::2]) / max(b['run'] - a['run'], 0.01) for a, b in zip(rows, rows[1:]))
        r = m['book']['reaches'][key]
        out['reaches'][key] = dict(sections=len(rows), run=[round(rows[0]['run'], 2), round(rows[-1]['run'], 2)], climb_mm=round(max(up, 0) * 1000, 2), depth=[round(v, 3) for v in (deep[0], deep[len(deep) // 2], deep[-1])],
                                   surface=[round(rows[0]['surface'], 3), round(rows[-1]['surface'], 3)], down=r['down'], fall=r['fall'], meets=round(r['meets'], 2), sway=round(hop, 2))
        print(f"{key} 단면 {len(rows)} run {rows[0]['run']:.2f}~{rows[-1]['run']:.2f} 수면 {rows[0]['surface']:.3f}→{rows[-1]['surface']:.3f} 거스름 {max(up, 0) * 1000:.2f} mm 수심 {deep[0]:.3f}~{deep[len(deep) // 2]:.3f}~{deep[-1]:.3f} 가운데 줄이 1 m에 옮긴 거리 최대 {hop:.2f}")
    out['paths'] = [[r[0], round(r[1], 1), round(r[2], 1), round(r[3], 3)] for r in m['paths']]
    print('가운데가 젖는 길', out['paths'])
    out['zones'] = [dict(id=z['id'], kind=z['kind'], depth=round(z['depth'], 3), width=round(z['width'], 2), **({k: round(z[k], 3) for k in ('wade', 'across')} if z['kind'] == 'ford' else {})) for z in m['book']['zones'] if z['kind'] != 'riffle']
    out['falls'] = [dict(id=f['id'], drop=round(f['drop'], 3), top=[round(v, 3) for v in f['top']], foot=[round(v, 3) for v in f['foot']]) for f in m['book']['falls']]
    out['ms'], out['same'] = {k: round(v, 1) for k, v in m['ms'].items()}, m['same']
    print('걸린 시간(ms)', out['ms'], 'snapshot 그대로', out['same'])
    if before:
        out['against'] = against(before, m)
    return out


def against(old, new):
    """앞선 기록과 무엇이 달라졌는지."""
    out = dict(sections={}, zones=[], falls=[])
    for key, rows in new['book']['sections'].items():
        was = {round(r['run'], 2): r for r in old['book']['sections'].get(key, [])}
        both = [(was[round(r['run'], 2)], r) for r in rows if round(r['run'], 2) in was]
        moved = [(abs(b[k] - a[k]), k, round(b['run'], 2)) for a, b in both for k in ('surface', 'depth', 'width') if abs(b[k] - a[k]) > 1e-4]
        gone = sorted(set(was) - {round(r['run'], 2) for r in rows})
        fresh = [round(r['run'], 2) for r in rows if round(r['run'], 2) not in was]
        out['sections'][key] = dict(same=len(both) - len({m[2] for m in moved}), changed=sorted({m[2] for m in moved}), gone=gone, new=fresh, worst=[round(v, 4) if isinstance(v, float) else v for v in max(moved)] if moved else None)
        print(f"{key} 그대로인 단면 {out['sections'][key]['same']}, 달라진 것 {out['sections'][key]['changed']}, 없어진 것 {gone}, 새로 생긴 것 {fresh}, 가장 큰 변화 {out['sections'][key]['worst']}")
    names = {z['id']: z for z in old['book']['zones'] if z['id']}
    for z in new['book']['zones']:
        a = names.get(z['id'])
        diff = {k: [round(a[k], 3), round(z[k], 3)] for k in ('depth', 'width', 'wade', 'across') if a and k in z and k in a and abs(a[k] - z[k]) > 5e-4}
        if diff:
            out['zones'].append([z['id'], diff])
            print('자리', z['id'], diff)
    for a, b in zip(old['book']['falls'], new['book']['falls']):
        if abs(a['drop'] - b['drop']) > 5e-4:
            out['falls'].append([a['id'], round(a['drop'], 4), round(b['drop'], 4)])
            print('폭포', out['falls'][-1])
    names = ['WATER', 'BANK', 'WORN', 'PATH', 'WALK', 'CLIFF', 'BRINK', 'KEEP'] + [f'{w}:{y}' for w in ('low', 'tree', 'rock') for y in
             ('edge', 'slope', 'path', 'water', 'arena', 'kick', 'prop', 'wall', 'solid', 'brink', 'sight', 'ahead', 'camera')]
    count = {}
    for a, b in zip(old['marks'], new['marks']):
        assert a[:2] == b[:2]
        for n, name in enumerate(names):
            if (int(a[2]) ^ int(b[2])) >> n & 1:
                count.setdefault(name, [0, 0])[int(b[2]) >> n & 1] += 1
    out['land'] = dict(points=len(new['marks']), changed=sum(a[2] != b[2] for a, b in zip(old['marks'], new['marks'])), off_on=count)
    print(f"놓을 자리의 표시 {out['land']['points']}점 가운데 달라진 점 {out['land']['changed']}. [꺼진 수, 켜진 수] {count}")
    return out


def look(box, step):
    x0, z0, x1, z1 = box
    xs = [x0 + step * k for k in range(round((x1 - x0) / step) + 1)]
    zs = [z0 + step * k for k in range(round((z1 - z0) / step) + 1)]
    rows = iter(ask(dict(spots=[[x, z] for z in zs for x in xs]))[1:-1])
    print('      z\\x ' + ' '.join(f'{x:6.1f}' for x in xs))
    for z in zs:
        line = [next(rows)[0] for _ in xs]
        print(f'{z:7.1f} 땅 ' + ' '.join(f"{r['pos'][1]:6.2f}" for r in line))
        print('        물 ' + ' '.join(f"{r['water']['surface']:6.2f}" if r['water'].get('wet') else '     .' for r in line))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['check', 'look'])
    p.add_argument('--save', type=Path, help='잰 것 모두')
    p.add_argument('--before', type=Path, help='앞서 --save로 남긴 것')
    p.add_argument('--json', type=Path, help='문서에 둘 요약')
    p.add_argument('--box', type=float, nargs=4)
    p.add_argument('--step', type=float, default=1.0)
    a = p.parse_args()
    if a.what == 'look':
        look(a.box, a.step)
        return
    m = measure()
    if a.save:
        a.save.write_text(json.dumps(m, ensure_ascii=False))
    out = report(m, json.loads(a.before.read_text()) if a.before else None)
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
