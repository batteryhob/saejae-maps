"""art/shared/shaders/rooting.gdshaderinc의 셈을 numpy로 옮긴 것. 검사기가 나무 밑동을 셰이더가 세우는 자리에 세운다.

small_trees.py와 charcheck.py가 함께 쓴다. 셰이더의 식을 고치면 여기도 고친다. 이름과 순서는 셰이더와 같다.
"""
import numpy as np

SOIL, TOP, CLIMB = 0.10, 1.4, 0.9
UP = np.array([0.0, 1.0, 0.0])


def smooth(lo, hi, v):
    t = np.clip((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


class Land:
    """땅의 높이 격자. 칸을 나누는 대각선은 src/geo/ground.gd와 같고 격자 밖은 가장자리를 잇는다."""

    def __init__(self, heights, origin, cell):
        self.heights, self.origin, self.cell = heights, np.asarray(origin, float), cell
        self.last = np.array(heights.shape[::-1]) - 1

    def soil(self, at):
        """자리(…×2)마다 높이와, 1 m 갈 때 오르는 높이."""
        g = np.clip((at - self.origin) / self.cell, 0, self.last)
        i = np.minimum(g.astype(int), self.last - 1)
        (x, z), (u, v) = np.moveaxis(i, -1, 0), np.moveaxis(g - i, -1, 0)
        a, b, c, d = (self.heights[z + dz, x + dx].astype(float) for dz in (0, 1) for dx in (0, 1))
        ad = np.abs(a - d) <= np.abs(b - c)
        near = np.where(ad, u >= v, u + v <= 1)  # 대각선의 b 쪽이거나 a 쪽
        east = np.where(near, b - a, d - c)
        south = np.where(near == ad, d - b, c - a)
        base = np.where(ad | near, a, b + c - d)
        return base + east * u + south * v, np.stack([east, south], -1) / self.cell

    def path(self, at, arm, pace):
        """평지에서 at과 arm만큼 떨어진 점이 땅 위에서 설 자리, 거기까지의 땅에 묻힌 선의 높이와 끝 기울기."""
        left = np.linalg.norm(arm, axis=-1)
        way = arm / np.maximum(left, 0.001)[..., None] * pace[..., None]
        high = self.soil(at)[0]
        low, fall = high, np.full(left.shape, 1e3)
        for _ in range(9):
            ahead = self.soil(at + way)[0]
            cost = np.maximum(pace, high - ahead)
            go = np.clip(left / cost, 0, 1)
            fall = np.where(left > 0, np.minimum(fall, ahead - low), fall)
            low = low + fall * go
            at = at + way * go[..., None]
            left, high = left - cost, ahead
        return np.clip(at, self.origin, self.origin + self.last * self.cell), low, fall / pace


def tilt(v, up):
    """바로 선 것을 up 쪽으로 눕힌다."""
    side = v * (1, 0, 1)
    return side - ((side * up).sum(-1) / (1 + up[..., 1]))[..., None] * (up + UP) + v[..., 1:2] * up


def follow(land, at, face, girth, thick, turn, foot):
    """그물의 점(…×3)이 게임에서 서는 자리. turn(…×3×3)의 열이 축이고 foot은 심은 자리다. thick은 굵기 1의 반지름(m)."""
    plain = np.einsum("...ij,...j->...i", turn, at)
    size = np.linalg.norm(turn[..., 1], axis=-1) + 0 * girth
    axis = foot[..., [0, 2]]
    limb = (1 - smooth(0.72, 0.93, girth)) * smooth(0.25, 0.55, np.hypot(at[..., 0], at[..., 2]))
    low = 1 - smooth(0.3 * limb, TOP + (0.7 - TOP) * limb, at[..., 1])
    seen = smooth(-0.2, -0.05, plain[..., 1] - SOIL)
    skin = np.einsum("...ij,...j->...i", turn, face * (girth * thick * limb * seen)[..., None])
    core = plain - skin
    rise = core[..., 1] - SOIL
    arm = core[..., [0, 2]]
    spot, line, dip = land.path(np.broadcast_to(axis, arm.shape), arm, 0.25 * size)
    soil, slope = land.soil(spot)
    up = unit(np.stack([-slope[..., 0], np.ones_like(soil), -slope[..., 1]], -1))
    top = np.minimum(soil, foot[..., 1] + SOIL + CLIMB * size)
    to = np.stack([spot[..., 0], top, spot[..., 1]], -1)
    to = to + tilt(skin + rise[..., None] * UP, unit(mix(UP, up, np.clip(-8 * rise, limb, 1))))
    dip = np.minimum(dip, 0)
    pull = np.minimum(np.linalg.norm(spot - axis, axis=-1), rise * dip / np.sqrt(1 + dip * dip))
    deep = spot - arm * (pull / np.maximum(np.linalg.norm(arm, axis=-1), 0.001))[..., None]
    deep = np.stack([deep[..., 0], np.minimum(line, top) + rise, deep[..., 1]], -1)
    return mix(plain + foot, mix(deep, to, seen), np.where(at[..., 1] < TOP, low, 0))
