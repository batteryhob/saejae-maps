"""L의 불탄 사면에 농묵과 주홍을 긋는다. 결과는 art/shared/season/dusk/ink_l.res 한 장이다(R 농묵, G 옅은 먹, B 그 획에 실린 주홍. 0.5 m 칸).

  python3 tools/woodland/scroll.py <저장소 밖 폴더>            폴더에 그림과 ink_l.res를 만든다. 저장소는 바꾸지 않는다
  python3 tools/woodland/scroll.py <저장소 밖 폴더> --write    art/에도 넣는다

지형 높이와 길은 게임을 열어 읽고(scroll.gd), 구역의 테두리는 burn.gd의 ZONE을 그대로 읽는다. 둘 가운데 하나라도 바뀌면 다시 긋는다.
붓은 비탈의 낙수선을 따라 능선에서 발치로 간다. 주홍은 먹과 다른 주사위를 굴리므로 주홍만 고쳐도 먹은 비트까지 그대로다.
numpy 2.3, scipy 1.17에서 약 100초 걸린다. PATH의 godot이 4.7.2여야 한다.
"""
import json, math, re, shutil, subprocess, sys, time
from pathlib import Path
import numpy as np
from scipy import ndimage as nd
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve(); ROOT = HERE.parents[2]; DUSK = ROOT / "art/shared/season/dusk"
if len(sys.argv) < 2 or sys.argv[1].startswith("-"): sys.exit(__doc__)
OUT = Path(sys.argv[1]).resolve(); OUT.mkdir(parents=True, exist_ok=True)
if ROOT in OUT.parents or OUT == ROOT: sys.exit("결과 폴더는 저장소 밖에 둔다")
def engine(*args):
    done = subprocess.run(["godot", "--headless", "--path", str(ROOT), "--script", str(HERE.with_suffix(".gd")), "--", *map(str, args)], capture_output=True, text=True)
    said = [n for n in (done.stdout + done.stderr).splitlines() if n.startswith("SCROLL") or "ERROR" in n]; print("\n".join(said))
    if done.returncode or not said or "ERROR" in "".join(said): sys.exit("엔진이 멈췄다")
if not (OUT / "land.f32").exists(): engine("read", "l", OUT)
d = json.loads((OUT / "plan.json").read_text()); fx, fz, w, h = d["frame"]; w, h = int(w), int(h)
land = np.fromfile(OUT / "land.f32", "<f4").reshape(h, w)
POLY = json.loads(re.search(r'const ZONE := \{"l": (\[\[.*?\]\])\}', (DUSK / "burn.gd").read_text(), re.S).group(1))

P = .5 # 칸(m)
W, H = int(w * 2 / P), int(h * 2 / P)
rng = np.random.default_rng(12)

def bilinear(a, step):
    H0, W0 = a.shape
    def f(x, z):
        u = np.clip((np.asarray(x) - fx) / step - .5, 0, W0 - 1.001); v = np.clip((np.asarray(z) - fz) / step - .5, 0, H0 - 1.001)
        i, j = u.astype(int), v.astype(int); s, t = u - i, v - j
        return (a[j, i] * (1 - s) + a[j, i + 1] * s) * (1 - t) + (a[j + 1, i] * (1 - s) + a[j + 1, i + 1] * s) * t
    return f
tall = bilinear(land, 2)
calm = nd.gaussian_filter(land, 2.6) # 큰 비탈의 꼴만 남긴 높이. 붓은 잔돌을 따라 떨지 않는다
gz_, gx_ = np.gradient(calm, 2.)
gradx, gradz = bilinear(gx_, 2), bilinear(gz_, 2)
fine_z, fine_x = np.gradient(nd.gaussian_filter(land, .7), 2.); steep = np.hypot(fine_x, fine_z); steepness = bilinear(steep, 2)

