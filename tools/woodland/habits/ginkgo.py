"""은행잎 그림판(art/shared/ginkgo.png)을 그린다. 1024×640.

왼쪽 640×640은 단지마다 잎이 모인 긴 가지, 오른쪽 위 384×384는 단지 하나의 잎 다발, 오른쪽 아래 384×256은 잎 한 장이다.
물감은 알파로 윤곽을 자르고 밝기만 읽어 가을 빛깔을 새로 입힌다. 그래서 색보다 명암의 분포를 기존 노란 잎 칸에 맞춘다.
"""
import math
import sys
from random import Random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

WIDE, TALL, FINE = 1024, 640, 3  # FINE배로 그려 줄인다
# 밝기(선형)의 분위. 기존 understory.png의 노란 잎 칸에서 쟀다
MARKS = ((0.02, 0.169), (0.10, 0.381), (0.25, 0.487), (0.50, 0.633), (0.75, 0.792), (0.90, 0.835), (0.98, 0.860))


def grain(size, cell, seed):
    """붓물이 고인 듯한 낮은 결. -1~1."""
    rng = np.random.default_rng(seed)
    w, h = size
    small = rng.normal(size=(max(2, h // cell + 2), max(2, w // cell + 2))).astype(np.float32)
    big = np.asarray(Image.fromarray(small).resize((w, h), Image.BICUBIC))
    return np.clip(big / 1.6, -1, 1)


class Page:
    """밝기와 알파만 쌓는 종이."""

    def __init__(self, seed):
        self.size = (WIDE * FINE, TALL * FINE)
        self.tone = np.full(self.size[::-1], 0.5, np.float32)
        self.cover = np.zeros(self.size[::-1], np.float32)
        self.wash = grain(self.size, 26 * FINE, seed) * 0.6 + grain(self.size, 9 * FINE, seed + 1) * 0.4
        self.rng = Random(seed)

    def lay(self, box, mask, tone):
        """작은 조각을 얹는다. 조각이 얹히는 둘레의 아래 잎은 그늘진다."""
        x, y = box
        h, w = mask.shape
        x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, self.size[0]), min(y + h, self.size[1])
        mask, tone = mask[y0 - y:y1 - y, x0 - x:x1 - x], tone[y0 - y:y1 - y, x0 - x:x1 - x]
        under = self.tone[y0:y1, x0:x1]
        self.tone[y0:y1, x0:x1] = under * (1 - mask) + tone * mask
        self.cover[y0:y1, x0:x1] = np.maximum(self.cover[y0:y1, x0:x1], mask)

    def shade(self, box, mask, depth):
        x, y = box
        h, w = mask.shape
        x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, self.size[0]), min(y + h, self.size[1])
        self.tone[y0:y1, x0:x1] *= 1 - depth * mask[y0 - y:y1 - y, x0 - x:x1 - x]

    def leaf(self, at, turn, long, light, notch=None, half=None):
        """잎자루 끝 at에서 turn(위가 0, 오른쪽이 +) 쪽으로 펴진 부채꼴 잎."""
        rng, s = self.rng, FINE
        half = half or math.radians(rng.uniform(50, 66))
        notch = rng.uniform(0.10, 0.42) if notch is None else notch
        phase, wave = rng.uniform(0, 6.28), rng.uniform(0.018, 0.034)
        off = rng.uniform(-0.10, 0.10) * half  # 갈라진 자리가 조금 치우친다
        edge = []
        for i in range(97):
            u = -1 + 2 * i / 96
            a = u * half
            r = 1 + wave * math.sin(9 * a + phase) + wave * 0.6 * math.sin(21 * a + phase * 2.1)
            r *= 1 - 0.17 * max(0.0, (abs(u) - 0.72) / 0.28) ** 2
            r *= 1 - notch * math.exp(-((a - off) / 0.085) ** 2) - notch * 0.22 * math.exp(-((a - off) / 0.24) ** 2)
            edge.append((a, r))
        rim = [(math.sin(a) * r, math.cos(a) * r) for a, r in edge]
        # 옆 가장자리는 잎자루로 오목하게 흘러든다
        left, right = rim[0], rim[-1]
        side = lambda p, t: (p[0] * t - p[0] * 0.20 * math.sin(math.pi * t) * (1 - t * 0.4), p[1] * t + 0.02 * math.sin(math.pi * t))
        poly = [side(left, t) for t in np.linspace(0.02, 0.98, 14)] + rim + [side(right, t) for t in np.linspace(0.98, 0.02, 14)]
        pad = int(long * s * 1.12) + 4
        mask = Image.new("L", (2 * pad, 2 * pad))
        pen = ImageDraw.Draw(mask)
        ct, st = math.cos(turn), math.sin(turn)
        place = lambda x, y: (pad + (x * ct + y * st) * long * s, pad - (y * ct - x * st) * long * s)
        pen.polygon([place(*p) for p in poly], fill=255)
        yy, xx = np.mgrid[0:2 * pad, 0:2 * pad].astype(np.float32)
        lx, ly = (xx - pad) / (long * s), (pad - yy) / (long * s)
        px, py = lx * ct - ly * st, lx * st + ly * ct
        rad, ang = np.hypot(px, py), np.arctan2(px, py)
        # 잎맥은 잎자루에서 갈라져 부챗살로 퍼진다. 바깥으로 갈수록 두 갈래가 는다
        veins = np.maximum(np.cos(ang * 34 + phase) * np.clip(rad * 1.6, 0, 1), np.cos(ang * 68 + phase * 2) * np.clip((rad - 0.45) * 2.2, 0, 1))
        x0, y0 = int(at[0] * s) - pad, int(at[1] * s) - pad
        ix, iy = np.clip(np.arange(x0, x0 + 2 * pad), 0, self.size[0] - 1), np.clip(np.arange(y0, y0 + 2 * pad), 0, self.size[1] - 1)
        wash = self.wash[np.ix_(iy, ix)]
        tone = light + 0.085 * wash - 0.060 * np.clip(veins - 0.55, 0, 1) / 0.45 + 0.095 * np.clip(rad - 0.35, 0, 0.65) - 0.11 * np.clip(0.34 - rad, 0, 0.34) / 0.34
        tone += 0.055 * np.sign(ang - off) * np.clip(1.2 - rad, 0, 1)  # 두 쪽이 조금 접혀 빛을 달리 받는다
        solid = np.asarray(mask, np.float32) / 255
        inner = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.7 * s)), np.float32) / 255
        tone = tone - 0.13 * np.clip(1 - inner, 0, 1) * 1.6
        cast = np.asarray(ImageChops.offset(mask, int(2.4 * s), int(3.4 * s)).filter(ImageFilter.GaussianBlur(3.2 * s)), np.float32) / 255
        self.shade((x0, y0), cast, 0.34)
        self.lay((x0, y0), solid, np.clip(tone, 0.02, 1.0))

    def stalk(self, line, w0, w1, light):
        """가지나 잎자루. 점을 지나는 굽은 선이다."""
        s = FINE
        pts = np.array(line, float)
        t = np.linspace(0, 1, 40)
        k = np.linspace(0, 1, len(pts))
        from numpy.polynomial import polynomial as P
        deg = min(3, len(pts) - 1)
        x, y = P.polyval(t, P.polyfit(k, pts[:, 0], deg)), P.polyval(t, P.polyfit(k, pts[:, 1], deg))
        lo = (int(min(x) * s - 8 * s), int(min(y) * s - 8 * s))
        size = (int((max(x) - min(x)) * s + 16 * s), int((max(y) - min(y)) * s + 16 * s))
        mask = Image.new("L", size)
        pen = ImageDraw.Draw(mask)
        for i in range(39):
            w = (w0 + (w1 - w0) * t[i]) * s
            a, b = (x[i] * s - lo[0], y[i] * s - lo[1]), (x[i + 1] * s - lo[0], y[i + 1] * s - lo[1])
            pen.line((a, b), fill=255, width=max(1, int(w)))
            pen.ellipse((a[0] - w / 2, a[1] - w / 2, a[0] + w / 2, a[1] + w / 2), fill=255)
        self.lay(lo, np.asarray(mask, np.float32) / 255, np.full(size[::-1], light, np.float32))


