"""정북 상공도를 전후 같은 축척으로 한 장에 놓는다. 위 두 칸은 게임 엔진의 화면, 아래 두 칸은 걷는 바닥을 칠한 지형도다.

엔진 화면은 tests/spring/qa-eye/capture.py --tilt가 남긴 north-<맵>/ 폴더에서, 지형도는 quick.py가 남긴 격자에서 읽는다.
여섯 맵을 모두 같은 축척으로 그리므로 다른 맵과도 크기를 견줄 수 있다. 사진도 지형도 새로 재지 않는다.

python3 -B tests/rework/north.py --map e --shot 전 후 --survey 전 후 --out docs/rework/e-north.png
"""
import argparse
import json
from pathlib import Path
import re

from PIL import Image, ImageDraw

import quick

INK, GRAY, PAPER, WHITE = (20, 49, 60), (81, 99, 109), (247, 249, 250), (255, 255, 255)
TITLE = dict(a='감돌벼루', b='도래골', c='송곳니재', d='너럭여울', e='겹굽이벼랑', f='감투바위재')
# 고친 자리의 x, z와 이름표의 x, z, 이름표가 그 자리에서 뻗는 쪽(E, W). 이름표는 길이 없는 산에 놓는다
NOTES = dict(
    a=[(68, -98, 140, -75, 'E', '품길 H-25'), (93.6, -152.6, 150, -122, 'E', '홀로 선 바위 H-26'), (-10.4, -59.9, -62, -46, 'W', '곶감 자리 H-27')],
    b=[(10, -245, 16, -284, 'E', '북쪽 품 k51'), (9, -233, -28, -163, 'E', '벼랑턱의 끝 k52'), (-20, -221, -72, -184, 'E', '서편 첫 구간 k53'),
       (99, -167.5, 160, -178, 'E', '메운 구덩이 k54'), (133, -428, 162, -404, 'E', '메운 구덩이 k54')],
    c=[(-20, -212, -62, -186, 'W', '빠진 이 자리 C-52'), (16, -176, -24, -148, 'W', '어귀 비탈 C-53')],
    d=[(-48, 114, -112, 126, 'W', '두물머리 D-11'), (30, 233, -30, 264, 'W', '물굽이 목 D-12'), (18, 4, 40, -34, 'E', '물길 어귀 D-13'),
       (-47, -8, -64, 14, 'W', '허리벼랑 D-14'), (-32, -59, -62, -84, 'W', '허리길 D-14')],
    e=[(-20, -98, -78, -96, 'W', '마루길 E-12'), (8, -112, -78, -118, 'W', '너럭 E-12'), (5, -138, -78, -140, 'W', '마루 벽 E-13'),
       (-40, 178, -34, 206, 'E', '서편 골 E-14'), (-100, 170, -112, 218, 'E', '다락터 E-15'), (-152, 175, -164, 208, 'W', '층층 턱 E-16'),
       (-143, 90, -160, 90, 'W', '산허리길 E-16'), (-119, 98, -74, 82, 'E', '산길 E-14'), (43, -112, 112, -160, 'E', '터벽 E-17'),
       (-122, -18, -166, -32, 'W', '산삼 턱 E-18')],
    f=[(-62, 30, -92, 52, 'W', '마른 골의 끝 F-12'), (-68, -70, -90, -58, 'W', '안골 F-13'), (-76, -128, -110, -168, 'W', '안골 품 F-14'),
       (-78, -280, -100, -216, 'W', '골 머리 벽 F-15'), (-38, -140, -8, -100, 'E', '서쪽 틈 F-16'), (-128, -100, -174, -88, 'W', '마른 골의 안부 F-17'),
       (37, 2.5, 0, 38, 'E', '여우 뒤의 바위틈 F-18'), (98, -8, 124, 26, 'E', '볕골 F-18'), (71, -76, 2, -62, 'E', '망바위 F-19')])