im = Image.new("L", (W, H), 0); ImageDraw.Draw(im).polygon([((x - fx) / P, (z - fz) / P) for x, z in POLY], fill=1); zone = np.array(im) > 0
inside = nd.distance_transform_edt(zone) * P; outside = nd.distance_transform_edt(~zone) * P
edge = np.where(zone, inside, -outside).astype(np.float32); depth = bilinear(edge, P) # 구역 안쪽으로 들어간 거리(m)
# 길까지의 거리. 구역 안의 곁골 길(l_den)도 밝은 여백을 지킨다
road = Image.new("L", (W, H), 255); dr = ImageDraw.Draw(road)
for f in d["floors"]:
    if "pts" in f: dr.line([((p[0] - fx) / P, (p[2] - fz) / P) for p in f["pts"]], fill=0, width=1)
    elif f["id"] == "l_p1": dr.polygon([((p[0] - fx) / P, (p[1] - fz) / P) for p in f["poly"]], fill=0)
lane_ = (nd.distance_transform_edt(np.array(road)) * P).astype(np.float32); lane = bilinear(lane_, P)

# 능선에서 온 거리와 발치까지의 거리. 이웃 가운데 가장 높은 칸을 따라 오른다
def climb(sign):
    a = calm * sign; best = np.full(a.shape, -1e9); to = np.zeros(a.shape + (2,), int); jj, ii = np.mgrid[0:h, 0:w]
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            if dj == di == 0: continue
            j = np.clip(jj + dj, 0, h - 1); i = np.clip(ii + di, 0, w - 1); g = (a[j, i] - a) / math.hypot(dj, di) / 2; on = g > best
            best = np.where(on, g, best); to[..., 0] = np.where(on, j, to[..., 0]); to[..., 1] = np.where(on, i, to[..., 1])
    go = best > (.10 if sign > 0 else .16); j, i = jj.copy(), ii.copy(); run = np.zeros(a.shape); alive = go.copy()
    for _ in range(260):
        nj = np.where(alive, to[j, i, 0], j); ni = np.where(alive, to[j, i, 1], i)
        run += np.where(alive, np.sqrt((2 * np.hypot(nj - j, ni - i)) ** 2 + (calm[nj, ni] - calm[j, i]) ** 2), 0); j, i = nj, ni; alive &= go[j, i]
        if not alive.any(): break
    return run
above, below = climb(1), climb(-1); part = nd.gaussian_filter(above / np.maximum(above + below, 1.), 1.2); fall = bilinear(part, 2); runup = bilinear(above, 2); rundown = bilinear(below, 2)

# ---- 붓 ----
soft = nd.gaussian_filter(rng.standard_normal((96, 1024)), (1.1, 10), mode="wrap"); soft /= soft.std()   # 털의 결. 세로로 길다
broad = nd.gaussian_filter(rng.standard_normal((96, 1024)), (5, 26), mode="wrap"); broad /= broad.std()
lz_, lx_ = np.gradient(nd.gaussian_filter(lane_, 6.), P); lanex, lanez = bilinear(lx_, P), bilinear(lz_, P)
rough = bilinear(nd.gaussian_filter(steep, .8), 2)
low8 = nd.gaussian_filter(land, 5.5) - nd.gaussian_filter(land, 1.6); hollow = bilinear(np.clip(low8 / 2.2, -1.6, 1.6), 2) # 골은 +, 등은 -
def way(x, z):
    a, b = -gradx(x, z), -gradz(x, z); n = np.hypot(a, b); return a, b, n
def flow(x, z, u, v):
    """붓이 가는 쪽. 비탈에서는 낙수선, 발치의 평지에서는 길과 나란한 쪽으로 눕는다"""
    a, b, n = way(x, z); w_ = float(np.clip((n - .14) / .30, 0, 1)); w_ = w_ * w_ * (3 - 2 * w_)
    p, q = -float(lanez(x, z)), float(lanex(x, z)); m = math.hypot(p, q)
    if m < 1e-4: p, q, m = .915, .403, 1.
    if p * u + q * v < 0: p, q = -p, -q
    n = max(n, 1e-6); a, b = a / n * w_ + p / m * (1 - w_), b / n * w_ + q / m * (1 - w_); q = max(math.hypot(a, b), 1e-6); return a / q, b / q, n
