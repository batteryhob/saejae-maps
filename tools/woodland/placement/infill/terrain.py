"""맵 한 장의 땅. land.gd가 적은 1 m 격자와 실제 배치 표본(survey.bin, meadow)을 읽어 심을 자리의 성질을 낸다."""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "refit"))
from bins import Survey  # noqa: E402

# land.gd의 표시. 뒤의 셋은 풀, 온전한 성목(반지름 4.2 m, 키 8.4 m), 폭이 좁은 성목(2.4 m, 6 m)을 놓을 수 있는 칸이다.
WATER, BANK, WORN, PATH, WALK, CLIFF, BRINK, KEEP, LOW, TREE, SLIM = (1 << i for i in range(11))
SPECIES = ("birch", "cherry", "hornbeam", "oak", "pine", "willow", "zelkova")
SUN = np.array([-.386, .559]) / math.hypot(.386, .559)  # grove.gd의 _shelter


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Land:
    def __init__(self, prefix, paper):
        info = json.loads(Path(f"{prefix}.json").read_text())
        self.info, self.x0, self.z0, self.nx, self.nz = info, info["x0"], info["z0"], info["nx"], info["nz"]
        shape = self.nz, self.nx
        self.bits = np.fromfile(f"{prefix}.bits", "<i4").reshape(shape)
        field = np.fromfile(f"{prefix}.f32", "<f4").reshape(*shape, 9)
        self.y, self.gx, self.gz, self.edge, self.shore, self.trail, _, self.shut, self.gully = (field[:, :, k] for k in range(9))
        self.slope = np.hypot(self.gx, self.gz)
        zz, xx = np.mgrid[0:self.nz, 0:self.nx]
        self.X, self.Z = self.x0 + xx + .5, self.z0 + zz + .5
        self.route = ndi.distance_transform_edt((self.bits & (WALK | PATH)) == 0)
        self.shelter = self._shelter()
        self.paint = self._paint(paper)
        self.wall, self.front = self._walls()
        self.busy = self._busy()
        self.falls = self._falls()

    def cell(self, x, z):
        i = np.clip(np.floor(np.asarray(x) - self.x0).astype(int), 0, self.nx - 1)
        j = np.clip(np.floor(np.asarray(z) - self.z0).astype(int), 0, self.nz - 1)
        return j, i

    def height(self, x, z):
        return ndi.map_coordinates(self.y, [np.atleast_1d(z) - self.z0 - .5, np.atleast_1d(x) - self.x0 - .5], order=1, mode="nearest")

    def _shelter(self):
        rise = self.gx * SUN[0] + self.gz * SUN[1]
        for step in (4., 10.):
            up = ndi.map_coordinates(self.y, [self.Z - self.z0 - .5 + SUN[1] * step, self.X - self.x0 - .5 + SUN[0] * step], order=1, mode="nearest")
            rise = np.maximum(rise, (up - self.y) / step)
        return smooth(.10, .92, rise)

    def _paint(self, paper):
        """hills.gdshader가 풀빛을 칠하는 몫. 47도 언저리까지 붓자국을 따라 오르내린다."""
        def dab(u, v, size):
            img = np.asarray(Image.open(paper).convert("RGB").resize((size, size), Image.BOX), float)[:, :, 0] / 255
            tex = ndi.map_coordinates(img, [np.mod(v, 1) * size - .5, np.mod(u, 1) * size - .5], order=1, mode="wrap")
            return np.clip((tex - .57) * 3.95, -1, 1)
        hx, hz = self.X + .21 * self.y, self.Z + .41 * self.y
        wash = dab(.034 * hx, .034 * hz, 64)
        stroke = dab(.165 * hx + .012 * wash, .079 * hz + .012 * wash, 16)
        mass = dab((.81 * self.X + .57 * self.Z - .18 * self.y) * .023, (self.y + .28 * self.Z) * .011, 128)
        up = 1 / np.sqrt(1 + self.slope ** 2)
        return smooth(.685, .765, up + .089 * mass + .067 * stroke)

    def _walls(self):
        """벽선까지의 거리와, 벽선의 뒤쪽인가. land.gd의 _flood가 바위 속으로 치는 쪽이다. front라는 이름과 반대지만 심은 결과가 이 값에 맞춰져 있어 그대로 둔다."""
        best = np.full(self.y.shape, 99., np.float32)
        front = np.zeros(self.y.shape, bool)
        for row in self.info["walls"]:
            for a, b in zip(row["line"], row["line"][1:]):
                ax, az, bx, bz = a[0], a[1], b[0], b[1]
                dx, dz = bx - ax, bz - az
                t = np.clip(((self.X - ax) * dx + (self.Z - az) * dz) / (dx * dx + dz * dz), 0, 1)
                vx, vz = self.X - ax - t * dx, self.Z - az - t * dz
                d = np.hypot(vx, vz)
                near = d < best
                best[near] = d[near]
                front[near] = (vx * dz - vz * dx > 0)[near]
        return best, front

    def _busy(self):
        """전투터, 물건, 차는 줄, 다리. 실행 중의 풀도 비우는 자리라 여기에는 아무것도 보태지 않는다."""
        out = np.zeros(self.y.shape, bool)

        def capsule(a, b, r):
            dx, dz = b[0] - a[0], b[1] - a[1]
            t = np.clip(((self.X - a[0]) * dx + (self.Z - a[1]) * dz) / max(dx * dx + dz * dz, 1e-6), 0, 1)
            out[np.hypot(self.X - a[0] - t * dx, self.Z - a[1] - t * dz) <= r] = True
        for row in self.info["arenas"]:
            capsule(row["c"][::2], row["c"][::2], row["clear"] + 2)
        for row in self.info["props"]:
            capsule(row["at"][::2], row["at"][::2], 5.8 if row["kind"] == "portal" else 3.8)
        starts = [r["at"][::2] for r in self.info["props"] if r["kind"] in ("fire", "kickrock", "splash", "leaf", "snow")]
        for row in self.info["props"]:
            if row["kind"] == "dummy" and starts:
                at = row["at"][::2]
                capsule(min(starts, key=lambda s: math.dist(s, at)), at, 3)
        for row in self.info["links"]:
            capsule(row["from"][::2], row["to"][::2], row["w"] / 2 + 1.4)
        return out

    def _falls(self):
        """물이 벽선에 닿는 자리와, 이어지는 두 물길의 높이가 4 m 넘게 어긋나는 자리. 폭포의 발치다."""
        at = ((self.bits & WATER) > 0) & (self.wall < 4.5)
        mark, n = ndi.label(ndi.binary_dilation(at, iterations=4))
        out = [(float(self.X[mark == k][at[mark == k]].mean()), float(self.Z[mark == k][at[mark == k]].mean())) for k in range(1, n + 1)]
        ends = [p for f in self.info["floors"] if f["kind"] == "stream" for p in (f["pts"][0], f["pts"][-1])]
        for p in ends:
            for q in ends:
                spot = (p[0] + q[0]) / 2, (p[2] + q[2]) / 2
                if p[1] - q[1] > 4 and math.dist(p[::2][:2], q[::2][:2]) < 16 and all(math.dist(spot, o) > 22 for o in out):
                    out.append(spot)
        return out


