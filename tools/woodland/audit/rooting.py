"""art/shared/shaders/rooting.gdshaderinc의 셈을 numpy로 옮긴 것. 검사기가 나무 밑동을 셰이더가 세우는 자리에 세운다.

small_trees.py와 charcheck.py가 함께 쓴다. 셰이더의 식을 고치면 여기도 고친다. 이름과 순서는 셰이더와 같다.
"""
import numpy as np

SOIL, TOP, CLIMB, DIVE, BEND = 0.10, 1.4, 0.9, 2.5, 0.8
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
        """평지에서 at과 arm만큼 떨어진 점이 땅 위에서 설 자리, 거기까지의 땅에 묻힌 선의 높이와 끝 기울기,
        그 자리의 땅(높이, 기울기), 거기까지 땅이 아래로 꺾인 기울기의 합."""
        left = np.linalg.norm(arm, axis=-1)
        way = arm / np.maximum(left, 0.001)[..., None]
        high, slope = self.soil(at)
        low, fall, bend = high, np.full(left.shape, 1e3), np.zeros(left.shape)
        for _ in range(9):
            live = left > 0
            ahead = self.soil(at + way * pace[..., None])[0]
            cost = np.maximum(pace, high - ahead)
            go = np.clip(left / cost, 0, 1)
            fall = np.where(live, np.minimum(fall, ahead - low), fall)
            low = low + fall * go
            at = at + way * (pace * go)[..., None]
            there, steep = self.soil(at)
            rise = (there - high) / np.maximum(pace * go, 0.001)
            turn = np.maximum((slope * way).sum(-1) - rise, 0) + np.maximum(rise - (steep * way).sum(-1), 0)
            bend = bend + np.where(live & (pace * go > 0.01), turn, 0)
            left, high, slope = left - cost, there, steep
        return np.clip(at, self.origin, self.origin + self.last * self.cell), low, fall / pace, high, slope, bend


def follow(land, at, face, girth, thick, turn, foot):
    """그물의 점(…×3)이 게임에서 서는 자리. turn(…×3×3)의 열이 축이고 foot은 심은 자리다. thick은 굵기 1의 반지름(m)."""
    mesh = at[..., 1] < TOP
    root = 1 - smooth(0.72, 0.93, girth)
    wide = girth * thick
    core = at[..., 1] - face[..., 1] * wide - SOIL
    sink = DIVE * wide * root * (1 - smooth(-1.2 * wide, -0.2 * wide + 0.001, core))
    at = at - np.where(mesh, sink, 0)[..., None] * UP
    spot = np.einsum("...ij,...j->...i", turn, at)
    size = np.linalg.norm(turn[..., 1], axis=-1) + 0 * girth
    axis = foot[..., [0, 2]]
    limb = root * smooth(0.25, 0.55, np.hypot(at[..., 0], at[..., 2]))
    low = 1 - smooth(0.3 * limb, TOP + (0.7 - TOP) * limb, at[..., 1])
    high = spot[..., 1] - SOIL
    seen = smooth(-0.2, -0.05, high)
    arm = spot[..., [0, 2]]
    path, line, dip, soil, slope, bend = land.path(np.broadcast_to(axis, arm.shape), arm, 0.25 * size)
    top = np.minimum(soil, foot[..., 1] + SOIL + CLIMB * size) - BEND * wide * limb * size * bend
    up = unit(np.stack([-slope[..., 0], np.ones_like(soil), -slope[..., 1]], -1))
    to = np.stack([path[..., 0], top, path[..., 1]], -1) + high[..., None] * unit(mix(UP, up, np.clip(-8 * high, 0, 1)))
    dip = np.minimum(dip, 0)
    pull = np.minimum(np.linalg.norm(path - axis, axis=-1), high * dip / np.sqrt(1 + dip * dip))
    deep = path - arm / np.maximum(np.linalg.norm(arm, axis=-1), 0.001)[..., None] * pull[..., None]
    to = mix(np.stack([deep[..., 0], np.minimum(line, top) + high, deep[..., 1]], -1), to, seen)
    to[..., 1] = np.where(high < 0, np.minimum(to[..., 1], land.soil(to[..., [0, 2]])[0] + high), to[..., 1])
    return mix(spot + foot, to, np.where(mesh, low, 0))