def trace(x, z, long, up=0., least=.0, turn=None):
    """비탈을 따라 흐르는 가운데 줄. 1 m씩 나아간다. least보다 누운 땅에 닿으면 먹을 놓는다"""
    if up > 0:
        for _ in range(int(up)):
            a, b, n = way(x, z)
            if n < .16 or not (fx + 2 < x < fx + 2 * w - 2 and fz + 2 < z < fz + 2 * h - 2): break
            x -= a / n / math.sqrt(1 + n * n); z -= b / n / math.sqrt(1 + n * n)
    a, b, n = way(x, z)
    if turn is None: turn = (a / max(n, 1e-6), b / max(n, 1e-6))
    u, v, n = flow(x, z, *turn); pts = [(x, z, 0.)]; s = 0.; sway = rng.uniform(-.22, .22); wave = rng.uniform(0, 6.28); beat = rng.uniform(14, 30)
    while s < long:
        a, b, n = flow(x, z, u, v)
        if n < least: break
        u, v = .66 * u + .34 * a, .66 * v + .34 * b; q = max(math.hypot(u, v), 1e-6); u, v = u / q, v / q
        lean = sway * math.sin(s / beat * 6.28 * .25 + wave); du, dv = u - lean * v, v + lean * u
        step = 1. / math.sqrt(1 + n * n); x += du * step; z += dv * step; s += 1.
        if not (fx + 1 < x < fx + 2 * w - 1 and fz + 1 < z < fz + 2 * h - 1): break
        if float(depth(x, z)) < -1.5 or float(lane(x, z)) < 2.2: break
        pts.append((x, z, s))
    return np.array(pts) if len(pts) > 4 else None
def sheet(noise, o, s, across, along, seed):
    j = (o * across + 7.3 * seed) % noise.shape[0]; i = (s * along + 91.7 * seed) % noise.shape[1]
    return nd.map_coordinates(noise, [j, i], order=1, mode="wrap")
# 농묵을 그은 붓에 실린 주홍. 획마다 따로 실어, 먹이 겹쳐 한 덩이가 된 데서도 맨 위에 놓인 획의 꼴이 점무늬로 갈린다.
# 먹의 주사위(rng)를 건드리지 않도록 따로 굴린다
fire = np.zeros((H, W), np.float32); inked = [None]; dice = np.random.default_rng(2031)
def ember(v, K, S_, O, hair, band, long):
    """한 획 위의 주홍. 붓이 눌린 데서 배고 먹이 마르는 끝으로 갈수록 털 한 모숨씩만 남는다. 열에 둘은 먹뿐인 획이다"""
    luck = dice.random(); full = 0. if luck < .16 else (.40 + .30 * dice.random() if luck < .52 else .78 + .22 * dice.random())
    swell = .5 + .5 * np.sin(S_ / dice.uniform(3.2, 8.) + dice.uniform(0, 6.283)) # 한 획 안에서도 배고 성기다
    lock = np.clip(.40 + .46 * hair + .50 * band, 0, 1) # 주홍은 몇 모숨에 몰려 실린다
    lead = np.clip(K / .05, 0, 1) * (1 - .40 * np.clip((K - .35) / .65, 0, 1))
    return full * lead * (.34 + .66 * swell) * (.10 + .90 * lock) * np.clip((v - .40) / .18, 0, 1)
