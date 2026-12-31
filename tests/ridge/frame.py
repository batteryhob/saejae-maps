"""높이 격자만으로 게임 카메라의 화면을 어림해 그리고, 고른 바닥과 걷는 땅이 화면의 몇 %인지 센다. 배치를 고를 때 쓴다.

카메라는 어깨(발 위 1.5 m)에서 5.5 m 뒤에 있고 세로 화각 65°, 16:9다. 빛의 방향과 세기, 안개는 src/view/blockout.gd의 값을 옮겼다.
벽의 돌출부, 바위와 소나무, 사람은 그리지 않는다. 카메라가 땅에 걸려 당겨지는 것도 없다. 그러므로 마지막 판정은 게임 카메라로 한다.

--spot X Z YAW [PITCH]   발 자리와 시점. YAW는 북쪽이 0, 왼쪽이 +다
--mark 바닥 ...           화면에 색으로 덧그리고 화소의 몫과 가장 먼 거리를 적는다. ground는 걸어 닿는 땅 전체다
--ask U V                화면의 그 자리에 보이는 땅의 좌표와 거리. 어느 바위가 앞을 막는지 찾을 때 쓴다

python3 -B tests/ridge/run.py tests/ridge/frame.py --map c --out 전=S0 --out 후=S1 --spot 26 -148 0 --mark c_f26 c_f4 --png OUT.png
"""
import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from sight import grid_height  # noqa: E402
from water import CELL, Site  # noqa: E402
from quick import REACHED, face  # noqa: E402

ARM, SHOULDER, TALL = 5.5, 1.5, math.tan(math.radians(32.5))
HAZE, TONE, DENSE = 0.80, 0.86, 0.0016
SUN, HIGH = 231.0, 46.0  # 빛이 오는 쪽. blockout.gd의 SUN_BEARING과 고도각
TINT = [(224, 112, 28), (40, 120, 200), (30, 150, 110), (190, 50, 90), (130, 90, 200), (190, 160, 30)]


def beam(bearing, high):
    """빛이 오는 쪽의 단위벡터."""
    b, h = math.radians(bearing), math.radians(high)
    return np.array([math.sin(b) * math.cos(h), math.sin(h), -math.cos(b) * math.cos(h)])


