"""Rebuild the unpainted Higgsfield maquette on plumb axes. Y up, metres, +Z approach."""

from pathlib import Path
import math, json, struct, random
import numpy as np
from collections import defaultdict

D = Path(__file__).resolve().parent


def pavilion_textures():
    """Reuse the five original pigment scans embedded in the approved GLB."""
    b = (D.parents[1] / "jeongja/jeongja.glb").read_bytes()
    size = struct.unpack_from("<I", b, 12)[0]
    doc = json.loads(b[20 : 20 + size])
    images = {}
    for image in doc["images"]:
        view = doc["bufferViews"][image["bufferView"]]
        start = 28 + size + view.get("byteOffset", 0)
        images[image["name"]] = b[start : start + view["byteLength"]]
    return images


random.seed(318)
rnd = random.uniform
pi = math.pi


def vec(*a):
    return np.array(a, float)


Y = vec(0, 1, 0)
X = vec(1, 0, 0)
Z = vec(0, 0, 1)


def unit(v):
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-8)


def lerp(a, b, t):
    return a + (b - a) * t


groups = defaultdict(list)
mat_names = ["Pine", "Maru", "Giwa", "Granite", "Celadon"]


def push(node, mat, verts, uv, colors, faces, normals=None):
    v = np.array(verts, dtype=float)
    f = np.array(faces, int)
    u = np.array(uv, dtype=float)
    c = np.array(colors, dtype=float)
    if normals is None:
        n = unit(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]))
        if len(f) == 2 and len(v) == 4:
            n = np.tile(n.mean(axis=0), (len(v), 1))
        else:
            n = np.tile(n[0], (len(v), 1))
    else:
        n = np.array(normals)
    if c.ndim == 0:
        c = np.array([c] * 3)
    if c.ndim == 1:
        c = np.tile(c, (len(v), 1))
    groups[node, mat].append((v, unit(n), u, c, f))


def write(file, paint, *, scene="Gwan", generator="Saejae / fitted tiled gwan", palette=None):
    materials = mat_names if palette is None else palette
    b = bytearray()
    g = {
        "asset": {"version": "2.0", "generator": generator},
        "scenes": [{"nodes": [], "name": scene}],
        "scene": 0,
        "nodes": [],
        "meshes": [],
        "accessors": [],
        "bufferViews": [],
        "materials": [],
        "buffers": [],
    }

    def buf(data):
        b.extend(bytes(-len(b) % 4))
        o = len(b)
        b.extend(data)
        g["bufferViews"].append(dict(buffer=0, byteOffset=o, byteLength=len(data)))
        return len(g["bufferViews"]) - 1

    def acc(x):
        if x.ndim == 1:
            small = x.max() < 65535
            a = {
                "bufferView": buf(x.astype("<u2" if small else "<u4").tobytes()),
                "count": len(x),
                "componentType": 5123 if small else 5125,
                "type": "SCALAR",
            }
        else:
            x = x.astype("<f4")
            a = {
                "bufferView": buf(x.tobytes()),
                "count": len(x),
                "componentType": 5126,
                "type": "VEC" + str(x.shape[1]),
                "min": x.min(0).tolist(),
                "max": x.max(0).tolist(),
            }
        g["accessors"].append(a)
        return len(g["accessors"]) - 1

    if paint:
        images = pavilion_textures()
        g.update(
            images=[],
            textures=[],
            samplers=[dict(magFilter=9729, minFilter=9987, wrapS=10497, wrapT=10497)],
        )
    for i, m in enumerate(materials):
        p = dict(metallicFactor=0, roughnessFactor=0.94)
        if paint:
            g["images"].append(dict(bufferView=buf(images[m]), mimeType="image/jpeg", name=m))
            g["textures"].append(dict(source=i, sampler=0))
            p["baseColorTexture"] = dict(index=i)
        else:
            p["baseColorFactor"] = [0.43, 0.43, 0.43, 1]
        g["materials"].append(dict(name=m, pbrMetallicRoughness=p))
    count = 0
    nodes = {}
    for (name, mat), chunk in groups.items():
        if name not in nodes:
            ix = len(g["nodes"])
            nodes[name] = ix
            g["scenes"][0]["nodes"].append(ix)
            g["nodes"].append(dict(name=name, mesh=ix))
            g["meshes"].append(dict(name=name, primitives=[]))
        off = np.cumsum([0] + [len(q[0]) for q in chunk])
        v, n, u, c = [np.vstack([q[j] for q in chunk]) for j in range(4)]
        f = np.vstack([q[4] + k for k, q in zip(off, chunk)])
        A = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1)
        f = f[A > 1e-9]
        assert (
            np.all(np.isfinite(v))
            and np.min(np.linalg.norm(n, axis=1)) > 0.99
            and len(u) == len(n) == len(v) == len(c)
        )
        if name == "Posts":
            # Keep the identical shader's shade transitions at the foot and lintel.
            # The GLTF node transform restores the exact shaft in world space.
            scale = np.ptp(v[:, 1]) / (2.94 - 0.275)
            shift = float(v[:, 1].min() - 0.275 * scale)
            g["nodes"][nodes[name]].update(translation=[0, shift, 0], scale=[float(scale)] * 3)
            v = (v - [0, shift, 0]) / scale
        data = dict(POSITION=acc(v), NORMAL=acc(n), TEXCOORD_0=acc(u))
        if paint:
            data["COLOR_0"] = acc(np.clip(c, 0, 1) ** 1.85)
        count += len(f)
        g["meshes"][nodes[name]]["primitives"].append(
            dict(attributes=data, indices=acc(f.flatten()), material=materials.index(mat))
        )
    b.extend(bytes(-len(b) % 4))
    g["buffers"] = [dict(byteLength=len(b))]
    js = json.dumps(g, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    Path(file).write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(js) + len(b), len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(b), b"BIN\0")
        + b
    )
    print(file, count, "triangles in", len(g["nodes"]), "nodes")