MARKS = dict(fox=('▲', (190, 90, 0), '여우'), stone=('◆', (180, 60, 0), '돌'), loot=('●', (150, 0, 120), '줍는 것'), npc=('■', (0, 60, 160), '사람'),
             lever=('L', (60, 40, 0), '레버'), prayer=('✚', (0, 0, 0), '기도굴'), plinth=('□', (0, 0, 0), '기단'), portal=('▶', (0, 0, 0), '드나드는 곳'),
             gate=('▣', (0, 0, 0), '보스전 입구'))
FILLS = [(quick.ORANGE, '주동선에 쓰인 바닥'), (quick.BLUE, '그 바깥 6 m 이내'), (quick.TEAL, '그 바깥 6 m 초과')]


def mixed(color):
    """quick.relief가 가운데 밝기의 바닥에 칠하는 색."""
    return tuple(round(160 * 0.45 + v * 0.55) for v in color)


def engine(folder, key, bounds, scale):
    """직교 화면에서 맵의 외곽만 잘라 지형도와 같은 축척으로 맞춘다."""
    info = json.loads((folder / f'north-{key}' / f'{key}-ortho.json').read_text())
    if info['north']['up'] != '(0.0, 0.0, -1.0)' or info['aspect'] != 1:
        raise SystemExit('정북 화면이 아니다')
    x, _, z, w, _, d = [float(t) for t in re.findall(r'-?\d+(?:\.\d+)?', info['clipping_aabb'])]
    im = Image.open(folder / f'north-{key}' / f'{key}-north.png').convert('RGB')
    ratio = im.height / info['north']['size']
    bx, bz, bw, bd = bounds
    left = im.width / 2 + (bx - (x + w / 2)) * ratio
    top = im.height / 2 + (bz - (z + d / 2)) * ratio
    box = (left, top, left + bw * ratio, top + bd * ratio)
    return im.resize((round(bw * scale), round(bd * scale)), Image.LANCZOS, box=box)


def plan(survey, key, scale):
    info, heights, state = quick.load(survey, key)
    path = survey / f'{key}-north.png'
    im = quick.relief(info, heights, state, path, scale=scale, labels=False, grid=100, skip=('hint',))
    path.unlink()
    return im, info, quick.numbers(state)[0]


def notes(d, rows):
    """선을 모두 긋고 이름표를 얹는다. 선은 이름표 상자에서 그 자리에 가장 가까운 점에서 나간다."""
    font = quick.face(16, True)
    tags = []
    for (x, y), (tx, ty), side, text in rows:
        wide = d.textlength(text, font=font)
        left = tx if side == 'E' else tx - wide
        box = [left - 6, ty - 12, left + wide + 6, ty + 12]
        near = min(max(x, box[0]), box[2]), min(max(y, box[1]), box[3])
        for color, width in ((WHITE, 4), (INK, 2)):
            d.line([x, y, *near], fill=color, width=width)
        d.ellipse([x - 5, y - 5, x + 5, y + 5], fill=WHITE, outline=INK, width=2)
        tags.append((box, left, ty, text))
    for box, left, ty, text in tags:
        d.rounded_rectangle(box, 5, fill=WHITE, outline=INK)
        d.text((left, ty), text, fill=INK, font=font, anchor='lm')