def lay(canvas, pts, wide, load, dry, head=.05, top=1., nose=.25, wet=0.):
    """한 획. load 먹의 양, dry 마르기 시작하는 자리(0..1). head 붓이 다 눌리는 데까지. 값은 최댓값으로 쌓인다"""
    L = pts[-1, 2]; seed = rng.uniform(0, 12)
    gap = np.hypot(np.diff(pts[:, 0]), np.diff(pts[:, 1])); run = np.concatenate([[0], np.cumsum(gap)]); n = max(int(run[-1] / (.5 * P)), 6)
    r = np.linspace(0, run[-1], n); x = np.interp(r, run, pts[:, 0]); z = np.interp(r, run, pts[:, 1]); s = np.interp(r, run, pts[:, 2]); k = s / L
    x = nd.gaussian_filter1d(x, 3, mode="nearest"); z = nd.gaussian_filter1d(z, 3, mode="nearest")
    tx, tz = np.gradient(x), np.gradient(z); q = np.maximum(np.hypot(tx, tz), 1e-6); nx, nz = -tz / q, tx / q
    m = max(int(wide / (.5 * P)), 3); o = np.linspace(-1, 1, m)
    press = (nose + (1 - nose) * np.clip(k / head, 0, 1) ** .7) * (1 - .38 * k) * (1 + .15 * np.sin(s / 11. + 5 * seed) + .09 * np.sin(s / 4.3 + 3 * seed))
    O, K = np.meshgrid(o, k); S_ = np.repeat(s[:, None], m, 1)
    half = .5 * wide * press[:, None]; X = x[:, None] + nx[:, None] * O * half; Z = z[:, None] + nz[:, None] * O * half
    hair = sheet(soft, O, S_, .5 * wide * 3.2, 1.7, seed); band = sheet(broad, O, S_, .5 * wide * 1.7 + 4, 1.6, seed + 3.1)
    tuft = nd.gaussian_filter1d(rng.standard_normal(m + 24), .45 / (.5 * P) * .9)[12:12 + m]; tuft /= max(tuft.std(), 1e-6) # 털 한 모숨마다 먹이 다르다
    end = np.clip(dry + (1.04 - dry) * (.52 + .30 * tuft), dry * .7, 1.04); start = .5 * head * np.clip(.5 + .5 * tuft[::-1], 0, 1.4)
    dusty = np.clip((K - .55 * dry) / (1 - .55 * dry), 0, 1)
    v = load - 1.5 * np.clip((K - end[None, :]) / .16, 0, 1) - .28 * dusty + (.08 + .34 * dusty) * hair + .15 * band
    v -= .60 * np.clip((np.abs(O) - .72 + .10 * hair) / .24, 0, 1) ** 1.6
    v -= 1.2 * np.clip((start[None, :] - K) / max(.25 * head, .012), 0, 1)
    flat_ = np.clip((.42 - rough(x, z)) / .26, 0, 1) * (1 - wet); near = np.clip((6.5 - lane(x, z)) / 4.5, 0, 1)
    v -= (.30 * flat_ + .34 * near)[:, None] * (1 - .5 * hair) # 발치와 길섶에서 붓이 들려 갈라진다
    v = np.clip(v, 0, 1) * top
    i = ((X - fx) / P).astype(int); j = ((Z - fz) / P).astype(int); on = (i >= 0) & (i < W) & (j >= 0) & (j < H)
    j, i, v = j[on], i[on], v[on].astype(canvas.dtype); before = canvas[j, i]
    np.maximum.at(canvas, (j, i), v)
    if canvas is inked[0]:
        hot = ember(v, K[on], S_[on], O[on], hair[on], band[on], L); win = (v >= canvas[j, i] - 1e-6) & (v > before); fire[j[win], i[win]] = hot[win]

# ---- 구역 전체를 채운다
t0 = time.time()
deep = np.zeros((H, W), np.float32); thin = np.zeros((H, W), np.float32) # 농묵, 옅은 먹
inked[0] = deep
in2 = zone[2::4, 2::4][:h, :w]; jj, ii = np.nonzero(in2); cx, cz = fx + 2 * (ii + .5), fz + 2 * (jj + .5)
s2 = steep[jj, ii]; a2 = above[jj, ii]; b2 = below[jj, ii]; dep = edge[2::4, 2::4][:h, :w][jj, ii]; ln = lane_[2::4, 2::4][:h, :w][jj, ii]
# 여백의 큰 박자. 획이 몰리는 데와 비는 데를 가른다
beat = nd.gaussian_filter(rng.standard_normal((h, w)), 9); beat /= beat.std(); beat2 = nd.gaussian_filter(rng.standard_normal((h, w)), 4); beat2 /= beat2.std(); rhythm = bilinear(.75 * beat + .5 * beat2, 2)

