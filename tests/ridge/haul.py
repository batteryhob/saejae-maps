"""재생 기록에서 소원돌을 든 동안의 거리와 시간을 센다. 돌길끼리 어느 쪽이 빠른지 견줄 때 쓴다.

돌을 든 첫 틱부터 놓거나 쌓은 틱까지다. 거리는 틱마다 발이 옮겨 간 자리의 합이고, 맵을 넘는 순간은 뺀다.
--part X Z R X Z R   앞 자리의 R m 안에 처음 든 때부터 뒤 자리의 R m 안에 처음 든 때까지도 따로 적는다

python3 -B tests/ridge/run.py tests/ridge/haul.py 재생폴더/b-through/후 [--part 3.8 -256.2 1.3 90.4 -262 1.5]
"""
import argparse
import math
from pathlib import Path

from dry import records

HZ = 60


def spans(folder):
    """[(돌, 첫 틱, 끝 틱, 거리)]"""
    out, now, last = [], None, None
    for f in records(folder):
        stone = f.get('carried') or ''
        if now and stone != now[0]:
            out.append(now)
            now = None
        if stone:
            if now is None:
                now = [stone, f['tick'], f['tick'], 0.0]
            elif last and math.dist(last, f['pos']) < 5:
                now[3] += math.dist(last, f['pos'])
            now[2] = f['tick']
        last = f['pos']
    return out + ([now] if now else [])


def part(folder, a, b):
    """두 자리 사이의 (첫 틱, 끝 틱, 거리)."""
    begin, run, last = None, 0.0, None
    for f in records(folder):
        x, _, z = f['pos']
        if begin is None and math.hypot(x - a[0], z - a[1]) <= a[2]:
            begin = f['tick']
        elif begin is not None:
            run += math.dist(last, f['pos'])
            if math.hypot(x - b[0], z - b[1]) <= b[2]:
                return begin, f['tick'], run
        last = f['pos']
    return None


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('runs', type=Path, nargs='+')
    p.add_argument('--part', type=float, nargs=6, action='append', default=[], metavar=('X0', 'Z0', 'R0', 'X1', 'Z1', 'R1'))
    a = p.parse_args()
    for folder in a.runs:
        for stone, begin, end, metres in spans(folder):
            print(f'{folder} {stone} {begin}~{end}틱 {metres:.2f} m {(end - begin + 1) / HZ:.2f}초')
        for row in a.part:
            found = part(folder, row[:3], row[3:])
            print(f'{folder} 구간 ' + (f'{found[0]}~{found[1]}틱 {found[2]:.2f} m {(found[1] - found[0]) / HZ:.2f}초' if found else '지나지 않음'))


if __name__ == '__main__':
    main()