def poses(survey):
    """표본의 나무(LOD0)와 돌. 나무는 [종, 변형, x, z, 가로, 세로], 돌은 [x, z, 반지름]."""
    size, trees, stones = {}, [], []
    for key, mesh, flags, pose, _ in survey.rows:
        if flags & 1:
            if not flags & 4:
                if mesh not in size:
                    size[mesh] = np.concatenate([part[1] for part in survey.meshes[mesh][1]])
                at = size[mesh] @ np.asarray(pose[1:], float)
                stones.append((float(pose[0][0]), float(pose[0][2]), float(np.hypot(at[:, 0], at[:, 2]).max())))
            continue
        kind, *rest = key.split("_")
        if flags & 6 or kind not in SPECIES or len(rest) != 2 or rest[0] != "0":
            continue
        trees.append((kind, int(rest[1]), float(pose[0][0]), float(pose[0][2]),
                      float(np.linalg.norm(pose[1])), float(np.linalg.norm(pose[2]))))
    return trees, stones


def families(survey):
    """종과 변형마다 세 거리 모델 가운데 가장 큰 반지름과 키. siting.gd의 tree_scale과 같다."""
    out = {}
    for key, mesh, flags, _, _ in survey.rows:
        kind, *rest = key.split("_")
        if flags & 1 or kind not in SPECIES or len(rest) != 2:
            continue
        verts = np.concatenate([part[1] for part in survey.meshes[mesh][1]])
        most = out.setdefault((kind, int(rest[1])), [0., 0.])
        most[0] = max(most[0], float(np.hypot(verts[:, 0], verts[:, 2]).max()))
        most[1] = max(most[1], float(np.ptp(verts[:, 1])))
    return out


class Spots:
    """자리마다 반지름이 다른 것들의 간격."""

    def __init__(self, rows=()):
        self.bins = {}
        for row in rows:
            self.add(*row)

    def add(self, x, z, r=0., tag=None):
        self.bins.setdefault((math.floor(x / 6), math.floor(z / 6)), []).append((x, z, r, tag))

    def near(self, x, z, reach):
        n = math.ceil(reach / 6)
        i, j = math.floor(x / 6), math.floor(z / 6)
        for a in range(i - n, i + n + 1):
            for b in range(j - n, j + n + 1):
                for row in self.bins.get((a, b), ()):
                    d = math.hypot(row[0] - x, row[1] - z)
                    if d <= reach:
                        yield d, row


def tree_gap(points):
    return cKDTree(np.asarray(points, float)[:, :2]) if len(points) else None
