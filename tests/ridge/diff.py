"""두 측량의 지면을 견줘 바뀐 땅을 덩어리로 모두 뽑는다. 고친 자리 밖에서 바뀐 땅을 놓치지 않으려는 것이다.

바닥 하나의 비탈을 눕히면 그 한계면이 수십 m 뒤의 능선까지 자를 수 있다. 화면을 보고 찾으면 늦다.

--least M     이보다 적게 바뀐 칸은 세지 않는다
--png FILE    정북 그림. 낮아진 땅은 파랑, 높아진 땅은 빨강, 걸을 수 있게 되거나 없게 된 칸은 노랑과 검정
--seen        걷는 땅만 본다. 전후에 걸어 닿는 칸이 바뀐 자리를 뽑는다

python3 -B tests/ridge/run.py tests/ridge/diff.py --out NEW --vs OLD --map a --png OUT.png
"""
import argparse
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import CELL, REACHED, load  # noqa: E402

RING = np.ones((3, 3), dtype=bool)


def lumps(mask):
    names, count = ndimage.label(mask, structure=RING)
    return names, count


def show(info, mask, change, title, top):
    bx, bz, _, _ = info['bounds']
    names, count = lumps(mask)
    rows = []
    for n, box in enumerate(ndimage.find_objects(names), 1):
        here = names[box] == n
        part = np.where(here, change[box], 0)
        rows.append((int(here.sum()), box, part))
    rows.sort(key=lambda r: -np.abs(r[2]).max() * r[0] ** 0.5)
    print(f'{title}: {count}덩어리, {mask.sum() * CELL * CELL:.1f} m²')
    for cells, (rz, rx), part in rows[:top]:
        low, high = np.unravel_index(part.argmin(), part.shape), np.unravel_index(part.argmax(), part.shape)

        def spot(at):
            return f'({bx + (rx.start + at[1]) * CELL:.1f}, {bz + (rz.start + at[0]) * CELL:.1f})'

        print(f'  {cells * CELL * CELL:8.1f} m²  x {bx + rx.start * CELL:7.1f}~{bx + (rx.stop - 1) * CELL:7.1f}'
              f'  z {bz + rz.start * CELL:7.1f}~{bz + (rz.stop - 1) * CELL:7.1f}'
              f'  최대 하강 {min(part.min(), 0):6.1f} m {spot(low) if part.min() < 0 else ""}'
              f'  최대 상승 {max(part.max(), 0):5.1f} m {spot(high) if part.max() > 0 else ""}')
    if len(rows) > top:
        print(f'  … {len(rows) - top}덩어리 더')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--vs', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--least', type=float, default=0.5)
    p.add_argument('--top', type=int, default=30)
    p.add_argument('--png', type=Path)
    p.add_argument('--scale', type=int, default=4)
    p.add_argument('--seen', action='store_true')
    a = p.parse_args()
    info, new, state = load(a.out, a.map)
    _, old, before = load(a.vs, a.map)
    change = new - old
    show(info, np.abs(change) > a.least, change, f'{a.least} m 넘게 바뀐 지면', a.top)
    now, was = (state & REACHED) > 0, (before & REACHED) > 0
    middle = (change[:-1, :-1] + change[1:, :-1] + change[:-1, 1:] + change[1:, 1:]) / 4
    if a.seen:
        show(info, now & ~was, middle, '새로 걷게 된 땅', a.top)
        show(info, was & ~now, middle, '못 걷게 된 땅', a.top)
    print(f'걷는 땅 {was.sum() * CELL * CELL:.1f} → {now.sum() * CELL * CELL:.1f} m²')
    if a.png:
        gz, gx = np.gradient(new, CELL)
        light = np.clip(0.62 + (gx * 0.55 + gz * 0.4) / np.sqrt(1 + gx * gx + gz * gz) * 0.45, 0.2, 1)[:-1, :-1]
        rgb = np.repeat((150 + 95 * light)[..., None], 3, axis=2)
        rgb[~now] *= 0.72
        for mask, tint in ((middle < -a.least, (40, 90, 220)), (middle > a.least, (215, 50, 45)),
                           (now & ~was, (250, 200, 30)), (was & ~now, (20, 20, 20))):
            deep = np.clip(np.abs(middle) / 12, 0.35, 0.85)[..., None] if mask.dtype == bool else 0.6
            rgb = np.where(mask[..., None], rgb * (1 - deep) + np.array(tint) * deep, rgb)
        im = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))
        a.png.parent.mkdir(parents=True, exist_ok=True)
        im.resize((im.width * a.scale, im.height * a.scale), Image.NEAREST).save(a.png)
        print(a.png)


if __name__ == '__main__':
    main()
