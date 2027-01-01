"""수종마다 잎을 다는 법. 수관의 중심(Habit.crowns)과 늘어진 가지(Habit.whips)에 잎판을 붙인다.

잎판의 밑은 늘 잔가지의 마디에 닿는다. 점의 색은 물감이 읽는 뜻 그대로다. R 밝기, G 뭉치마다의 빛깔, B 바람을 타는 몫,
A 잎판 1(느티·서어·버들은 겨울에도 남는 것 1, 지는 것 .66, 늘어진 것 .4와 .11)이고 솔의 덩이와 꽃잎처럼 그물로 빚은 것은 .5보다 작다.
멀어지면 잎판의 수만 준다. 씨앗이 뭉치마다 달라 한 뭉치를 고쳐도 다른 뭉치는 그대로다.
"""
import math
from random import Random

import numpy as np

from grow import SPRAY, TAU, X, Y, Z, clamp, ray, unit, vec

PI = math.pi
# 은행잎 그림판의 세 칸: 긴 가지, 단지의 잎 다발, 잎 한 장. 값의 차례는 SPRAY와 같다
GINKGO = {"shoot": (0, 0, 640, 640, 320, 1024, 640), "spur": (640, 0, 1024, 384, 843, 1024, 640), "leaf": (680, 400, 984, 640, 832, 1024, 640)}


def dress(skin):
    how = {"pine": pine, "birch": birch, "gold": ginkgo, "zelkova": tuft, "hornbeam": tuft, "willow": tuft}.get(skin.kind, broad)
    for i, (p, size, az, tilt, light, limb, k) in enumerate(skin.h.crowns):
        skin.held = limb.r[k]
        how(skin, p, size, az, tilt, light, Random(skin.h.seed + i * 3467 + 73103).uniform)
    hang = {"willow": tassels, "cherry": blossoms}.get(skin.kind)
    for i, (p, size, az, fall, light, limb, k) in enumerate(skin.h.whips):
        skin.held = limb.r[k]
        hang(skin, p, size, az, fall, light, Random(skin.h.seed + i * 211 + 40257).uniform)


def card(skin, base, tip, width, roll, normal, key, hue, cell=None, bow=0.0, back=False, wind=(0.0, 1.0)):
    """그림판 한 칸을 밑에서 끝으로 세운다. 밑의 가운데가 잔가지에 닿는다."""
    x0, y0, x1, y1, root, wide, tall = cell or SPRAY[skin.kind]
    way = unit(tip - base)
    flat = unit(np.cross(way, Y if abs(way[1]) < 0.95 else Z))
    front = np.cross(flat, way)
    across = flat * math.cos(roll) + front * math.sin(roll)
    front = np.cross(across, way)
    sheet = skin.leaf
    for t in (0.0, 0.52, 1.0) if abs(bow) > 1e-3 else (0.0, 1.0):
        mid = base + (tip - base) * t + front * math.sin(PI * t) * bow
        for x in (x0, x1):
            s = (x - root) / (x1 - x0) * (-1 if back else 1)
            n = unit(normal + across * 0.42 * s + way * 0.22 * t)
            k = sheet.add(mid + across * s * width, n, x / wide, (y1 + (y0 - y1) * t) / tall, key + 0.17 * t, hue, wind[0] + (wind[1] - wind[0]) * t)
        if t:
            sheet.quad(k - 3, k - 1, k, k - 2)


def twig(skin, at, r, held=None):
    """잎 뭉치 속의 잔가지. held는 밑이 붙은 가지의 굵기이고, 적지 않으면 뭉치를 든 마디의 굵기다. 그보다 굵게 시작하지 않는다."""
    slim = min(1.0, 0.85 * (held or skin.held) / r[0])
    r = [v * slim for v in r]
    skin.tube(*soften([np.asarray(p) for p in at], r), bare=True)
    return r


