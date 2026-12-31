"""한 자리 둘레에 선 사람을 보는 게임 카메라가 장식 나무의 수관에 드는지 센다."""
import math

import numpy as np
from scipy.spatial import cKDTree

from bins import shape

# src/geo/land.gd의 EYES. 발에서 [뒤로, 위로] 물러난 거리이고 시선을 위로 10도, 평소 8도, 30도 아래로 둘 때다
EYES = ((5.416, .552), (5.446, 2.272), (4.763, 4.257))
PIVOT = 1.5  # 카메라가 도는 축의 높이. 가슴 1.25 m와 GROUND_LIFT 0.25 m
YAWS = 24
LENS = 1.0  # 잎이 렌즈에서 이보다 가까우면 수관 속이다


def cameras(survey, spot, reach):
    """걸을 수 있는 경사와 그 자리 자체에 서서 스물네 방향을 볼 때의 카메라. 지형이 막으면 팔이 줄어든다."""
    out = []
    n = math.ceil(reach)
    for dz in range(-n, n + 1):
        for dx in range(-n, n + 1):
            if math.hypot(dx, dz) > reach:
                continue
            x, z = spot[0] + dx, spot[1] + dz
            y = survey.height(x, z)
            gx = survey.height(x + .5, z) - survey.height(x - .5, z)
            gz = survey.height(x, z + .5) - survey.height(x, z - .5)
            if (dx or dz) and math.hypot(gx, gz) > math.tan(math.radians(40)):
                continue
            for back, up in EYES:
                for k in range(YAWS):
                    a = k * math.tau / YAWS
                    eye = np.array([x, y + PIVOT, z])
                    for t in np.linspace(.1, 1, 19):
                        at = np.array([x + math.cos(a) * back * t, y + PIVOT + (up - PIVOT) * t, z + math.sin(a) * back * t])
                        if survey.height(at[0], at[2]) + .2 > at[1]:
                            break
                        eye = at
                    out.append((x, z, *eye))
    return np.array(out)


def crown(survey, row):
    """잎의 꼭짓점과 삼각형 가운데. 나무 밑동에서 잰다."""
    points = [np.r_[p, p[i].mean(1)] for p, i, leaf in shape(survey, row) if leaf]
    return np.concatenate(points) - row[3][0]


def inside(cams, points, foot):
    """수관 속에 드는 카메라의 수와 가장 가까운 거리."""
    near = cKDTree(points).query(cams[:, 2:] - foot, distance_upper_bound=LENS + 6)[0]
    return int((near < LENS).sum()), float(near.min())


def hidden(parts, sight):
    """한 그루(세계 좌표의 삼각형 묶음)가 단서의 표식을 가리는 몫. 눈과 카메라 가운데 더 많이 가리는 쪽이다."""
    goal, worst = np.array(sight["goal"]), 0.
    for eye in np.array(sight["eyes"]):
        ray = goal - eye
        side = np.cross(ray, [0, 1, 0])
        side /= np.linalg.norm(side)
        up = np.cross(side, ray / np.linalg.norm(ray))
        ends = [goal] + [goal + r * (math.cos(a) * side + math.sin(a) * up)
                         for r, n in ((.5, 6), (1., 12)) for a in (k * math.tau / n for k in range(n))]
        shut = np.zeros(len(ends), bool)
        for points, idx in parts:
            a, b, c = (points[idx[:, k]] - eye for k in range(3))
            e1, e2 = b - a, c - a
            for n, end in enumerate(ends):
                d = end - eye
                h = np.cross(np.broadcast_to(d, e2.shape), e2)
                det = np.einsum("ij,ij->i", e1, h)
                ok = np.abs(det) > 1e-12
                f = np.where(ok, 1 / np.where(ok, det, 1), 0)
                u = -f * np.einsum("ij,ij->i", a, h)
                q = np.cross(-a, e1)
                v, t = f * (q @ d), f * np.einsum("ij,ij->i", e2, q)
                shut[n] |= bool((ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0) & (t < 1)).any())
        worst = max(worst, float(shut.mean()))
    return worst


def crosses(sight, x, z, reach):
    """밑동이 시선의 수평 거리 안에 드는가."""
    goal = np.array(sight["goal"])[[0, 2]]
    for eye in np.array(sight["eyes"])[:, [0, 2]]:
        ab = goal - eye
        t = np.clip((np.array([x, z]) - eye) @ ab / (ab @ ab), 0, 1)
        if np.linalg.norm(np.array([x, z]) - eye - ab * t) <= reach:
            return True
    return False
