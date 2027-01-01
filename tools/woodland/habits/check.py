"""빚은 그물을 굽기 전에 살핀다. 어긋난 곳이 하나라도 있으면 적고 1로 끝난다.

python3 check.py [pine_3 …]        이름을 적지 않으면 모두 살핀다. 모르는 이름이 섞이면 아무것도 살피지 않고 2로 끝난다
보는 것: 갈래의 밑이 부모의 속에 있는가, 드러난 끝이 막혔는가, 한 마디에서 꺾인 각, 부모보다 굵은 갈래, 잎판의 밑이 나무에 닿는가,
뿌리의 수와 고리(far_roots.gd의 조건), 세 거리의 몸과 수관 자리, 크기와 삼각형의 한도.
"""
import argparse
import math
import sys
from collections import Counter, defaultdict

import numpy as np

from forms import FORMS
from grow import SOIL, Skin, unit

# 기존 수형 셋(0~2)의 한도: 축마다의 최대 벌어짐 반지름, 꼭대기 높이, 거리마다의 삼각형. 6203dfb의 그물에서 쟀고 멀리는 이식한 뿌리를 뺐다
LIMIT = {"pine": (5.65, 9.62, (14587, 2036, 546)), "oak": (5.33, 9.40, (12551, 2378, 610)), "cherry": (6.00, 8.28, (15071, 2332, 544)),
         "maple": (5.72, 7.77, (14895, 2228, 544)), "gold": (4.54, 9.36, (11765, 2388, 544)), "zelkova": (7.26, 9.64, (9408, 1760, 824)),
         "willow": (5.69, 7.90, (8274, 2080, 808)), "hornbeam": (5.07, 10.39, (7021, 1660, 726)), "birch": (3.87, 9.10, (22536, 1446, 258))}


def inside(p, at, r):
    """점들 p가 마디 at, 반지름 r인 관의 겉에서 얼마나 깊은가. 밖이면 음수다."""
    p, at, r = np.atleast_2d(p), np.asarray(at, float), np.asarray(r, float)
    a, d = at[:-1], np.diff(at, axis=0)
    t = np.clip(np.einsum("nmk,mk->nm", p[:, None] - a, d) / np.maximum(1e-12, np.einsum("mk,mk->m", d, d)), 0, 1)
    away = np.linalg.norm(p[:, None] - a - d * t[..., None], axis=2)
    return (r[:-1] + np.diff(r) * t - away).max(axis=1)


def rims(order, v):
    """한 번만 쓰인 모서리의 가운데. 자리가 같은 점은 하나로 본다(고리의 첫 점과 끝 점이 겹친다)."""
    spot, back = np.unique(np.round(v, 5), axis=0, return_inverse=True)
    tri = back.ravel()[np.asarray(order)].reshape(-1, 3)
    tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 2] != tri[:, 0])]
    e = np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), axis=1)
    pair, n = np.unique(e, axis=0, return_counts=True)
    return spot[pair[n == 1]].mean(axis=1)