def soften(at, r):
    """한 마디에서 60도 넘게 꺾인 데를 두 마디로 나눈다."""
    out, thick = [at[0]], [r[0]]
    for i in range(1, len(at) - 1):
        a, b = at[i] - at[i - 1], at[i + 1] - at[i]
        if float(unit(a) @ unit(b)) > 0.5:
            out.append(at[i])
            thick.append(r[i])
            continue
        cut = 0.35 * min(math.sqrt(float(a @ a)), math.sqrt(float(b @ b)))
        out += [at[i] - unit(a) * cut, at[i] + unit(b) * cut]
        thick += [r[i], r[i]]
    return out + [at[-1]], thick + [r[-1]]


# ---- 솔 ---------------------------------------------------------------------

def pine(skin, p, s, a, tilt, key, f):
    hue = f(0.03, 0.97)
    if skin.lod == 2:
        for i in range(3):
            u = ray(a + (i - 1) * 2.09)
            card(skin, p, p + s * (u * 1.16 + Y * (0.52 + tilt + (i % 2) * 0.16)), s * 1.78, 0.8 if i % 2 else -0.6, unit(Y + u * 0.69), key + f(-0.19, 0.07), hue)
        return
    axes = []
    for j in range(5):
        az = a + TAU * j / 5 + f(-0.25, 0.25)
        arch, far = f(-0.1, 0.13), f(0.49, 0.81)
        tip = p + s * (ray(az) * far + Y * (tilt + 0.18 + arch))
        base = p + s * (ray(az + f(-0.32, 0.32)) * far * 0.53 + Y * (tilt * 0.6 + 0.09 + arch))
        axes.append((base, tip, az, arch))
    for base, tip, az, arch in axes:
        u = ray(az)
        if skin.lod == 1:
            twig(skin, [p, base], [0.02, 0.009])
            for i in range(3):
                aim = ray(az + (i - 1) * 0.84)
                reach = tip + s * (aim * 0.64 + Y * (0.46 + 0.17 * (i == 1)))
                card(skin, base, reach, s * 0.98, (-0.69, 0.06, 0.64)[i], unit(Y + aim * 0.73), key + f(-0.18, 0.06), hue)
            continue
        slim = min(1.0, 0.85 * skin.held / (0.018 * s))
        for k in range(3):
            delta = (k - 1) * 0.99 + f(-0.22, 0.23)
            anchor = base if k == 0 else tip
            point = anchor + s * (ray(az + delta) * f(0.12, 0.23) + Y * f(0.068, 0.183))
            if k == 1:  # 가운데 것은 끝에서 그대로 이어진다
                twig(skin, [p, base, tip, point], [0.018 * s, 0.010 * s, 0.006 * s, 0.003])
            else:
                twig(skin, [anchor, point], [0.006, 0.003], (0.010 if k == 0 else 0.006) * s * slim)
            for t in range(3):
                angle = az + delta + (t - 1) * 0.79 + f(-0.48, 0.48)
                pitch = (0.51, 1.04, 0.21)[t] + f(-0.18, 0.18)
                aim = ray(angle)
                long = s * f(0.36, 0.58)
                card(skin, point, point + long * (aim * math.cos(pitch) + Y * math.sin(pitch)), long * f(1.17, 1.46),
                     (-0.74, 0.06, 0.69)[t] + f(-0.41, 0.4), unit(Y * 0.84 + aim * 0.67 + u * 0.49), key + 0.077 * t + 0.27 * arch + f(-0.23, -0.03), hue, back=t == 2)
            if k == 1:
                pad(skin, point, az + delta, s * 0.91, key, hue, 0.35 * arch)
                phase = az + delta + f(-0.36, 0.27)
                pole, sweep = ray(phase), ray(phase + PI * 0.5)
                for n in range(8):
                    d = (n - 3.5) * 0.216 + f(-0.09, 0.09)
                    way = s * f(0.286, 0.479) * (pole * (0.869 + abs(d) * 0.248) + Y * (0.72 - 0.331 * abs(d)) + sweep * d)
                    needle(skin, point + pole * s * f(0.068, 0.086) + sweep * d * s * 0.184 + Y * s * 0.155, way, unit(sweep + pole * f(-0.36, 0.36)),
                           s * f(0.023, 0.045), key + f(-0.02, 0.37), hue, unit(Y + pole * 0.66 + sweep * d))