def cluster(page, at, lean, count, long, petiole, light, span, lift=0.0):
    """단지 하나에서 퍼지는 잎 다발. 뒤쪽 잎부터 얹는다."""
    rng = page.rng
    rows = []
    for i in range(count):
        u = (i + 0.5) / count * 2 - 1
        turn = lean + u * span + rng.uniform(-0.12, 0.12)
        far = petiole * rng.uniform(0.72, 1.18) * (1 + lift * (1 - abs(u)))
        rows.append((rng.random() + 0.35 * (1 - abs(u)), turn, far, long * rng.uniform(0.82, 1.12)))
    for depth, turn, far, size in sorted(rows):
        end = (at[0] + math.sin(turn) * far, at[1] - math.cos(turn) * far)
        mid = (at[0] + math.sin(turn * 0.8) * far * 0.5, at[1] - math.cos(turn * 0.8) * far * 0.5)
        page.stalk([at, mid, end], 3.0, 1.8, 0.56)
        page.leaf(end, turn + rng.uniform(-0.30, 0.30), size, light + 0.20 * (depth - 0.65) + rng.uniform(-0.07, 0.07))


def paint(path):
    page = Page(7321)
    rng = page.rng
    # 긴 가지: 밑의 가운데에서 위로 굽어 오르고 단지가 어긋나게 달린다
    spine = [(320, 640), (327, 524), (312, 392), (322, 258), (334, 152)]
    page.stalk(spine, 9.5, 4.0, 0.15)
    k = np.linspace(0, 1, len(spine))
    from numpy.polynomial import polynomial as P
    fx, fy = P.polyfit(k, [p[0] for p in spine], 3), P.polyfit(k, [p[1] for p in spine], 3)
    spurs = []
    for t, side, reach, count in ((0.13, 1, 150, 5), (0.21, -1, 158, 5), (0.37, 1, 176, 5), (0.44, -1, 172, 5), (0.60, 1, 148, 5), (0.68, -1, 138, 5), (0.82, 1, 84, 4), (1.0, 0, 0, 5)):
        x, y = P.polyval(t, fx), P.polyval(t, fy)
        tip = (x + side * reach, y - reach * 0.36)
        if side:
            page.stalk([(x, y), (x + side * reach * 0.55, y - reach * 0.10), tip], 5.2, 3.2, 0.17)
        spurs.append((t, tip, side * 0.62, count))
    for t, tip, lean, count in spurs:
        cluster(page, tip, lean, count, 97, 33, 0.60 + 0.06 * t, 1.46)
    for t, side in ((0.24, 1), (0.48, -1), (0.70, 1)):  # 가지 앞에 걸친 잎
        x, y = P.polyval(t, fx), P.polyval(t, fy)
        cluster(page, (x, y), side * 0.5, 3, 88, 30, 0.67, 0.95)
    # 단지 하나
    page.stalk([(843, 384), (841, 356), (843, 325)], 10, 8.5, 0.16)
    cluster(page, (843, 326), 0.0, 9, 107, 56, 0.62, 1.40, 1.55)
    cluster(page, (843, 326), 0.05, 4, 100, 34, 0.68, 1.00, 0.9)
    # 잎 한 장
    page.stalk([(832, 640), (838, 606), (830, 574)], 4.6, 3.4, 0.60)
    page.leaf((830, 575), 0.0, 168, 0.66, notch=0.34, half=math.radians(63))

    solid = page.cover > 0.5
    # 명암의 분포를 기존 칸에 맞춘다(순위는 두고 값만 옮긴다)
    for x0, y0, x1, y1 in ((0, 0, 640, 640), (640, 0, 1024, 384), (640, 384, 1024, 640)):
        part = (slice(y0 * FINE, y1 * FINE), slice(x0 * FINE, x1 * FINE))
        on = solid[part]
        values = page.tone[part][on]
        marks = [(q, v) if y1 < 640 or x0 == 0 else (q, 0.66 + 0.42 * (v - 0.633)) for q, v in MARKS]  # 한 장짜리 잎은 고르게
        seen = np.quantile(values, [0.0] + [q for q, _ in marks] + [1.0])
        seen = np.maximum.accumulate(seen + np.arange(len(seen)) * 1e-6)
        page.tone[part] = np.interp(page.tone[part], seen, [marks[0][1] * 0.6] + [v for _, v in marks] + [0.90])
    size = (WIDE, TALL)
    box = lambda a: np.asarray(Image.fromarray(a.astype(np.float32)).resize(size, Image.BOX))
    cover = box(page.cover)
    tone = box(page.tone * page.cover) / np.maximum(cover, 1e-3)
    # 밝기를 노란 잎의 색으로 옮긴다. 선형 밝기 = .31R+.56G+.13B
    dark, warm, pale = np.array([0.30, 0.13, 0.03]), np.array([0.88, 0.47, 0.06]), np.array([1.0, 0.86, 0.34])
    weigh = np.array([0.31, 0.56, 0.13])
    ramp = [(0.0, np.zeros(3)), (float(dark @ weigh), dark), (float(warm @ weigh), warm), (float(pale @ weigh), pale), (1.0, np.ones(3))]
    rgb = np.stack([np.interp(tone, [r[0] for r in ramp], [r[1][c] for r in ramp]) for c in range(3)], -1)
    srgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(np.maximum(rgb, 1e-9), 1 / 2.4) - 0.055)
    out = np.dstack([srgb, cover])
    image = Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    image.save(path, optimize=True)
    for name, (x0, y0, x1, y1) in (("가지", (0, 0, 640, 640)), ("단지", (640, 0, 1024, 384)), ("잎", (640, 384, 1024, 640))):
        a = cover[y0:y1, x0:x1] > 0.36
        l = tone[y0:y1, x0:x1][a]
        print(name, "덮인 몫 %.2f 밝기 %.3f ± %.3f" % (a.mean(), l.mean(), l.std()))


if __name__ == "__main__":
    paint(sys.argv[1])