def study(kind, form, build, say):
    h = build()
    wide, high, most = LIMIT[kind]
    skins = [Skin(h, lod) for lod in range(3)]
    for lod, skin in enumerate(skins):
        where = "%s_%d_%d" % (kind, lod, form)
        wood, order = skin.wood.pack()
        leaf, _ = skin.leaf.pack()
        v = wood[:, :3].astype(float)
        tubes = {id(limb): (at, r) for limb, at, r, span in skin.bones if limb is not None}
        # 갈래의 밑
        for limb, at, r, span in skin.bones:
            if limb is None or limb.parent is None:
                continue
            pat, pr = tubes[id(limb.parent)]
            deep = float(inside(at[0], pat, pr)[0])
            if deep < 0.35 * min(r[0], 0.05) - (0.012 if lod == 2 else 0.0):
                say(where, "갈래의 밑이 부모의 겉에 가깝다. 깊이 %.3f m 굵기 %.3f 높이 %.2f" % (deep, r[0], at[0][1]))
            if lod == 0 and limb.r[0] > limb.parent.r[limb.knot] * 0.97:
                say(where, "부모보다 굵은 갈래")
        # 꺾임
        for limb, at, r, span in skin.bones:
            if limb is None:
                continue
            for a, b, c in zip(at, at[1:], at[2:]):
                if min(np.linalg.norm(b - a), np.linalg.norm(c - b)) < 1e-6:
                    say(where, "길이 없는 마디")
                    continue
                bend = math.degrees(math.acos(max(-1, min(1, float(unit(b - a) @ unit(c - b))))))
                if bend > (38, 45, 50)[lod] and r[0] > 0.02:
                    say(where, "한 마디에서 %.0f° 꺾였다. %s 굵기 %.3f 높이 %.2f" % (bend, limb.role, r[0], b[1]))
        # 열린 둘레. 관은 부모 속의 시작 고리와 땅속의 밑만 열려 있어야 한다
        solid = [(at, r, span) for limb, at, r, span in skin.bones if span]
        tri = order.reshape(-1, 3)
        for n, (at, r, span) in enumerate(solid):
            if r[0] < 0.02:
                continue
            open_ = rims(tri[(tri[:, 0] >= span[0]) & (tri[:, 0] < span[1])].ravel(), v)
            open_ = open_[open_[:, 1] > 0.02]
            if r[-1] <= 0.005:  # 바늘 같은 끝은 막지 않아도 틈으로 보이지 않는다
                open_ = open_[np.linalg.norm(open_ - at[-1], axis=1) > 0.02]
            if len(open_) == 0:
                continue
            deep = np.max([np.full(len(open_), -9.0)] + [inside(open_, q, w) for m, (q, w, _) in enumerate(solid) if m != n and w[0] > 0.02], axis=0)
            if deep.min() < -0.02:
                say(where, "열린 둘레가 겉으로 %.3f m 드러난다. 높이 %.2f 굵기 %.3f" % (-deep.min(), open_[deep.argmin()][1], r[0]))
        # 잎판의 밑
        base = np.array([row[0] for row in h.crowns + h.whips if row[5].drawn])
        away = -np.max([inside(base, at, np.zeros(len(at))) for limb, at, r, span in skin.bones if limb is not None], axis=0)
        if away.max() > (0.01, 0.10, 0.80)[lod]:
            say(where, "잎 뭉치가 가지에서 %.2f m 떨어져 있다" % away.max())
        # 크기와 삼각형
        both = np.concatenate([v, leaf[:, :3]])
        r = float(np.hypot(both[:, 0], both[:, 2]).max())
        if r > wide + 0.02 or both[:, 1].max() > high + 0.02:
            say(where, "기존 수형의 크기를 넘는다. 반지름 %.2f/%.2f 높이 %.2f/%.2f" % (r, wide, both[:, 1].max(), high))
        n = sum(skin.triangles())
        if n > most[lod] * (1.12, 1.12, 1.25)[lod] and not (kind == "birch" and lod == 2):
            say(where, "삼각형 %d개. 기존의 가장 많은 수형은 %d개다" % (n, most[lod]))
        # 몸: 첫 점이 든 조각
        if v[0][1] > 0.1 or lod == 0 and np.ptp([p[1] for p in skin.bones[0][1]]) < 2.0:
            say(where, "몸이 땅에서 2 m 넘게 이어지지 않는다")
    # 세 거리의 몸이 같은 데를 지나는가
    full = skins[0].bones[0]
    for lod in (1, 2):
        at = skins[lod].bones[0][1]
        away = float(-inside(full[1], at, [0.0] * len(at)).min())
        if away > (0, 0.07, 0.14)[lod]:
            say("%s_%d_%d" % (kind, lod, form), "몸의 중심이 가까운 그물에서 %.3f m 비킨다" % away)
    roots = [[(at, r) for limb, at, r, span in skin.bones if limb is not None and limb.role == "root"] for skin in skins]
    if len(roots[0]) != len(roots[1]) or not 3 <= len(roots[0]) <= 5:
        say("%s %d" % (kind, form), "뿌리가 근경 %d개, 중경 %d개다. 같은 수로 셋에서 다섯이어야 한다" % (len(roots[0]), len(roots[1])))
    for at, r in roots[1]:
        low = [p[1] - w for p, w in zip(at, r)]
        if len(at) != 5 or not (at[0][1] > at[1][1] > at[2][1] > at[-1][1]) or low[2] > SOIL - 0.01 or at[-1][1] > -0.1 or at[0][1] + r[0] > 0.85:
            say("%s %d" % (kind, form), "뿌리의 고리가 far_roots.gd의 조건과 다르다")
    return skins


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("names", nargs="*", help="수형 이름. 비우면 전부다")
    only = p.parse_args().names
    unknown = set(only) - {"%s_%d" % k for k in FORMS}
    if unknown:
        p.error("모르는 수형 " + " ".join(sorted(unknown)))
    faults = defaultdict(Counter)
    for (kind, form), build in FORMS.items():
        if only and "%s_%d" % (kind, form) not in only:
            continue
        study(kind, form, build, lambda where, what: faults[where].update([what]))
    for where, rows in faults.items():
        for what, n in rows.most_common(6):
            print(where, what, "×%d" % n if n > 1 else "")
    print("어긋난 그물 %d" % len(faults))
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