def pad(skin, p, az, size, key, hue, bias):
    """솔잎을 받치는 낮은 덩이. 눈이 얹히는 윗면이 된다."""
    sheet, d, side, uv = skin.leaf, ray(az), ray(az + PI * 0.5), (0.113, 0.125)
    rise = 0.254 + bias + 0.047 * math.sin(az * 3.1)
    rim = ((-0.025, -0.59, 0.004), (0.419, -0.271, -0.042), (0.547, -0.086, -0.072), (0.395, 0.116, -0.11),
           (0.397, 0.477, -0.126), (-0.077, 0.493, -0.143), (-0.349, 0.093, -0.055), (-0.30, -0.254, 0.008))
    top = sheet.add(p + size * (d * 0.086 + Y * (rise + 0.16)), unit(Y + 0.18 * d), *uv, key + 0.17, hue, 0.43, 0.15)
    for x, z, y in rim:
        edge = d * x + side * z
        sheet.add(p + size * (edge * 0.546 + d * 0.06 + Y * (rise + 0.082 + y * 0.53)), unit(Y + edge * 0.49), *uv, key + 0.144, hue, 0.34, 0.15)
        sheet.add(p + size * (edge + Y * (rise + y)), unit(Y * 0.347 + edge), *uv, key - 0.047, hue, 0.31, 0.109)
    foot = sheet.add(p - Y * size * 0.03, unit(Y + d * 0.75), *uv, key - 0.28, hue, 0.0, 0.062)
    for i in range(len(rim)):
        a, b = top + i * 2 + 1, top + (i + 1) % len(rim) * 2 + 1
        sheet.order += (top, a, b)
        sheet.quad(a, a + 1, b + 1, b)
        sheet.order += (foot, b + 1, a + 1)


def needle(skin, base, way, side, width, key, hue, n):
    mid = base + way * 0.44 + side * 0.52 * width
    k = len(skin.leaf.rows)
    for p, light in ((base, key - 0.15), (mid + side * width, key), (base + way, key + 0.16), (mid - side * width, key + 0.07)):
        d = p - base
        skin.leaf.add(p, n, 0.113 + 0.062 * d[0], 0.125 + 0.062 * d[2], light, hue, d[1] * 2.48, 0.30)
    skin.leaf.quad(k, k + 1, k + 2, k + 3)


# ---- 참나무, 벚나무, 단풍나무 ---------------------------------------------------------