def face(node, mat, p, shade=1, axis=0, meter=1, offset=None):
    p = np.array(p)
    u = unit(p[1] - p[0])
    w = unit(p[-1] - p[0])
    uv = np.c_[(p - p[0]) @ u, (p - p[0]) @ w]
    if axis == 0:
        uv = uv[:, ::-1]
    uv = uv / np.array([1.37, 2.24]) / meter / 2.5 + (
        [rnd(0, 1), rnd(0, 1)] if offset is None else offset
    )
    push(node, mat, p, uv, shade, [[0, k, k + 1] for k in range(1, len(p) - 1)])


def beam(node, m, ctr, size, t=1, dir=None):
    w = np.array(size) * 0.5
    a = np.asarray(ctr)
    long_axis = np.argmax(w) if dir is None else dir
    for i in range(3):
        j, k = (i + 1) % 3, (i + 2) % 3
        for s in (-1, 1):
            o = a + np.eye(3)[i] * s * w[i]
            u = np.eye(3)[j] * w[j]
            v = np.eye(3)[k] * w[k] * s
            f = 1 if i != 1 else (0.76 if s < 0 else 1.0)
            face(
                node,
                m,
                [o - u - v, o + u - v, o + u + v, o - u + v],
                np.array(t) * f,
                axis=int(j != long_axis),
            )


def path(node, m, path, profile, shade=1.0, up=Y, close=True, caps=True, soft=False, scale=1.0):
    # Orthonormal sweep. Positive local area looks down the path towards the viewer.
    p = np.array(path)
    a = unit(np.gradient(p, axis=0))
    b = unit(np.cross(up, a))
    c = unit(np.cross(a, b))
    pro = np.asarray(profile, float)
    if pro.ndim == 2:
        pro = np.tile(pro[None, :, :], (len(p), 1, 1))
    v = p[:, None] + b[:, None] * pro[:, :, 0:1] + c[:, None] * pro[:, :, 1:2]
    length = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    npts = pro.shape[1]
    fac = shade if not callable(shade) else 1
    colors = (
        np.tile(np.ones(3) * fac, (len(p), 1))
        if not callable(shade)
        else np.array([np.ones(3) * shade(i, len(p)) for i in range(len(p))])
    )
    start = rnd(0, 1)
    vt = length / (scale * 1.52 * 2.5) + rnd(0, 1)
    if soft:
        sn = unit(np.cross(np.roll(v, -1, 1) - np.roll(v, 1, 1), np.gradient(v, axis=0)))
    for j in range(npts if close else npts - 1):
        k = (j + 1) % npts
        nxt = start + np.linalg.norm(pro[0, k] - pro[0, j]) / (scale * 0.8 * 2.5)
        vv = np.vstack((v[:, j], v[:, k]))
        cc = np.vstack((colors, colors))
        uv = np.vstack((np.c_[vt * 0 + start, vt], np.c_[vt * 0 + nxt, vt]))
        normal = unit(np.cross(v[:, k] - v[:, j], np.gradient(v[:, j] + v[:, k], axis=0)))
        nn = np.vstack((sn[:, j], sn[:, k])) if soft else np.vstack((normal, normal))
        l = len(p)
        f = []
        for i in range(l - 1):
            f.extend([[i, i + l, i + l + 1], [i, i + l + 1, i + 1]])
        if node == "Giwa":
            cross_wash = np.array([0.63, 0.88, 1.025, 1.04, 0.96, 0.78, 0.62])
            cc[:l] *= cross_wash[j]
            cc[l:] *= cross_wash[k]
        push(node, m, vv, uv, cc, f, nn)
        start = nxt
    if caps:
        face(node, m, v[0, ::-1], colors[0])
        face(node, m, v[-1], colors[-1])


def tube(node, m, p, r, shade=1, seg=10, up=Y, soft=True):
    pr = [(math.cos(i * 2 * pi / seg), math.sin(i * 2 * pi / seg)) for i in range(seg)]
    path(node, m, p, np.array(pr) * r, shade, up, soft=soft)


def stone(node, x, z, y, w, d, h):
    # Dressed granite with broken corners, level upper and lower bearing faces.
    u = w * 0.5
    v = d * 0.5
    l = min(u, v)
    pts = [
        (-u + l * 0.24, -v),
        (u - l * 0.19, -v),
        (u, -v + l * 0.21),
        (u, v - l * 0.23),
        (u - l * 0.29, v),
        (-u + l * 0.19, v),
        (-u, v - l * 0.25),
        (-u, -v + l * 0.26),
    ]
    rings = []
    for lev, scale in [
        (0, 0.975),
        (0.12, 1),
        (0.89, 0.84 if node == "Piers" else 0.993),
        (1, 0.78 if node == "Piers" else 0.947),
    ]:
        rings.append(
            [
                vec(
                    x + ax * scale + rnd(-0.012, 0.012),
                    y + h * (lev + rnd(-0.04, 0.04) * (lev not in (0, 1))),
                    z + az * scale + rnd(-0.012, 0.012),
                )
                for ax, az in pts
            ]
        )
    for j in range(3):
        for i in range(8):
            l = (i + 1) % 8
            face(
                node,
                "Granite",
                [rings[j][i], rings[j + 1][i], rings[j + 1][l], rings[j][l]],
                rnd(0.87, 1) * [0.6, 0.81, 0.95][j],
                axis=1,
                meter=1.13,
            )
    face(node, "Granite", rings[0], 0.57)
    face(node, "Granite", rings[-1][::-1], 0.91)