def cover(canvas, pts, wide, least):
    """이 획이 지날 자리가 벌써 얼마나 찼는가"""
    x, z = pts[::3, 0], pts[::3, 1]; tx, tz = np.gradient(x), np.gradient(z); q = np.maximum(np.hypot(tx, tz), 1e-6); v = []
    for o in (-.4, 0., .4):
        i = np.clip(((x - tz / q * o * wide - fx) / P).astype(int), 0, W - 1); j = np.clip(((z + tx / q * o * wide - fz) / P).astype(int), 0, H - 1); v.append(canvas[j, i] > least)
    return np.mean(v)
def pick(p, n):
    p = np.maximum(p, 0); p = p / p.sum(); return rng.choice(len(p), n, p=p)
def go(canvas, idx, wide, long, up, load, dry, most, least=.5, head=.05, top=1., shy=0., nose=.25, wet=0., flat=False, slim=60., sway=1.):
    n = 0
    for q in idx:
        x, z = cx[q] + rng.uniform(-1, 1), cz[q] + rng.uniform(-1, 1); L_ = rng.uniform(*long); W_ = rng.uniform(*wide); turn = None
        if long[0] < 0: L_ = min(max(-long[0] + rng.uniform(.30, .95) * b2[q], 0), long[1]); W_ = wide[0] + (wide[1] - wide[0]) * min(L_ / long[1], 1) * rng.uniform(.6, 1.)
        if flat: a = rng.uniform(0, 6.283); turn = (math.cos(a), math.sin(a))
        pts = trace(x, z, L_, rng.uniform(*up), turn=turn)
        if pts is None or pts[-1, 2] < min(.35 * L_, 14): continue
        full = cover(canvas, pts, W_, least); mx, mz = pts[len(pts) // 3, 0], pts[len(pts) // 3, 1]; bar = most + .13 * sway * float(rhythm(mx, mz)) + .16 * float(hollow(mx, mz)) - shy * float(np.clip(fall(mx, mz) - .45, 0, 1))
        if full > bar: continue
        lay(canvas, pts, W_ * min(1., .45 + pts[-1, 2] / slim), rng.uniform(*load), rng.uniform(*dry), head, top, nose, wet); n += 1
    return n

steepish = np.clip((s2 - .20) / .25, 0, 1); flats = np.clip((.40 - s2) / .15, 0, 1); n = []
# 1 담묵. 넓은 붓으로 능선부터 비탈을 훑는다
n.append(go(thin, pick(steepish * (dep > 4), 900), (12, 26), (60, 150), (0, 60), (.75, 1.05), (.45, .75), .42, top=.55, head=.12))
# 2 중묵. 담묵 위에 겹친다
n.append(go(thin, pick(steepish * (dep > 3), 1700), (5, 12), (35, 110), (0, 40), (.80, 1.15), (.30, .65), .26, least=.62, head=.10))
# 3 농묵. 능선에서 떨어지는 굵은 획. 큰 비탈에서는 그만큼 길고 넓다
crest = (a2 < 6) & (b2 > 16) & (dep > 1)
n.append(go(deep, pick(crest * 1., 900), (4.0, 12.5), (-24, 230), (0, 6), (1.05, 1.35), (.30, .62), .46, head=.02, nose=.8))
# 4 농묵. 산허리에서 다시 눌러 대는 획. 가늘게 들어가 굵어졌다가 갈라지며 끊긴다
n.append(go(deep, pick(steepish * (a2 > 12) * (dep > 3) * np.clip(b2 / 25, .1, 1), 3200), (3.0, 8.0), (30, 120), (0, 16), (1.0, 1.35), (.20, .52), .24, head=.22, shy=.35, nose=.12))
# 5 낮은 벼랑과 발치의 짧은 획
n.append(go(deep, pick(steepish * (b2 < 32) * (dep > 1.), 3200), (1.1, 3.8), (8, 36), (0, 24), (.95, 1.25), (.18, .50), .28, head=.10, nose=.35, slim=22))
# 6 발치의 재 위로 길과 나란히 쓸고 간 마른 붓
n.append(go(thin, pick(flats * (dep > 1.5) * (ln > 3), 500), (4, 10), (16, 60), (0, 1), (.7, 1.0), (.2, .5), .42, top=.75, head=.15, wet=1., flat=True, sway=.5))
n.append(go(deep, pick(flats * (dep > 1.5) * (ln > 3.4), 1500), (.8, 3.4), (9, 34), (0, 1), (.86, 1.12), (.08, .36), .30, head=.10, nose=.4, wet=1., flat=True, slim=20, sway=.4))
# 어귀의 마당에도 쓸고 간 붓 자국을 남긴다
gate = (cx > 262) & (cz > 84) & (cz < 150) & (dep > .5) & (ln > 2.4)
n.append(go(deep, pick(gate * 1., 420), (.8, 3.0), (6, 24), (0, 1), (.9, 1.2), (.10, .42), .40, head=.10, nose=.4, wet=1., flat=True, slim=14, sway=.3))
# 7 비백. 먹 덩이를 가르며 흘러내린 재
ash = np.zeros((H, W), np.float32)
packed = nd.uniform_filter((deep > .5).astype(np.float32), 25)[2::4, 2::4][:h, :w][jj, ii] # 12 m 둘레가 먹으로 메워진 몫
n.append(go(ash, pick(steepish * (dep > 2) * np.clip((packed - .80) / .18, 0, 1), 170), (.9, 3.2), (22, 110), (4, 26), (.95, 1.25), (.30, .70), .05, head=.16, nose=.15, slim=40, sway=.2))
deep *= 1 - .96 * np.clip((ash - .30) / .35, 0, 1); thin *= 1 - .75 * np.clip((ash - .30) / .35, 0, 1)
# 8 마지막에 눌러 찍은 가는 농묵
n.append(go(deep, pick(steepish * (dep > 2) * (packed < .5), 170), (.9, 2.2), (12, 48), (0, 10), (1.1, 1.35), (.25, .60), .24, head=.12, nose=.2, slim=26, sway=.5))
deep = nd.gaussian_filter(deep, .75); thin = nd.gaussian_filter(thin, .9); fire = nd.gaussian_filter(fire, .7) # 칸의 층계가 획의 가장자리에 비치지 않게 한다
e = np.clip((edge + .5) / 3, 0, 1); deep *= e; thin *= e
X, Z = np.meshgrid(fx + P * (np.arange(W) + .5), fz + P * (np.arange(H) + .5))
for x, z, r in ((8., -208., 6.), (-1., -148., 3.5)): deep *= np.clip((np.hypot(X - x, Z - z) - r) / 3, 0, 1) # 단서 돌과 보따리 둘레
east = zone & (edge > 4) & (np.arange(W)[None, :] * P + fx > 282) & (np.arange(H)[:, None] * P + fz > -90); print("동쪽 사면의 농묵 %.0f%%" % (100 * (deep > .5)[east].mean()))
print("획", n, "%.1f s" % (time.time() - t0)); on = zone & (edge > 4)
print("농묵 %.0f%%  옅은 먹만 %.0f%%  여백 %.0f%%" % tuple(100 * v for v in ((deep > .5)[on].mean(), ((deep <= .5) & (thin > .35))[on].mean(), ((deep <= .5) & (thin <= .35))[on].mean())))
lit = fire * (deep > .5); print("주홍이 실린 농묵 %.0f%%, 평균 %.2f" % (100 * (lit > .12)[on & (deep > .5)].mean(), lit[on & (deep > .5)].mean()))
raw = OUT / "ink.raw"; (np.clip(np.stack([deep, thin, fire], -1), 0, 1) * 255 + .5).astype(np.uint8).tofile(raw)
page = 235 - 60 * np.clip(thin, 0, 1); page = page * (1 - np.clip((deep - .35) / .3, 0, 1)) + 24 * np.clip((deep - .35) / .3, 0, 1); m = np.clip(fire * (deep > .5), 0, 1)[..., None]
Image.fromarray(np.clip(np.where(zone, page, 205)[..., None] * (1 - m) + np.array([255, 70, 20.]) * m, 0, 255).astype(np.uint8)).save(OUT / "scroll.png") # 먹 위에 주홍이 실린 자리
engine("pack", raw, W, H, OUT / "ink_l.res")
if "--write" in sys.argv: shutil.copyfile(OUT / "ink_l.res", DUSK / "ink_l.res"); print("art/shared/season/dusk/ink_l.res를 바꿨다")