def broad(skin, p, s, a, tilt, key, f):
    maple, cherry = skin.kind == "maple", skin.kind == "cherry"
    hue = f(0.08, 0.98)
    bud = Random(87 + int(hue * 1e7)).uniform
    if skin.lod == 2:
        for i in range(2):
            u = ray(a + (i - 0.5) * 2.08)
            card(skin, p, p + unit(u + Y * (tilt + 0.42 + f(-0.33, 0.24))) * s * 1.3, 2.02 * s, (1.27, -0.8)[i], unit(u * 0.7 + Y), key + f(-0.12, 0.0), hue)
        return
    shoots = []
    for j in range(5):
        az = a + (j - 2.0) * 0.94 + f(-0.28, 0.19)
        slope = tilt + (f(-0.69, 0.28) if maple else f(-0.38, 0.67))
        way, far = unit(ray(az) + Y * slope), f(0.40, 0.74) * s
        knee = p + way * far * 0.51 + ray(az + 1.57) * f(-0.085, 0.09) * s + Y * (0.075 if maple else 0.03) * s
        shoots.append((az, p + way * far, knee, slope))
    for j, (az, tip, knee, slope) in enumerate(shoots):
        if skin.lod == 1:
            twig(skin, [p, knee], [0.019, 0.008])
            for k in range(2):
                aim = ray(az + 0.72 * k)
                card(skin, p if k == 0 else knee, tip + s * (aim * 0.62 + Y * (tilt * 0.23 + 0.48 - 0.68 * k)), s * 1.07, f(0.3, 1.41) if k else f(-1.48, -0.52),
                     unit(Y + aim * 0.63), key + 0.13 * slope + f(-0.26, 0.08), hue)
            continue
        for k in range(2):
            anchor = knee if k == 0 else tip
            angle = az + (0.93 if k == 0 else -0.72) + f(-0.31, 0.31)
            point = anchor + s * (ray(angle) * f(0.095, 0.21) + Y * f(-0.15, 0.17))
            if k == 0:
                twig(skin, [anchor, point], [0.006, 0.002], 0.009)
            else:  # 가지의 끝에서 그대로 이어진다
                twig(skin, [p, knee, tip, point], [0.0114, 0.009, 0.006, 0.003])
            for i in range(3):
                phi = angle + (i - 1) * 1.19 + f(-0.58, 0.51)
                pitch = slope * 0.32 + f(-0.647, 0.617) + (0.133 if cherry else -0.04)
                long = s * f(0.55, 0.743)
                card(skin, point, point + long * unit(ray(phi) + Y * pitch), long * f(1.04, 1.41), f(-0.36, 0.39) + (i - 1) * 0.99,
                     unit(Y * 0.85 + ray(phi) * 0.72 + ray(az) * 0.46), key + 0.16 * slope + f(-0.23, 0.10), hue, bow=0.064 * long if k == 0 else 0.0, back=i == 1)
            if cherry and k == 1 and j == 2:
                flowers(skin, point, az, s, key, hue, bud)
            if maple and k == 1 and j % 2 == 1:
                for i in range(2):
                    theta = angle - 0.63 + i * 1.26
                    side, pitch = ray(theta + PI * 0.5), f(-1.37, 0.11)
                    way, n = unit(ray(theta) + Y * pitch), unit(Y - pitch * ray(theta))
                    width, t = f(0.107, 0.173) * (0.35 + 0.70 * s), f(-1.15, 1.15)
                    tip_ = point + way * s * (0.42 + 0.136 * i)
                    twig(skin, [point, tip_], [0.003, 0.0015])
                    palm(skin, tip_, way, side * math.cos(t) + n * math.sin(t), width, key + f(0.01, 0.38), hue, n * math.cos(t) - side * math.sin(t))


def flowers(skin, point, az, s, key, hue, bud):
    """바깥 가지 끝에 빚은 벚꽃 둘."""
    way = unit(ray(az) + Y * bud(-0.46, 0.32))
    knot, side = point + way * s * 0.36, ray(az + PI * 0.5)
    twig(skin, [point, knot], [0.003, 0.002])
    for turn in (-1, 1):
        end = knot + s * (way * bud(0.19, 0.30) + side * 0.111 * turn + Y * 0.055 * turn)
        twig(skin, [knot, end], [0.002, 0.001])
        bloom(skin, end, unit(way + side * turn * 0.271 + Y * bud(-0.51, 0.22)), bud(0.0, 2.0), 0.081 * bud(0.78, 1.22) * (0.35 + 0.8 * s), key + 0.11, hue)


