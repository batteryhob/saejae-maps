"""맵 몇 장만 빠르게 다시 재고 정북 지형도를 그린다. 원본은 읽기만 하고 결과는 --out에 둔다."""
import argparse
from contextlib import redirect_stdout
import json
import math
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
RUNTIME_FILES = HERE.parents[1] / '.agents/skills/saejae-level-review/scripts/runtime_files.py'

CELL = 1.5
DECLARED, ROCK, SEED, REACHED, MAIN = 1, 2, 4, 8, 16
ORANGE, BLUE, TEAL, RED = (196, 84, 24), (96, 128, 176), (0, 119, 105), (190, 30, 60)


def face(size, bold=False):
    path = '/usr/share/fonts/opentype/noto/NotoSansCJK-%s.ttc' % ('Bold' if bold else 'Regular')
    return ImageFont.truetype(path, size, index=1)


def clone(source, dest, *, import_assets=True):
    """Prepare a playable copy. Variant builders edit the clean sources before any import."""
    runpy.run_path(str(RUNTIME_FILES))['copy_game'](source, dest)
    if import_assets:
        with redirect_stdout(sys.stderr):
            runpy.run_path(str(HERE.parent / 'spring/qa-travel/play.py'))['import_copy'](dest)


def survey(source, out, maps):
    out.mkdir(parents=True, exist_ok=True)
    game = out / 'game'
    if game.exists():
        shutil.rmtree(game)
    clone(source, game)
    env = dict(os.environ, RW_OUT=str(out), RW_MAPS=','.join(maps), HOME=str(out / 'home'),
               XDG_DATA_HOME=str(out / 'home/data'), XDG_CACHE_HOME=str(out / 'home/cache'),
               XDG_CONFIG_HOME=str(out / 'home/config'))
    (out / 'home').mkdir(exist_ok=True)
    run = subprocess.run(['godot', '--headless', '--path', str(game), '--script', str(HERE / 'quick.gd')],
                         env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1200)
    shutil.rmtree(game)
    return run


def load(out, key):
    info = json.loads((out / f'{key}.json').read_text())
    w, h = info['size']
    heights = np.frombuffer((out / f'{key}.heights').read_bytes(), dtype='<f4').reshape(h, w)
    state = np.frombuffer((out / f'{key}.state').read_bytes(), dtype=np.uint8).reshape(h - 1, w - 1)
    return info, heights, state


def disk(radius):
    r = int(radius / CELL)
    return [(x, y) for x in range(-r, r + 1) for y in range(-r, r + 1) if x * x + y * y <= r * r]


def grow(mask, radius):
    out = np.zeros_like(mask)
    h, w = mask.shape
    for x, y in disk(radius):
        ys, xs = slice(max(0, y), min(h, h + y)), slice(max(0, x), min(w, w + x))
        yt, xt = slice(max(0, -y), min(h, h - y)), slice(max(0, -x), min(w, w - x))
        out[ys, xs] |= mask[yt, xt]
    return out


def numbers(state):
    reached = (state & REACHED) > 0
    main = (state & MAIN) > 0
    declared = (state & DECLARED) > 0
    off = reached & ~main
    away = off & ~grow(main, 6)
    pad = np.pad(~reached, 8, constant_values=True)
    core3 = reached & ~grow(pad, 3)[8:-8, 8:-8]
    core6 = reached & ~grow(pad, 6)[8:-8, 8:-8]
    a = CELL * CELL
    return dict(walkable=reached.sum() * a, off=off.sum() * a, gt6=away.sum() * a, core3=core3.sum() * a,
                core6=core6.sum() * a, undeclared=(reached & ~declared).sum() * a,
                off_declared=(off & declared).sum() * a, gt6_core6=(away & core6).sum() * a), dict(
                    reached=reached, main=main, off=off, away=away, core6=core6)


