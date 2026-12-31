"""걷는 칸에서 사방을 둘러봐 하늘선이 가장 낮은 방위를 찾는다. 낮은 하늘선은 산이 끊겨 맵의 끝이 드러나는 자리다.

quick.py가 남긴 높이 격자만 쓴다. 바위와 나무, 벽의 요철은 세지 않으므로 실제로는 이보다 더 가린다.
python3 -B tests/spur/run.py tests/spur/edge.py ../work/spur/now --map f --box -300 -400 -40 -240 [--than ../work/spur/before] [--json 파일]
"""
import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import CELL, REACHED, load


def sample(H, info, x, z):
    """격자를 이중선형으로 읽는다. 맵 밖은 nan이다."""
    bx, bz, w, h = info['bounds']
    out = (x < bx) | (x >= bx + w) | (z < bz) | (z >= bz + h)
    gx = np.clip((x - bx) / CELL, 0, H.shape[1] - 1.001)
    gz = np.clip((z - bz) / CELL, 0, H.shape[0] - 1.001)
    i, k = gx.astype(int), gz.astype(int)
    fx, fz = gx - i, gz - k
    y = (H[k, i] * (1 - fx) * (1 - fz) + H[k, i + 1] * fx * (1 - fz) + H[k + 1, i] * (1 - fx) * fz + H[k + 1, i + 1] * fx * fz)
    return np.where(out, np.nan, y)


def look(info, H, spots, up, turn):
    """자리마다 방위별 하늘선(도). 끝이 드러나면 음수가 된다."""
    x, z = spots[:, 0][:, None], spots[:, 1][:, None]
    eye = sample(H, info, x, z) + up
    rad = np.radians(np.arange(0, 360, turn))[None, :]
    dx, dz = np.sin(rad), -np.cos(rad)
    best = np.full((len(spots), rad.shape[1]), -90.0)
    far = 3.0
    while far < 900:
        y = sample(H, info, x + dx * far, z + dz * far)
        if np.isnan(y).all():
            break
        best = np.fmax(best, np.degrees(np.arctan2(y - eye, far)))
        far += max(1.0, far * 0.02)
    return best


def cells(info, state, box, every):
    bx, bz, _, _ = info['bounds']
    k, i = np.nonzero(state & REACHED)
    x, z = bx + (i + 0.5) * CELL, bz + (k + 0.5) * CELL
    keep = (x >= box[0]) & (x <= box[2]) & (z >= box[1]) & (z <= box[3]) & (i % every == 0) & (k % every == 0)
    return np.stack([x[keep], z[keep]], 1)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('survey', type=Path)
    p.add_argument('--map', required=True)
    p.add_argument('--box', type=float, nargs=4, required=True, help='x0 z0 x1 z1')
    p.add_argument('--than', type=Path, help='견줄 이전 조사')
    p.add_argument('--every', type=int, default=2, help='몇 칸마다 설까')
    p.add_argument('--turn', type=float, default=1.0)
    p.add_argument('--up', type=float, default=2.3, help='발에서 카메라까지의 높이')
    p.add_argument('--under', type=float, default=3.0, help='이보다 낮은 하늘선을 센다')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    info, H, state = load(a.survey, a.map)
    spots = cells(info, state, a.box, a.every)
    now = look(info, H, spots, a.up, a.turn)
    old = None
    if a.than:
        info2, H2, _ = load(a.than, a.map)
        old = look(info2, H2, spots, a.up, a.turn)
    low = now < a.under
    print(f'선 자리 {len(spots)}곳, 방위 {now.shape[1]}개. 하늘선이 {a.under}도보다 낮은 자리 {int(low.any(1).sum())}곳, 방위 {int(low.sum())}개, 가장 낮은 값 {now.min():.1f}도')
    if old is not None:
        fresh = low & (old >= a.under)
        print(f'  이전 조사: 자리 {int((old < a.under).any(1).sum())}곳, 방위 {int((old < a.under).sum())}개, 가장 낮은 값 {old.min():.1f}도')
        print(f'  새로 낮아진 자리 {int(fresh.any(1).sum())}곳, 방위 {int(fresh.sum())}개')
        rank = np.argsort(np.where(fresh, now, 99).min(1))[:12]
        for n in rank:
            if not fresh[n].any():
                break
            k = int(np.argmin(np.where(fresh[n], now[n], 99)))
            print(f'    ({spots[n][0]:.1f}, {spots[n][1]:.1f}) 방위 {k * a.turn:.0f}도  {old[n][k]:.1f} → {now[n][k]:.1f}도')
    else:
        for n in np.argsort(now.min(1))[:12]:
            k = int(np.argmin(now[n]))
            print(f'    ({spots[n][0]:.1f}, {spots[n][1]:.1f}) 방위 {k * a.turn:.0f}도  {now[n][k]:.1f}도')
    if a.json:
        row = dict(map=a.map, box=a.box, up=a.up, under=a.under, spots=len(spots), low_spots=int(low.any(1).sum()), low_rays=int(low.sum()),
                   lowest=round(float(now.min()), 2))
        if old is not None:
            row |= dict(before_low_spots=int((old < a.under).any(1).sum()), before_lowest=round(float(old.min()), 2), fresh_rays=int(fresh.sum()))
        a.json.write_text(json.dumps(row, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