def bloom(skin, base, normal, spin, size, key, hue, wind=1.0):
    sheet, uv = skin.leaf, (0.698, 0.139)
    side = unit(np.cross(normal, Y if abs(normal[1]) < 0.957 else X))
    up = np.cross(side, normal)
    hub = sheet.add(base, normal, *uv, key - 0.43, hue, 0.0, 0.39)
    for t in range(5):
        phi = spin + TAU * t / 5
        for j, (off, far) in enumerate(((-0.613, 0.29), (-0.356, 0.912), (-0.142, 1.0), (0.0, 0.854), (0.216, 0.987), (0.364, 0.902))):
            angle = phi + off
            way = math.cos(angle) * side + math.sin(angle) * up
            far *= 1 + 0.096 * math.cos(phi + 0.827)
            sheet.add(base + size * far * (way + normal * (0.124 + 0.087 * math.cos(angle * 2))), unit(normal - 0.32 * way), *uv,
                      key + 0.098 + 0.05 * math.cos(phi), hue, 0.49 * far * wind, 0.39)
            sheet.order += (hub, hub + 1 + t * 6 + j, hub + 1 + (t * 6 + j + 1) % 30)


def palm(skin, base, way, side, size, key, hue, n):
    """아홉 갈래로 접힌 단풍잎 한 장."""
    sheet, uv = skin.leaf, (0.16, 0.762)
    k = sheet.add(base, n, *uv, key - 0.21, hue, 0.0, 0.36)
    for j in range(19):
        u = (j - 9) / 9
        a = u * 2.29
        far = 0.33 if j in (0, 18) else (1 - 0.39 * abs(u)) * (1.0 if j % 2 else 0.429)
        sheet.add(base + size * far * (way * math.cos(a) + side * math.sin(a) - n * abs(u) * 0.19), unit(n + side * 0.74 * u), *uv, key + 0.1 * math.sin(a), hue, 0.28 * far, 0.36)
        if j:
            sheet.order += (k, k + j, k + j + 1)


def blossoms(skin, p, s, az, fall, key, f):
    """처진 벚가지 세 줄. 활처럼 나갔다가 곧게 떨어지는 가는 가지를 따라 꽃판이 이어 겹친다."""
    hue = f(0.08, 0.98)
    for i in range(3):
        side = az + (i - 1) * 1.15 + f(-0.25, 0.25)
        long = fall * f(0.74, 1.08) * (1.0 if i == 1 else 0.86)
        out = s * f(0.30, 0.52)
        line = [p + ray(side) * out * a + Y * (0.10 * s * b - long * c) for a, b, c in ((0, 0, 0), (0.78, 0.7, 0.10), (1.0, 0, 0.40), (1.07, 0, 0.72), (1.12, 0, 1.0))]
        n = unit(Y * 0.7 + ray(side))
        if skin.lod == 2:
            if i < 2:
                card(skin, line[0], line[-1] - Y * long * 0.06, s * 1.34, f(-0.5, 0.5) + i * 1.3, n, key + f(-0.12, 0.0), hue, wind=(0.1, 1.0))
            continue
        if skin.lod == 1:
            twig(skin, [line[0], line[2], line[4]] if i == 1 else [line[0], line[2]], [0.012, 0.008, 0.004][:3 if i == 1 else 2])
            for k, (a, b) in enumerate(((0, 2), (2, 4))):
                card(skin, line[a], line[b] - Y * 0.14 * long, s * 0.98, f(-0.4, 0.4) + k * 1.2 + i, n, key + f(-0.16, 0.04) - 0.05 * k, hue, wind=(0.2 * k + 0.1, 0.6 + 0.4 * k))
            continue
        twig(skin, line, [0.0056, 0.005, 0.004, 0.003, 0.0015])
        for k in range(4):  # 가지를 따라 겹쳐 내리는 꽃판
            way = line[k + 1] - line[k]
            size = max(0.46 * s, float(np.linalg.norm(way)) * 1.28)
            card(skin, line[k], line[k] + unit(way - Y * 0.1) * size, size * f(0.86, 1.06), f(-1.3, 1.3), n, key + f(-0.14, 0.10) - 0.03 * k, hue, wind=(0.1 + 0.2 * k, 0.3 + 0.22 * k))
            if k:
                aim = ray(side + f(0.6, 1.9) * (1 if (k + i) % 2 else -1))
                reach = s * f(0.42, 0.56)
                card(skin, line[k], line[k] + reach * unit(aim * 0.8 - Y * f(0.5, 0.95)), reach * f(1.0, 1.25), f(-0.9, 0.9), unit(Y * 0.8 + aim * 0.8), key + f(-0.12, 0.14), hue, wind=(0.1 + 0.2 * k, 0.3 + 0.2 * k))
        if i == 1:
            bloom(skin, line[3] + ray(side) * s * 0.11, unit(ray(side) - Y * 0.25), f(0, 2), 0.075 * f(0.85, 1.2), key + 0.12, hue, 0.8)


