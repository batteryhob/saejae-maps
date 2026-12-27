"""입력 계획의 floor 단계에 쓰는 비율과 좌표를 서로 바꾼다. quick.py의 결과만 읽는다.

python3 -B tests/ridge/run.py tests/ridge/where.py --out SURVEY --map b --floor b_f3 --near 90 -262 --at 0.624
"""
import argparse
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from water import Site  # noqa: E402


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--floor', required=True)
    p.add_argument('--near', type=float, nargs=2, action='append', default=[], metavar=('X', 'Z'))
    p.add_argument('--at', type=float, nargs='+', default=[])
    a = p.parse_args()
    trace = Site(a.out, a.map).info['floors'][a.floor]['trace']
    total = trace[-1][3]
    print(f'{a.floor} {total:.1f} m')
    for x, z in a.near:
        best = min(trace, key=lambda q: math.hypot(q[0] - x, q[2] - z))
        print(f'  ({x:g}, {z:g}) -> {best[3] / total:.4f} 자리 ({best[0]:.1f}, {best[1]:.1f}, {best[2]:.1f}) 옆으로 {math.hypot(best[0] - x, best[2] - z):.1f} m')
    for t in a.at:
        best = min(trace, key=lambda q: abs(q[3] - t * total))
        print(f'  {t:g} -> ({best[0]:.1f}, {best[1]:.1f}, {best[2]:.1f})')


if __name__ == '__main__':
    main()
