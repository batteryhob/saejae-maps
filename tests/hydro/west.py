"""너럭여울 서쪽 합류부의 두 단면을 매번 같은 점에서 묻고 west-6a의 기록과 나란히 찍는다. 이 사본을 그대로 연다.

5차는 Z 150.60에서, 6차 첫 수정본은 그 옆 Z 148.20에서 수면이 튀었다. 한쪽을 고치면서 다른 쪽이 튀는지 함께 본다.
합격선은 두지 않는다. 물이 말라 튐이 사라진 것과 고쳐진 것을 가를 수 있게 젖은 점의 수를 같이 찍는다.

수치가 어떻든 제대로 쟀으면 0으로 끝난다. 조회하는 동안 파일이 바뀌었거나, 조회 전후 플레이 상태가 다르거나,
답의 수가 맞지 않으면 잰 것으로 치지 않는다. 까닭을 '실패:'로 찍고 1로 끝난다.

python3 -B tests/river/run.py tests/hydro/west.py
python3 -B tests/river/run.py tests/hydro/west.py --csv 다른/west-6a.csv
"""
import argparse
import csv
import hashlib
from pathlib import Path

from water import ROOT, ask

# 1 cm 간격의 첫 x, z, 점의 수. 뒤는 west-6a.md에 적힌 최대 수면 차이(cm)다
LINES = [(-10.4, 150.6, 121, {'5차': '12.31', '6차 첫 수정본': '0.17'}),
         (-13.1, 148.2, 31, {'5차': '0.038', '6차 첫 수정본': '25.01'})]
# west-6a.md에 적힌 판. d_water.gd는 거기에 없어 값만 찍는다
FILES = {'src/geo/water.gd': {'9d0fc5f433f643c37d88e4b08a782576774286f28bde695c40a9c5c3ccd43c13': '5차',
                              '573a083679847b50448bc6c18bb825ef17147d04c68bb1566c2ccba3fe7b87c2': '6차 첫 수정본'},
         'maps/d_data.gd': {'da5431bf2420564e2313ace201f11ee106f487d35832897018d13c10936757ff': '기록과 같은 판'},
         'maps/d_water.gd': {}}
CSV = ROOT / 'docs/hydro/trials/west-6a.csv'  # Z 148.20의 31점


def versions():
    return {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest() for name in FILES}


def recorded(path):
    """west-6a.csv의 줄을 (x, z)로 찾는 표. 파일이 없으면 알리고 빈 표를 준다."""
    if not path.is_file():
        print(f'기록 CSV가 없다: {path}. 점마다 견주지 않고 두 단면만 잰다')
        return {}
    with path.open(newline='') as file:
        return {(round(float(r['x_m']), 2), round(float(r['z_m']), 2)): r for r in csv.DictReader(file)}


def level(row):
    """수면. 마른 점과 폭포는 없는 것으로 친다. water.gd의 _line과 같은 규칙이라 기록한 값과 견줄 수 있다."""
    return row['surface'] if row.get('wet') and row['kind'] != 'fall' else None


def worst(spots, rows):
    """이웃한 두 젖은 점의 가장 큰 수면 차이. (차이, 앞 점, 앞 값, 뒤 점, 뒤 값)"""
    pairs = [(abs(level(b) - level(a)), p, a, q, b) for p, a, q, b in zip(spots, rows, spots[1:], rows[1:]) if None not in (level(a), level(b))]
    return max(pairs, key=lambda pair: pair[0], default=None)


def against(spots, rows, old):
    """기록에 같은 점이 있으면 점마다 견준다."""
    known = [(p, r, old[tuple(p)]) for p, r in zip(spots, rows) if tuple(p) in old]
    both = [one for one in known if level(one[1]) is not None]
    if not both:
        if known:
            print(f'   CSV의 {len(known)}점과 견줌: 지금 모두 말라 견줄 수면이 없다')
        return
    out = []
    for tag, name in (('v5', '5차'), ('v6a', '6차 첫 수정본')):
        gap, x = max((abs(level(r) - float(o[f'{tag}_surface_m'])), p[0]) for p, r, o in both)
        out.append(f"{name} 대비 수면 차 최대 {gap * 100:.3f} cm(x {x:.2f}), 구간이 다른 점 {sum(r['reach'] != o[f'{tag}_reach'] for _, r, o in both)}")
    ground = max(abs(r['ground'] - float(o['ground_m'])) for _, r, o in both)
    print(f"   CSV의 {len(both)}점과 견줌: {' | '.join(out)} | 지면 차 최대 {ground * 1000:.3f} mm")


def show(spots, rows, old):
    """단면마다 젖은 점의 수, 최대 높이차와 그 두 점, 기록."""
    for _, z, count, record in LINES:
        here, spots = spots[:count], spots[count:]
        got, rows = rows[:count], rows[count:]
        dry = [p[0] for p, r in zip(here, got) if level(r) is None]
        print(f"Z {z:.2f}, X {here[0][0]:.2f}~{here[-1][0]:.2f}: 젖은 점 {count - len(dry)}/{count}" + (f', 마른 x {dry[:5]}' if dry else ''))
        top = worst(here, got)
        if top:
            gap, p, a, q, b = top
            print(f"   최대 높이차 {gap * 100:.3f} cm: ({p[0]:.2f}, {z:.2f}) {a['reach']} {a['surface']:.5f} → ({q[0]:.2f}, {z:.2f}) {b['reach']} {b['surface']:.5f}, 지면 차 {abs(b['ground'] - a['ground']) * 1000:.1f} mm")
        print('   기록의 최대 높이차:', ', '.join(f'{name} {cm} cm' for name, cm in record.items()))
        against(here, got, old)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--csv', type=Path, default=CSV, help='점마다 견줄 기록. 없는 파일이면 두 단면만 잰다 (기본 docs/hydro/trials/west-6a.csv)')
    old = recorded(parser.parse_args().csv)
    before = versions()
    spots = [[round(x + 0.01 * k, 2), z] for x, z, count, _ in LINES for k in range(count)]
    out = ask(dict(points=spots))
    after = versions()
    failed = []
    for name, sha in before.items():
        print(name, sha, FILES[name].get(sha, '기록에 없는 판' if FILES[name] else ''))
        if after[name] != sha:
            print(f'   조회하는 동안 {after[name]}로 바뀌었다. 아래 값이 어느 판의 것인지 알 수 없다')
            failed.append(f'조회하는 동안 {name}가 바뀌었다')
    if len(out) == len(spots) + 2:  # 물 전체 한 줄, 점마다 한 줄, 끝의 한 줄
        same = out[-1]['same']
        print('조회 전후 플레이 상태(snapshot):', '같음' if same else '다름')
        if not same:
            failed.append('조회 전후 플레이 상태(snapshot)가 다르다')
        show(spots, out[1:-1], old)
    else:
        failed.append(f'답이 {len(out)}줄이다. {len(spots)}점이면 {len(spots) + 2}줄이어야 한다. 점과 답을 짝지을 수 없어 단면을 재지 않았다')
    for why in failed:
        print('실패:', why)
    return 1 if failed else 0


if __name__ == '__main__':
    raise SystemExit(main())