# ---- 은행나무 ------------------------------------------------------------------

def ginkgo(skin, p, s, a, tilt, key, f):
    """단지마다 부채꼴 잎 다발을 단다. 가지를 따라 다발이 이어지므로 뭉치 하나는 작고 둥글다."""
    hue = f(0.08, 0.98)
    if skin.lod == 2:
        for i in range(2):
            u = ray(a + (i - 0.5) * 2.2)
            card(skin, p - u * 0.10 * s, p + unit(u + Y * (tilt + 0.34 + f(-0.25, 0.25))) * s * 1.22, 1.72 * s, (1.1, -0.85)[i], unit(u * 0.7 + Y), key + f(-0.12, 0.0), hue, GINKGO["shoot"])
        return
    count = 5 if skin.lod == 0 else 4
    for j in range(count):
        az = a + TAU * (j - (count - 1) / 2) / (count + 0.6) + f(-0.25, 0.25)
        slope = tilt + f(-0.45, 0.75)
        way = unit(ray(az) + Y * slope)
        spur = p + way * s * f(0.30, 0.52)
        if skin.lod == 1:
            twig(skin, [p, spur], [0.016, 0.007])
            for k in range(2):
                aim = unit(ray(az + (0.9 if k else -0.35)) + Y * (slope * 0.5 + (0.25 if k else -0.35)))
                card(skin, p if k == 0 else spur, (p if k == 0 else spur) + aim * s * (1.02 if k == 0 else 0.84), s * (1.0 if k == 0 else 0.90),
                     f(-0.7, 0.7) + k * 1.2, unit(Y + ray(az) * 0.63), key + 0.12 * slope + f(-0.22, 0.06), hue, GINKGO["shoot" if k == 0 else "spur"])
            continue
        mid = p + (spur - p) * 0.55 + Y * 0.03 * s
        twig(skin, [p, mid, spur], [0.0112, 0.009, 0.006])
        for k in range(4):  # 단지의 잎 다발
            turn = az + (k - 1.5) * 0.95 + f(-0.3, 0.3)
            aim = unit(ray(turn) + Y * (slope * 0.35 + f(-0.75, 0.55)))
            long = s * f(0.44, 0.60)
            base = spur if k < 3 else mid
            card(skin, base, base + aim * long, long * f(1.02, 1.28), f(-0.5, 0.5) + (k - 1) * 0.8, unit(Y * 0.85 + ray(turn) * 0.72), key + 0.14 * slope + f(-0.22, 0.08), hue, GINKGO["spur"])
        for k in range(5):  # 바깥에 한 장씩 보이는 잎. 잎자루가 길어 조금 늘어진다
            turn = az + (k - 2) * 0.72 + f(-0.35, 0.35)
            aim = unit(ray(turn) + Y * f(-0.95, 0.45))
            base = spur + aim * s * f(0.10, 0.26)
            twig(skin, [spur, base], [0.004, 0.0015], 0.006)
            long = f(0.135, 0.190) * (0.55 + 0.45 * s)
            card(skin, base, base + unit(aim - Y * 0.25) * long, long * 1.12, f(-1.2, 1.2), unit(Y * 0.7 + aim), key + f(-0.05, 0.26), hue, GINKGO["leaf"], wind=(0.5, 1.0))


# ---- 느티나무, 서어나무, 버드나무 -----------------------------------------------------