def reduce(sheet, exact):
    """색을 256가지로 줄이되 범례와 표지의 색은 그대로 남긴다."""
    few = sheet.quantize(256 - len(exact), dither=Image.Dither.NONE).getpalette()[:3 * (256 - len(exact))]
    table = Image.new('P', (1, 1))
    table.putpalette(few + [v for color in exact for v in color])
    return sheet.quantize(palette=table, dither=Image.Dither.FLOYDSTEINBERG)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--map', required=True, choices=list('abcdef'))
    p.add_argument('--shot', type=Path, nargs=2, required=True, metavar=('전', '후'), help='capture.py --tilt의 --out')
    p.add_argument('--survey', type=Path, nargs=2, required=True, metavar=('전', '후'), help='quick.py의 --out')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--scale', type=float, default=1.6, help='1 m의 화소 수')
    a = p.parse_args()
    drawn = [plan(s, a.map, a.scale) for s in a.survey]
    bounds = drawn[0][1]['bounds']
    if drawn[1][1]['bounds'] != bounds:
        raise SystemExit('외곽이 다르다')
    shots = [engine(s, a.map, bounds, a.scale) for s in a.shot]
    wide, tall = drawn[0][0].size
    gap, head, cap, foot = 24, 92, 40, 118
    sheet = Image.new('RGB', (gap * 3 + wide * 2, head + (cap + tall) * 2 + foot), PAPER)
    d = ImageDraw.Draw(sheet)
    d.text((gap, 40), f'{a.map.upper()} {TITLE[a.map]}   전후 정북 상공도', fill=INK, font=quick.face(32, True), anchor='lm')
    d.text((gap, 74), f'외곽 {bounds[2]:.0f} × {bounds[3]:.0f} m. 네 칸 모두 북쪽이 위이고 1 m가 {a.scale:g}화소다. 여섯 맵이 같은 축척이다.', fill=GRAY,
           font=quick.face(17), anchor='lm')
    for n, when in enumerate(('전', '후')):
        x = gap + n * (wide + gap)
        y = head
        d.text((x, y + cap / 2), f'{when}   엔진 화면', fill=INK, font=quick.face(20, True), anchor='lm')
        sheet.paste(shots[n], (x, y + cap))
        y += cap + tall
        got = drawn[n][2]
        d.text((x, y + cap / 2), f'{when}   걷는 바닥 {got["walkable"]:,.0f} m²,  주동선 밖 {got["off"]:,.0f} m²', fill=INK, font=quick.face(20, True), anchor='lm')
        sheet.paste(drawn[n][0], (x, y + cap))
        if n:
            def put(px, pz):
                return x + (px - bounds[0]) * a.scale, y + cap + (pz - bounds[1]) * a.scale
            notes(d, [(put(px, pz), put(tx, tz), side, text) for px, pz, tx, tz, side, text in NOTES[a.map]])
        bar = x + 16
        low = y + cap + tall - 18
        d.rounded_rectangle([bar - 8, low - 30, bar + 100 * a.scale + 8, low + 8], 5, fill=PAPER)
        d.line([bar, low, bar + 100 * a.scale, low], fill=INK, width=4)
        d.text((bar, low - 15), '100 m', fill=INK, font=quick.face(15, True), anchor='lm')
    font = quick.face(17)
    x, y = gap, head + (cap + tall) * 2 + 30
    for color, text in FILLS:
        d.rectangle([x, y - 9, x + 18, y + 9], fill=mixed(color))
        d.text((x + 26, y), text, fill=INK, font=font, anchor='lm')
        x += 50 + d.textlength(text, font=font)
    d.line([x, y, x + 22, y], fill=quick.RED, width=4)
    d.text((x + 30, y), '등반벽', fill=INK, font=font, anchor='lm')
    x += 104
    d.ellipse([x, y - 9, x + 18, y + 9], outline=(160, 0, 0), width=2)
    d.text((x + 26, y), '전투터의 빈 원', fill=INK, font=font, anchor='lm')
    kinds = {p['kind'] for _, info, _ in drawn for p in info['props'].values()}
    x, y = gap, y + 38
    for kind, (sign, color, text) in MARKS.items():
        if kind not in kinds:
            continue
        d.text((x + 8, y), sign, fill=color, font=quick.face(18, True), anchor='mm')
        d.text((x + 24, y), text, fill=INK, font=font, anchor='lm')
        x += 52 + d.textlength(text, font=font)
    exact = list(dict.fromkeys([INK, GRAY, PAPER, WHITE, (0, 0, 0), quick.RED, (160, 0, 0)] + [mixed(c) for c, _ in FILLS]
                               + [c for _, c, _ in MARKS.values()]))
    a.out.parent.mkdir(parents=True, exist_ok=True)
    reduce(sheet, exact).save(a.out, optimize=True)
    print(a.out, sheet.size, a.out.stat().st_size)


if __name__ == '__main__':
    main()
