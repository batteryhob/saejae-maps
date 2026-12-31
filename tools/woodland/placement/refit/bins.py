"""runtime/survey.gd가 적은 실제 모델과 변환을 읽고, 후보 자리를 넣어 다시 적는다."""
import struct

import numpy as np

POSE = np.dtype("<12f")


class Survey:
    """모델, 지면, 놓인 것. solver/solve.cpp가 읽는 형식 그대로다."""

    def __init__(self, path):
        self.raw = raw = open(path, "rb").read()
        self.at = 0
        self.meshes = []
        for _ in range(self._int()):
            stone, surfaces = self._int(), []
            for _ in range(self._int()):
                shader = self._text()
                n = self._int()
                verts = self._array("<f4", 3 * n).reshape(-1, 3)
                idx = self._array("<u4", self._int())
                if not len(idx):
                    idx = np.arange(n, dtype="<u4")
                colour = uv = None
                if not stone:
                    colour = self._array("<f4", 4 * n).reshape(-1, 4)
                    if shader.endswith("/snow/leaves.gdshader"):
                        uv = self._array("<f4", 2 * n).reshape(-1, 2)
                surfaces.append((shader, verts, idx.reshape(-1, 3), colour))
            self.meshes.append((stone, surfaces))
        head = self._array("<f4", 3)
        self.origin, self.cell = head[:2].astype(float), float(head[2])
        self.nx, self.nz = self._int(), self._int()
        self.heights = self._array("<f4", self.nx * self.nz).reshape(self.nz, self.nx)
        self.split = self.at
        self.rows = []
        for _ in range(self._int()):
            key, mesh, flags = self._text(), self._int(), self._int()
            pose = self._array("<f4", 12).reshape(4, 3)
            self.rows.append((key, mesh, flags, pose, self._array("<f4", 4)))
        assert self.at == len(raw)

    def _int(self):
        self.at += 4
        return struct.unpack_from("<I", self.raw, self.at - 4)[0]

    def _text(self):
        n = self._int()
        self.at += n
        return self.raw[self.at - n:self.at].decode()

    def _array(self, kind, count):
        out = np.frombuffer(self.raw, kind, count, self.at)
        self.at += out.nbytes
        return out

    def write(self, path, rows):
        """같은 모델과 지면에 다른 배치를 적는다."""
        with open(path, "wb") as out:
            out.write(self.raw[:self.split])
            out.write(struct.pack("<I", len(rows)))
            for key, mesh, flags, pose, data in rows:
                name = key.encode()
                out.write(struct.pack("<I", len(name)) + name + struct.pack("<II", mesh, flags))
                out.write(np.asarray(pose, "<f4").tobytes() + np.asarray(data, "<f4").tobytes())

    def height(self, x, z):
        """충돌면과 같은 삼각형 높이. 사각형은 (x+1, z)와 (x, z+1)을 잇는 선으로 나뉜다."""
        g = (np.array([x, z], float) - self.origin) / self.cell
        i = np.clip(np.floor(g).astype(int), 0, (self.nx - 2, self.nz - 2))
        u, v = g - i
        a, b = self.heights[i[1], i[0]], self.heights[i[1], i[0] + 1]
        c, d = self.heights[i[1] + 1, i[0]], self.heights[i[1] + 1, i[0] + 1]
        return float(a + (b - a) * u + (c - a) * v if u + v <= 1 else d + (c - d) * (1 - u) + (b - d) * (1 - v))


def _smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bend(p, tag):
    """silhouette.gdshaderinc의 두 굽은 수관. solver/solve.cpp의 deform과 같다."""
    p = p.astype(float).copy()
    if not .10 <= tag <= .85:
        return p
    on = p[:, 1] > .9
    h, a = p[on, 1] - .9, _smooth(.9, 5.2, p[on, 1])
    turn = a * (1 - a)
    if tag < .42:
        p[on] = np.c_[p[on, 0] * (1 - .185 * a) + .088 * h + 1.14 * turn, p[on, 1] + .099 * h * a,
                      p[on, 2] * (1 - .116 * a) - .083 * h]
    else:
        p[on] = np.c_[p[on, 0] * (1 + .118 * a) - .132 * h, p[on, 1] - .128 * h * a,
                      p[on, 2] * (1 + .039 * a) + .92 * turn]
    return p


def shape(survey, row):
    """한 그루의 (세계 좌표 꼭짓점, 삼각형, 잎인가) 목록."""
    key, mesh, flags, pose, data = row
    out = []
    for shader, verts, idx, _ in survey.meshes[mesh][1]:
        local = bend(verts, float(data[3])) if not flags & 1 else verts
        # Godot의 Basis는 열이 축이다. 자료에는 x, y, z 축을 차례로 적는다.
        out.append((local @ np.asarray(pose[1:], float) + pose[0], idx,
                    shader.rsplit("/", 1)[-1] in ("leaves.gdshader", "grove.gdshader", "birch.gdshader")))
    return out