def strip(skin, base, tip, roll, width, normal, light, hue, bow=0.0, hung=False, first=True):
    """물감이 잎을 그리는 네모 판. 밑의 가운데가 가지에 닿는다."""
    way = unit(tip - base)
    flat = unit(np.cross(way, Y if abs(way[1]) < 0.94 else X))
    front = np.cross(flat, way)
    across = flat * math.cos(roll) + front * math.sin(roll)
    front = np.cross(across, way)
    for t in (0.0, 0.49, 1.0) if bow else (0.0, 1.0):
        mid = base + (tip - base) * t + front * bow * math.sin(PI * t)
        for u in (-0.5, 0.5):
            k = skin.leaf.add(mid + u * across * width, unit(normal + across * u * 0.65 + way * 0.189 * t), u + 0.5, t, light + 0.13 * t, hue, t,
                              (0.4 if first else 0.11) if hung else (1.0 if first else 0.66))
        if t:
            skin.leaf.quad(k - 3, k - 2, k, k - 1)


def tuft(skin, p, s, a, tilt, key, f):
    s *= {"zelkova": 1.124, "hornbeam": 1.228, "willow": 1.089}[skin.kind]
    hue, tips = f(0.08, 0.955), []
    for i in range(3):
        phi = a + (i - 1) * 2.086 + f(-0.181, 0.194)
        u = ray(phi)
        slope = tilt + (0.16, 0.565, -0.181)[i] + f(-0.319, 0.248)
        tip = p + unit(u + Y * slope) * s * f(1.214, 1.346)
        strip(skin, p, tip, (0.946, -1.23, 0.037)[i] + f(-0.288, 0.216), s * f(1.677, 1.783), unit(Y + u * 0.779), key + f(-0.082, 0.054), hue)
        tips.append((phi, u, slope, tip))
    if skin.lod == 2:
        return
    for i, (az, u, pitch, tip) in enumerate(tips):
        edge = az + 1.013
        shoulder = unit(ray(edge) + Y * (pitch * 0.471 + f(-0.116, 0.413)))
        strip(skin, p, p + shoulder * s * 1.065, (0.121, 0.938, -0.737)[i], s * 1.262, unit(Y + ray(edge) * 0.728), key - 0.009, hue, first=False)
        if skin.lod == 1:
            continue
        base, mid = p + (tip - p) * 0.501, p + (tip - p) * 0.297
        twig(skin, [p, mid, base], [0.014 * s, 0.011 * s, 0.004])
        for k in range(6):
            root = base if k > 1 else mid
            phi = az + (k - 2.37) * 0.696 + f(-0.44, 0.36)
            long = s * f(0.481, 0.716)
            strip(skin, root, root + unit(ray(phi) + Y * (pitch * 0.476 + f(-0.61, 0.547))) * long, (-1.18, 0.32, 1.21, -0.19, 0.817, -0.36)[k] + f(-0.4, 0.39),
                  long * f(1.1, 1.443), unit(Y + ray(phi) * 0.68 + u * 0.36), key + f(-0.172, 0.081), hue, bow=long * 0.111 if k == 1 else 0.0, first=False)


def tassels(skin, p, s, az, fall, key, f):
    """버들의 늘어진 가지 세 줄."""
    hue, across = f(0.08, 0.955), ray(az + PI * 0.5)
    for i in range(3):
        off = (0.0, -0.771, 0.696)[i]
        end = p + s * ray(az + off) * f(0.263, 0.54) + across * s * off * 0.624
        long = fall * f(0.723, 1.235)
        swing = ray(az + f(-1.31, 1.24)) * s * 0.198
        pole = p + (end - p) * 0.67 + Y * 0.189
        low = end + swing - Y * long
        n = unit(Y + ray(az + off) * 0.73)
        strip(skin, p, low, (0.916, -0.633, 0.13)[i] + 0.19 * off, s * 1.113, n, key - 0.086, hue, hung=True)
        if skin.lod == 2:
            continue
        if skin.lod == 1:
            twig(skin, [p, pole], [0.012, 0.005])
        strip(skin, pole, pole + (low - pole) * 0.964, (-0.468, 0.87, -0.893)[i] + 0.41 * off, s * 0.835, n, key - 0.116, hue, bow=0.183 * s, hung=True, first=False)
        if skin.lod == 1:
            continue
        tip = pole + (low - pole) * 0.493 + swing * 0.31
        over = pole + ray(az + off) * 0.16 * s  # 활처럼 넘어가는 마루. 여기서부터 아래로 휘어 내린다
        twig(skin, [p, pole, 0.25 * pole + 0.5 * over + 0.25 * tip, tip], [0.0058, 0.005, 0.0045, 0.003])
        strip(skin, tip, low + across * (i - 1) * 0.177, (-0.233, 1.37, 0.319)[i], s * 0.71, n, key - 0.014, hue, bow=0.13 * s, hung=True, first=False)