def relief(info, heights, state, path, scale=2.0, crop=None, labels=True, tint=True, grid=50, contour=10,
           ridges=False, skip=()):
    """정북 지형도. 색은 space/chart.py와 같다. 주황은 주동선, 파랑은 그 6 m 안, 청록은 6 m 밖이다."""
    bx, bz, bw, bd = info['bounds']
    x0, z0, x1, z1 = crop or (bx, bz, bx + bw, bz + bd)
    wide, tall = round((x1 - x0) * scale), round((z1 - z0) * scale)
    xs = (np.arange(wide) + 0.5) / scale + x0
    zs = (np.arange(tall) + 0.5) / scale + z0
    gx = np.clip((xs - bx) / CELL, 0, heights.shape[1] - 1.001)
    gz = np.clip((zs - bz) / CELL, 0, heights.shape[0] - 1.001)
    ix, iz = gx.astype(int), gz.astype(int)
    fx, fz = (gx - ix)[None, :], (gz - iz)[:, None]
    H = (heights[np.ix_(iz, ix)] * (1 - fx) * (1 - fz) + heights[np.ix_(iz, ix + 1)] * fx * (1 - fz)
         + heights[np.ix_(iz + 1, ix)] * (1 - fx) * fz + heights[np.ix_(iz + 1, ix + 1)] * fx * fz)
    dzdx = np.gradient(H, 1 / scale, axis=1)
    dzdz = np.gradient(H, 1 / scale, axis=0)
    n = np.stack([-dzdx, np.ones_like(H), -dzdz], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    sun = np.array([-0.55, 0.68, -0.48])
    shade = np.clip((n @ (sun / np.linalg.norm(sun))), 0, 1)
    lo, hi = np.percentile(heights, 1), np.percentile(heights, 99.5)
    level = np.clip((H - lo) / max(hi - lo, 1), 0, 1)[..., None]
    base = np.array([168, 180, 172]) * (1 - level) + np.array([236, 230, 220]) * level
    img = base * (0.35 + 0.75 * shade[..., None])
    if contour:
        band = np.floor(H / contour)
        edge = np.zeros(H.shape, bool)
        edge[:, 1:] |= band[:, 1:] != band[:, :-1]
        edge[1:, :] |= band[1:, :] != band[:-1, :]
        img[edge] = img[edge] * 0.72
    if tint:
        _, masks = numbers(state)
        cx = np.clip(((xs - bx) / CELL).astype(int), 0, state.shape[1] - 1)
        cz = np.clip(((zs - bz) / CELL).astype(int), 0, state.shape[0] - 1)
        for name, color in (('off', BLUE), ('away', TEAL)):
            m = masks[name][np.ix_(cz, cx)]
            img[m] = img[m] * 0.45 + np.array(color) * 0.55
        m = (masks['reached'] & masks['main'])[np.ix_(cz, cx)]
        img[m] = img[m] * 0.45 + np.array(ORANGE) * 0.55
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)

    def at(x, z):
        return ((x - x0) * scale, (z - z0) * scale)
    if grid:
        g = math.ceil(x0 / grid) * grid
        while g < x1:
            d.line([at(g, z0), at(g, z1)], fill=(120, 130, 140), width=1)
            d.text((at(g, z0)[0] + 2, 2), str(int(g)), fill=(20, 30, 40), font=face(13))
            g += grid
        g = math.ceil(z0 / grid) * grid
        while g < z1:
            d.line([at(x0, g), at(x1, g)], fill=(120, 130, 140), width=1)
            d.text((2, at(x0, g)[1] + 1), str(int(g)), fill=(20, 30, 40), font=face(13))
            g += grid
    if ridges:
        for key, pts in info['ridges'].items():
            d.line([at(p[0], p[2]) for p in pts], fill=(120, 60, 160), width=2)
            for p in pts:
                q = at(p[0], p[2])
                d.text((q[0] + 2, q[1] - 6), f'{p[1]:.0f}', fill=(90, 30, 130), font=face(11))
            q = at(pts[len(pts) // 2][0], pts[len(pts) // 2][2])
            d.text((q[0] + 4, q[1] + 4), key[2:], fill=(90, 30, 130), font=face(13, True))
    for key, w in info['walls'].items():
        pts = [at(p[0], p[1]) for p in w['line']]
        d.line(pts, fill=RED, width=max(2, round(scale * 1.2)))
        for a, b in zip(w['line'], w['line'][1:]):
            long = math.hypot(b[0] - a[0], b[1] - a[1])
            nx, nz = -(b[1] - a[1]) / long, (b[0] - a[0]) / long
            for k in range(int(long / 5) + 1):
                t = min(1.0, k * 5 / long)
                px, pz = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                d.line([at(px, pz), at(px + nx * 3, pz + nz * 3)], fill=RED, width=1)
        if labels:
            m = w['line'][len(w['line']) // 2]
            d.text(at(m[0] + 1, m[1] + 1), f"{key[2:]} {m[2]:.0f}→{m[3]:.0f}", fill=(140, 0, 40), font=face(14, True))
    for key, r in info['arenas'].items():
        c, rad = at(r['pos'][0], r['pos'][2]), r['clear'] * scale
        d.ellipse([c[0] - rad, c[1] - rad, c[0] + rad, c[1] + rad], outline=(160, 0, 0), width=2)
    for key, link in info['links'].items():
        d.line([at(link[0][0], link[0][2]), at(link[1][0], link[1][2])], fill=(90, 60, 20), width=max(2, round(link[2] * scale)))
    for key, s in info['solids'].items():
        for p in s['at']:
            c, r = at(p[0], p[2]), min(s['size'][0], s['size'][2]) * 0.5 * scale
            d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], outline=(30, 80, 30) if s['kind'] == 'pine' else (60, 60, 60), width=2)
    if labels:
        for key, f in info['floors'].items():
            rows = f['rows']
            if rows:
                d.line([at(p[0], p[2]) for p in rows], fill=(255, 255, 255), width=1)
                m = rows[len(rows) // 2]
                d.text(at(m[0], m[2]), f'{key[2:]} {m[1]:.0f}', fill=(0, 0, 0), font=face(13, True))
                for p in (rows[0], rows[-1]):
                    d.text(at(p[0], p[2]), f'{p[1]:.0f}', fill=(60, 60, 60), font=face(11))
            else:
                cx = sum(p[0] for p in f['poly']) / len(f['poly'])
                cz = sum(p[1] for p in f['poly']) / len(f['poly'])
                d.polygon([at(p[0], p[1]) for p in f['poly']], outline=(255, 255, 255))
                d.text(at(cx - 4, cz - 4), f"{key[2:]} {f['y']:.0f}", fill=(0, 0, 0), font=face(14, True))
    marks = dict(stone=('◆', (180, 60, 0)), loot=('●', (150, 0, 120)), fox=('▲', (190, 90, 0)), npc=('■', (0, 60, 160)),
                 prayer=('✚', (0, 0, 0)), plinth=('□', (0, 0, 0)), portal=('▶', (0, 0, 0)), gate=('▣', (0, 0, 0)),
                 start=('▶', (0, 0, 0)), kickrock=('·', (120, 0, 0)), fire=('·', (120, 0, 0)), dummy=('·', (90, 0, 0)),
                 hint=('?', (80, 80, 80)))
    for key, p in info['props'].items():
        if p['kind'] in skip:
            continue
        if 'pos' in p:
            x, z = p['pos'][0], p['pos'][2]
        else:
            x, z = perch(info, p['on'])
        sign, color = marks.get(p['kind'], ('?', (0, 0, 0)))
        c = at(x, z)
        d.text((c[0], c[1]), sign, fill=color, font=face(max(15, round(scale * 5)), True), anchor='mm')
        if labels and p['kind'] in ('stone', 'loot', 'fox', 'npc', 'prayer', 'plinth', 'portal', 'gate', 'start'):
            d.text((c[0] + 7, c[1] - 8), key if '_' not in key else key[2:], fill=color, font=face(12, True))
    im.save(path)
    return im


def perch(info, key):
    for w in info['walls'].values():
        for rid, u, y in w['relief']:
            if rid == key:
                left = u
                for a, b in zip(w['line'], w['line'][1:]):
                    long = math.hypot(b[0] - a[0], b[1] - a[1])
                    if left <= long:
                        t = left / long
                        return a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                    left -= long
    return 0, 0


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--maps', nargs='+', default=list('abcdef'))
    p.add_argument('--scale', type=float, default=2.0)
    p.add_argument('--crop', type=float, nargs=4, help='x0 z0 x1 z1')
    p.add_argument('--tag', default='')
    p.add_argument('--ridges', action='store_true')
    p.add_argument('--draw-only', action='store_true')
    p.add_argument('--no-tint', action='store_true')
    p.add_argument('--no-draw', action='store_true')
    args = p.parse_args()
    out = args.out.resolve()
    if not args.draw_only:
        run = survey(args.source.resolve(), out, args.maps)
        keep = [l for l in run.stdout.splitlines() if l.split(' ')[0] in ('CHECK', 'BUILT', 'REPORT', 'DONE')
                or 'ERROR' in l]
        print('\n'.join(keep[:200]))
    for key in args.maps:
        if not (out / f'{key}.json').is_file():
            print(key, 'no survey')
            continue
        info, heights, state = load(out, key)
        n, _ = numbers(state)
        print(key, ' '.join(f'{k}={v:.2f}' for k, v in n.items()))
        if not args.no_draw:
            path = out / f'{key}{args.tag}.png'
            relief(info, heights, state, path, args.scale, args.crop, ridges=args.ridges, tint=not args.no_tint)
            print(path)


if __name__ == '__main__':
    main()
