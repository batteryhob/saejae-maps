"""나무마다 게임 카메라의 화면을 얼마나 덮는지 잰다.

  python3 cover.py <survey.bin> <views.json> [이름...]

views.json은 [{"id","player":[x,y,z],"camera":[x,y,z],"yaw_deg","pitch_deg","fov"}...]다. 몸 앞과 렌즈 곁에서
clear.gdshaderinc가 지우는 잎과 가지는 빼고 센다. 지형과 다른 나무 뒤에 숨는 몫은 빼지 않는다.
"""
import json
import math
import sys

import numpy as np

from bins import Survey, shape

W, H = 320, 180


def _step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cleared(p, eye, feet, wood):
    """body_cover()가 지우는 점."""
    ray = p - eye
    z = np.linalg.norm(ray, axis=1)
    ray = ray / np.maximum(z, 1e-3)[:, None]
    foot, up = feet + [0, .26, 0] - eye, np.array([0, 1.44, 0])
    side = np.cross(ray, up)
    along = np.einsum("ij,ij->i", side, np.cross(foot, ray)) / np.maximum(1e-4, np.einsum("ij,ij->i", side, side))
    mid = foot + up * np.clip(along, 0, 1)[:, None]
    d = np.einsum("ij,ij->i", mid, ray)
    off = np.linalg.norm(mid - ray * d[:, None], axis=1)
    if wood:
        gone = np.maximum(_step(0, .42, d - z) * (1 - _step(.20, 1.34, off)), 1 - _step(.35, 1.75, z))
    else:
        gone = np.maximum(_step(0, .17, d - z) * (1 - _step(.41, .845, off)), 1 - _step(.61, 1.56, z))
    return (gone > .5) & (z <= 7.72)


def screen(view):
    yaw, pitch = math.radians(view["yaw_deg"]), math.radians(view["pitch_deg"])
    fore = np.array([-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)])
    right = np.array([math.cos(yaw), 0, -math.sin(yaw)])
    return right, np.cross(right, fore), fore, H / 2 / math.tan(math.radians(view.get("fov", 65)) / 2)


def cover(survey, row, view):
    """한 그루가 덮는 화면의 몫과, 수관에서 카메라까지의 가장 가까운 거리."""
    eye, feet = np.array(view["camera"], float), np.array(view["player"], float)
    right, up, fore, focus = screen(view)
    paint, near = np.zeros((H, W), bool), 1e9
    for points, idx, leaf in shape(survey, row):
        rel = points - eye
        cam = np.c_[rel @ right, rel @ up, rel @ fore]
        tri = cam[idx]
        mid = points[idx].mean(1)
        near = min(near, float(np.linalg.norm(mid - eye, axis=1).min()))
        keep = (tri[:, :, 2].min(1) > .05) & ~cleared(mid, eye, feet, not leaf)
        tri = tri[keep]
        if not len(tri):
            continue
        sx, sy = W / 2 + focus * tri[:, :, 0] / tri[:, :, 2], H / 2 - focus * tri[:, :, 1] / tri[:, :, 2]
        lo_x, hi_x = np.floor(sx.min(1)).astype(int).clip(0, W), np.ceil(sx.max(1)).astype(int).clip(0, W)
        lo_y, hi_y = np.floor(sy.min(1)).astype(int).clip(0, H), np.ceil(sy.max(1)).astype(int).clip(0, H)
        for n in np.flatnonzero((hi_x > lo_x) & (hi_y > lo_y)):
            box = np.s_[lo_y[n]:hi_y[n], lo_x[n]:hi_x[n]]
            y, x = np.mgrid[box]
            (ax, bx, cx), (ay, by, cy) = sx[n], sy[n]
            area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
            if abs(area) < 1e-9:
                continue
            u = ((x + .5 - ax) * (cy - ay) - (cx - ax) * (y + .5 - ay)) / area
            v = ((bx - ax) * (y + .5 - ay) - (x + .5 - ax) * (by - ay)) / area
            paint[box] |= (u >= 0) & (v >= 0) & (u + v <= 1)
    return float(paint.mean()), near


def main():
    survey = Survey(sys.argv[1])
    trees = [r for r in survey.rows if not r[2] & 1 and r[0].split("_")[1:2] == ["0"]]
    views = json.load(open(sys.argv[2]))
    for view in views:
        if len(sys.argv) > 3 and view["id"] not in sys.argv[3:]:
            continue
        eye = np.array(view["camera"], float)
        rows = []
        for r in trees:
            if math.hypot(r[3][0][0] - eye[0], r[3][0][2] - eye[2]) < 16:
                part, near = cover(survey, r, view)
                if part > .002:
                    rows.append((part, near, r[0], *np.round(r[3][0][[0, 2]], 2)))
        print(view["id"], *(f"{k} ({x:.2f}, {z:.2f}) 화면 {p:.1%} 거리 {n:.2f} m" for p, n, k, x, z in sorted(rows)[::-1][:5]), sep="\n   ")


if __name__ == "__main__":
    main()