def inside(site, key):
    """바닥 안쪽 칸. 폭은 적은 값 그대로다."""
    h, w = site.state.shape
    xs, zs = site.x0 + (np.arange(w) + 0.5) * CELL, site.z0 + (np.arange(h) + 0.5) * CELL
    X, Z = np.meshgrid(xs, zs)
    f, out = site.floors[key], np.zeros((h, w), bool)
    if f['kind'] == 'pad':
        poly = f['poly']
        for a, b in zip(poly, poly[1:] + poly[:1]):
            if a[1] != b[1]:
                out ^= ((a[1] > Z) != (b[1] > Z)) & (X < a[0] + (Z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
        return out
    for a, b in zip(f['rows'], f['rows'][1:]):
        dx, dz = b[0] - a[0], b[2] - a[2]
        long2 = dx * dx + dz * dz
        if long2 < 1e-9:
            continue
        t = np.clip(((X - a[0]) * dx + (Z - a[2]) * dz) / long2, 0, 1)
        ox, oz = X - a[0] - dx * t, Z - a[2] - dz * t
        left = ox * dz - oz * dx > 0
        wide = np.where(left, a[4] + (b[4] - a[4]) * t, a[5] + (b[5] - a[5]) * t)
        out |= np.hypot(ox, oz) <= wide
    return out


def march(site, eye, rays, far=700.0):
    """광선마다 처음 땅에 닿는 거리. 닿지 않으면 무한대다."""
    n = len(rays)
    out, low, live = np.full(n, np.inf), np.zeros(n), np.arange(n)
    t = 0.6
    bx, bz, bw, bd = site.info['bounds']
    while t < far and len(live):
        p = eye + rays[live] * t
        off = (p[:, 0] < bx) | (p[:, 0] > bx + bw) | (p[:, 2] < bz) | (p[:, 2] > bz + bd)
        under = ~off & (grid_height(site, p[:, 0], p[:, 2]) > p[:, 1])
        hit = live[under]
        if len(hit):
            a, b = low[hit].copy(), np.full(len(hit), t)
            for _ in range(8):  # 능선의 끝을 0.01 m 안으로 좁힌다
                m = (a + b) / 2
                q = eye + rays[hit] * m[:, None]
                in_ = grid_height(site, q[:, 0], q[:, 2]) > q[:, 1]
                a, b = np.where(in_, a, m), np.where(in_, m, b)
            out[hit] = b
        keep = ~under & ~(off & (t > 40))
        live = live[keep]
        low[live] = t
        t += 0.4 if t < 40 else 0.75 if t < 160 else 1.5
    return out


def picture(site, foot, yaw, pitch, wide=640, part=(0, 0, 1, 1)):
    """화면의 화소마다 (밝기, 닿은 x, z, 거리). part는 화면에서 오려 볼 네모(왼쪽, 위, 오른쪽, 아래. 0~1)다."""
    tall = round(wide * 9 / 16 * (part[3] - part[1]) / (part[2] - part[0]))
    y, p = math.radians(yaw), math.radians(pitch)
    ahead = np.array([-math.sin(y) * math.cos(p), math.sin(p), -math.cos(y) * math.cos(p)])
    right = np.array([math.cos(y), 0.0, -math.sin(y)])
    up = np.cross(right, ahead)
    eye = np.array([foot[0], foot[1] + SHOULDER, foot[2]]) - ahead * ARM
    u = (part[0] + (np.arange(wide) + 0.5) / wide * (part[2] - part[0])) * 2 - 1
    v = 1 - (part[1] + (np.arange(tall) + 0.5) / tall * (part[3] - part[1])) * 2
    U, V = np.meshgrid(u * TALL * 16 / 9, v * TALL)
    rays = ahead + U.reshape(-1, 1) * right + V.reshape(-1, 1) * up
    rays /= np.linalg.norm(rays, axis=1, keepdims=True)
    deep = march(site, eye, rays)
    hit = np.isfinite(deep)
    spot = np.where(hit[:, None], eye + rays * np.where(hit, deep, 0)[:, None], 0)
    e = 0.5
    gx = (grid_height(site, spot[:, 0] + e, spot[:, 2]) - grid_height(site, spot[:, 0] - e, spot[:, 2])) / (2 * e)
    gz = (grid_height(site, spot[:, 0], spot[:, 2] + e) - grid_height(site, spot[:, 0], spot[:, 2] - e)) / (2 * e)
    normal = np.stack([-gx, np.ones_like(gx), -gz], 1)
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    sun, fill = beam(SUN, HIGH), beam(SUN + 160, 24)
    lit = np.clip(normal @ sun, 0, None)
    shade = np.zeros(len(rays), bool)
    near = hit & (deep < 240) & (lit > 0)
    if near.any():
        start = spot[near] + normal[near] * 0.4
        dark, t = np.zeros(near.sum(), bool), 1.0
        while t < 160:
            q = start + sun * t
            dark |= grid_height(site, q[:, 0], q[:, 2]) > q[:, 1]
            t += 1.0 if t < 30 else 2.5
        shade[near] = dark
    glow = 0.65 + lit * np.where(shade, 0.15, 1.0) / math.pi * 2.2 + np.clip(normal @ fill, 0, None) * 0.3 / math.pi * 2.2
    tone = np.clip(TONE * glow * 0.78, 0, 1)
    mist = 1 - np.exp(-np.where(hit, deep, 1e4) * DENSE)
    tone = np.where(hit, tone * (1 - mist) + HAZE * mist, HAZE)
    shape = (tall, wide)
    return tone.reshape(shape), spot[:, 0].reshape(shape), spot[:, 2].reshape(shape), np.where(hit, deep, np.inf).reshape(shape)


def shares(site, xs, zs, deep, keys, part=(0, 0, 1, 1)):
    """바닥마다 화면 전체에 대한 몫(%), 가장 먼 거리, 화면의 가로 자리 폭, 그 화소."""
    area = (part[2] - part[0]) * (part[3] - part[1])
    h, w = site.state.shape
    i, k = np.clip(((xs - site.x0) / CELL).astype(int), 0, w - 1), np.clip(((zs - site.z0) / CELL).astype(int), 0, h - 1)
    walk = (site.state & REACHED) > 0
    out = {}
    for key in keys:
        cells = walk if key == 'ground' else walk & inside(site, key)
        seen = cells[k, i] & np.isfinite(deep)
        cols = np.nonzero(seen.any(axis=0))[0]
        turn = lambda c: round(-math.degrees(math.atan(((part[0] + (c + 0.5) / seen.shape[1] * (part[2] - part[0])) * 2 - 1) * TALL * 16 / 9)), 1)
        out[key] = dict(share=round(100 * area * float(seen.mean()), 2), far=round(float(deep[seen].max()), 1) if seen.any() else None,
                        turn=[turn(cols[0]), turn(cols[-1])] if len(cols) else None, seen=seen)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', action='append', required=True, metavar='이름=SURVEY')
    p.add_argument('--map', required=True)
    p.add_argument('--spot', type=float, nargs='+', action='append', required=True)
    p.add_argument('--mark', nargs='+', default=[])
    p.add_argument('--wide', type=int, default=640)
    p.add_argument('--part', type=float, nargs=4, default=[0, 0, 1, 1], metavar=('U0', 'V0', 'U1', 'V1'), help='화면에서 오려 크게 볼 네모')
    p.add_argument('--ask', type=float, nargs=2, action='append', default=[], metavar=('U', 'V'), help='화면의 이 자리(왼쪽 위가 0 0)에 보이는 땅의 좌표를 적는다')
    p.add_argument('--png', type=Path)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    sites = [(t.partition('=')[0], Site(t.partition('=')[2], a.map)) for t in a.out]
    tall, book = round(a.wide * 9 / 16 * (a.part[3] - a.part[1]) / (a.part[2] - a.part[0])), []
    sheet = Image.new('RGB', (a.wide * len(sites) * (2 if a.mark else 1), (tall + 20) * len(a.spot)), (22, 24, 28))
    pen = ImageDraw.Draw(sheet)
    for r, spot in enumerate(a.spot):
        x, z, yaw = spot[:3]
        pitch = spot[3] if len(spot) > 3 else -8.0
        for c, (name, site) in enumerate(sites):
            foot = (x, site.height(x, z), z)
            tone, xs, zs, deep = picture(site, foot, yaw, pitch, a.wide, a.part)
            found = shares(site, xs, zs, deep, [k for k in a.mark if k == 'ground' or k in site.floors], a.part)
            words = ', '.join(f"{k} {v['share']:.2f}%" + (f" {v['far']:.0f} m {v['turn'][0]:+.0f}~{v['turn'][1]:+.0f}°" if v['far'] else '')
                              for k, v in found.items())
            print(f'{name} ({x:g}, {foot[1]:.1f}, {z:g}) yaw {yaw:g} pitch {pitch:g}: {words}')
            for u, v in a.ask:
                e = 0.0004
                _, px, pz, far = picture(site, foot, yaw, pitch, 1, (u - e, v - e, u + e, v + e))
                if np.isfinite(far[0, 0]):
                    print(f'  화면 ({u:g}, {v:g}) → ({px[0, 0]:.1f}, {site.height(px[0, 0], pz[0, 0]):.1f}, {pz[0, 0]:.1f}) {far[0, 0]:.0f} m')
                else:
                    print(f'  화면 ({u:g}, {v:g}) → 하늘')
            book.append(dict(name=name, foot=[x, round(foot[1], 2), z], yaw=yaw, pitch=pitch,
                             marks={k: {n: v[n] for n in ('share', 'far', 'turn')} for k, v in found.items()}))
            plain = np.repeat((tone * 255).astype(np.uint8)[..., None], 3, 2)
            views = [plain]
            if a.mark:
                over = plain.astype(float)
                for n, v in enumerate(found.values()):
                    over[v['seen']] = over[v['seen']] * 0.45 + np.array(TINT[n % len(TINT)]) * 0.55
                views.append(over.astype(np.uint8))
            for n, view in enumerate(views):
                at = ((c * len(views) + n) * a.wide, r * (tall + 20))
                sheet.paste(Image.fromarray(view), (at[0], at[1] + 20))
                pen.text((at[0] + 4, at[1] + 2), f'{name} {x:g},{z:g} yaw {yaw:g}' if not n else words[:110], fill=(230, 230, 230), font=face(12))
    if a.png:
        a.png.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(a.png)
        print(a.png, sheet.size)
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