# ---- 자작 ---------------------------------------------------------------------

def birch(skin, p, s, a, tilt, key, f):
    def leaf(base, az, pitch, size, tint, roll):
        axis = ray(az)
        way = unit(axis + Y * pitch)
        x0, y0, x1, y1, root, wide, tall = SPRAY["birch"]
        front = Z if abs(way[1]) > 0.75 else Y
        flat = unit(np.cross(way, front))
        over = np.cross(flat, way)
        across = math.cos(roll) * flat + math.sin(roll) * over
        over = np.cross(across, way)
        n = unit(axis * f(0.61, 0.95) + Y * f(0.54, 1.4))
        width, hue, wind = size * f(0.97, 1.22), f(0.21, 0.97), f(0.06, 0.98)
        for t in (0.0, 0.5, 1.0) if skin.lod == 0 else (0.0, 1.0):
            mid = base + way * size * t + over * math.sin(PI * t) * 0.088 * size * (skin.lod == 0)
            for sign, x in ((-1, x0), (1, x1)):
                k = skin.leaf.add(mid + across * width * ((x - root) / (x1 - x0)), unit(n + across * 0.13 * sign), x / wide, (y1 + (y0 - y1) * t) / tall, tint, hue, wind)
            if t:
                skin.leaf.quad(k - 3, k - 1, k, k - 2)

    if skin.lod == 2:
        for j in (-1, 1):
            leaf(p - 0.25 * ray(a) * s, a + j * 0.58, tilt + 0.02, 1.50 * s, 0.35 + 0.45 * key, j * 1.14)
        return
    if skin.lod == 1:
        for j in range(6):
            leaf(p, a + (j - 2.5) * 0.57, tilt + f(-0.68, 0.64), 1.01 * s, clamp(key + f(-0.25, 0.25)), f(-1.28, 1.28))
        return
    for j in range(4):
        az = a + (j - 1.5) * 0.85 + f(-0.24, 0.24)
        arm = unit(ray(az) + Y * (tilt + f(-0.6, 0.6))) * f(0.42, 0.82) * s
        line = [p + arm * t + Y * (0.115 * s * math.sin(PI * t)) for t in (0.0, 0.22, 0.47, 0.74, 1.0)]
        thick = twig(skin, line, [0.014, 0.011, 0.008, 0.005, 0.002])
        for k, origin in enumerate(line[1:]):
            swing = -1 if (k + j) % 2 == 0 else 1
            b = az + f(0.65, 1.28) * swing
            pitch = tilt + f(-0.40, 0.41)
            spur = origin + unit(ray(b) + Y * pitch) * 0.186 * s
            twig(skin, [origin, spur], [0.0046, 0.001], thick[k + 1])
            for off in (-0.6, 0.6):
                leaf(spur, b + off, pitch + f(-0.38, 0.36), f(0.36, 0.60) * s, clamp(key - 0.2 + 0.16 * k), swing * off + 0.38)
        leaf(line[-1], az, f(-0.37, 0.7), 0.55 * s, clamp(key + 0.3), f(-1.25, 1.25))
