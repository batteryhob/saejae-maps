"""Fit two specific unpainted Higgsfield sculpts to their surveyed abutments.

The inputs use different orientations, top profiles and openings. They are
not interchangeable. Reuse the gate exporter and the pavilion granite scan.
"""

import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import fast_simplification as fs
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gwan"))
import common

SOURCES = {
    "f": "89c89444bc6974171f6fb15c4b13143b6ece343fc3086a9d11d59f33e2f4f833",
    "b": "e0e8ee49dd46d41dcb8fcf621cfd2c8e19ec47a8ba0da1d1653c4b23f4b8dc9f",
}

# Half the deck's length, and the fall per metre of the tapered ends past it.
ENDS = {"f": (12.042, 0.60), "b": (7.022, 0.64)}

# Beside the low end people step onto the kerb from the map's toe, which falls 0.5 per metre from the
# deck's edge at 1.70 (src/geo/solids.gd _toe()). How far along the deck that toe reaches, the width from
# which the kerb falls with it, and the sides in Z where it does. That leaves the lip 7 cm over the foot.
TOES = {"f": (-10.04, 1.73, (-1, 1)), "b": (-6.72, 1.75, (-1,))}
TOE_GRADE = 0.5
ROUND = 0.025  # half the width of the rounded arris
RUNOUT = 0.45  # length over which the dressing dies out along the kerb
KERB = 0.12  # depth of the kerb's face that takes up the change


def read_sculpt(source: Path, expected_sha: str):
    b = source.read_bytes()
    if hashlib.sha256(b).hexdigest() != expected_sha:
        raise ValueError(f"{source}: unexpected Higgsfield mesh for this fit")
    g, access, _ = _glb(b)
    part = g["meshes"][0]["primitives"][0]
    v = access(part["attributes"]["POSITION"]).astype(float)
    f = access(part["indices"]).reshape((-1, 3))
    # Weld the source UV seams before decimating.
    v, inv = np.unique(v, axis=0, return_inverse=True)
    return v, inv[f]


def _glb(b):
    n = struct.unpack_from("<I", b, 12)[0]
    g = json.loads(b[20 : 20 + n])
    data = b[28 + n :]

    def access(i):
        a = g["accessors"][i]
        view = g["bufferViews"][a["bufferView"]]
        components = {"VEC3": 3, "VEC2": 2, "SCALAR": 1}[a["type"]]
        return np.frombuffer(
            data,
            dtype={5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]],
            count=a["count"] * components,
            offset=view.get("byteOffset", 0) + a.get("byteOffset", 0),
        ).reshape((-1, components))

    return g, access, data


def norm(a):
    return a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-10)


def facing(v, f):
    cross = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    normals = np.zeros_like(v)
    for i in range(3):
        np.add.at(normals, f[:, i], cross)
    return norm(normals)


def relief(v, f):
    # Capture small hollows from the sculpt, relative to their neighbouring faces.
    n = facing(v, f)
    edges = f[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    diff = v[edges[:, 1]] - v[edges[:, 0]]
    r = np.linalg.norm(diff, axis=1)
    w = 1 / np.maximum(0.008, r)
    mat = coo_matrix((w, edges.T), shape=(len(v),) * 2).tocsr()
    mat = mat + mat.T
    den = np.maximum(1e-6, np.asarray(mat.sum(1)))

    def smooth(a):
        return mat @ a / den

    avg = smooth(v)
    fine = np.sum((avg - v) * n, axis=1)
    for _ in range(6):
        avg = smooth(avg)
    broad = np.sum((avg - v) * n, axis=1)
    occ = np.clip(7.5 * broad + 7 * fine, -0.14, 0.88)
    return n, occ


def smooth(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def recess(k, x):
    deck, fall = ENDS[k]
    return np.maximum(abs(x) - deck, 0.0) * fall


def ffit(v):
    x, y, z = v.T
    # Centre the throat on the combined path and creek, below the deck midpoint.
    xx = PchipInterpolator(
        [-0.50, -0.461, -0.375, -0.315, 0.0, 0.315, 0.375, 0.457, 0.5],
        [-13.0, -11.12, -7.95, -6.27, -0.78, 4.72, 6.42, 10.64, 13.2],
    )(x)
    # The source road curves up towards midspan. Retain the masonry beneath.
    deck = PchipInterpolator(
        np.linspace(-0.5, 0.5, 21),
        [
            0.023,
            0.025,
            0.034,
            0.049,
            0.064,
            0.08,
            0.097,
            0.115,
            0.124,
            0.128,
            0.131,
            0.126,
            0.123,
            0.111,
            0.095,
            0.079,
            0.065,
            0.054,
            0.043,
            0.032,
            0.029,
        ],
    )(x)
    d = y - deck
    edge = smooth(0.087, 0.102, abs(z - 0.002))
    # A flat treading line and a slightly raised kerb at the edges
    low = d * 28.5 - (0.131 - deck) * 23.0 * smooth(0.005, 0.126, -d)
    high = 0.012 + 0.024 * np.tanh(125 * d) + edge * 0.017 * smooth(0.0, 0.024, d)
    yy = high + (low - high) * smooth(0.011, 0.028, -d)
    # Recess both tapered ends in the actual stone approaches.
    yy -= recess("f", xx)
    # Seat the foot blocks in the walls.
    yy -= 0.88 * smooth(4.5, 7.8, -yy)
    zz = (z - 0.0012) * 13.84
    return np.c_[xx, yy, zz]


def dress_vault(data, f):
    """Dress F's hanging fragments back into the curved underside, before shading.

    Measured along the fitted sculpt, the ring stands about 21 cm proud of
    the barrel. Follow its tangent through the crown and into each shoulder.
    Leave a little of the original variation at the stone joints.
    """
    x, y, z = data.T
    arc = CubicSpline(
        [-4.6, -3.8, -2.6, -1.5, -0.5, 0.6, 1.7, 2.5, 3.3, 4.1],
        [-3.40, -2.40, -1.69, -1.35, -1.27, -1.52, -2.00, -2.66, -3.79, -5.38],
    )(np.clip(x, -4.6, 4.1))
    seat = arc + 0.21
    taper = smooth(-4.6, -3.4, x) * smooth(4.1, 3.2, x)
    depth = 1 - smooth(0.06, 0.39, y - seat)
    # Keep the wall vertices and their one-ring neighbourhood fixed. Their
    # normals control which samples lay.py uses to construct A's approaches.
    taper *= 1 - smooth(0.65, 1.0, abs(z))
    border = f[(abs(z[f]) > 1.0).any(axis=1)]
    taper[border] = 0.0
    # Taper around the longer edges of the decimated sculpt. A triangle
    # crossing the protected band must not flip as one corner moves up.
    delta = (seat - y) * taper * depth * 0.82

    def normal(points):
        a, b, c = points[f].transpose(1, 0, 2)
        return np.cross(b - a, c - a)

    before = normal(data)
    threshold = 0.12 * np.sum(before * before, axis=1)
    for _ in range(32):
        moved = data.copy()
        moved[:, 1] += delta
        inverted = np.sum(before * normal(moved), axis=1) < threshold
        if not inverted.any():
            data[:, 1] += delta
            return
        delta[f[inverted]] *= 0.5
    raise ValueError("Rebedding the barrel would overturn a stone face")


def bfit(v):
    x, y, z = v.T
    # Centre the throat on the diagonal path below. The heavy shoulders disappear into the banks.
    xx = PchipInterpolator(
        [-0.50, -0.45, -0.29, -0.20, -0.163, 0.015, 0.19, 0.228, 0.32, 0.45, 0.5],
        [-7.93, -7.42, -6.0, -4.91, -4.08, 0.0, 4.11, 4.96, 6.12, 7.36, 7.86],
    )(x)
    dd = PchipInterpolator(
        np.arange(-0.49, 0.491, 0.05),
        [
            0.111,
            0.125,
            0.129,
            0.132,
            0.135,
            0.137,
            0.138,
            0.138,
            0.139,
            0.140,
            0.141,
            0.142,
            0.142,
            0.143,
            0.1436,
            0.1438,
            0.143,
            0.141,
            0.134,
            0.124,
        ],
    )(np.minimum(x, 0.46))
    diff = y - dd
    # The rustic carved coping is just proud of the plane of the deck.
    high = 0.009 + 0.037 * np.tanh(180 * diff)
    low = PchipInterpolator(
        [-0.32, -0.24, -0.17, -0.1, -0.078, -0.05, -0.015, 0, 0.06],
        [-9.55, -6.22, -3.9, -1.74, -1.16, -0.71, -0.25, 0, 0.38],
    )(diff)
    yy = high + (low - high) * smooth(0.005, 0.017, -diff)
    yy -= recess("b", xx)
    zz = 18.0 * z
    zz += np.sign(z) * np.clip((abs(z) - 0.060) * 6, 0, 0.13) * smooth(-0.54, -0.11, yy)
    return np.c_[xx, yy, zz]


def clean_shell(f):
    """Drop only collapsed two-sided fins and tetrahedra after baking surface shading."""
    # Simplification leaves reverse-wound doublets on the coping.
    # Removing just one of the opposite faces would leave a crack.
    _, ids, counts = np.unique(np.sort(f, axis=1), axis=0, return_inverse=True, return_counts=True)
    if counts.max() > 2:
        raise ValueError("Unexpected stack of granite triangles")
    order = np.argsort(ids)
    pairs = f[order[counts[ids[order]] == 2]].reshape(-1, 2, 3)
    if len(pairs):
        reversed_faces = pairs[:, 1, ::-1]
        opposite = [
            np.all(pairs[:, 0] == np.roll(reversed_faces, n, axis=1), axis=1) for n in range(3)
        ]
        if not np.any(opposite, axis=0).all():
            raise ValueError("Duplicate faces do not have opposite winding")
    f = f[counts[ids] == 1]

    # Two tiny tetrahedra in F each share an edge with the main span.
    # Follow only ordinary edges to recover the continuous outside shell.
    edges = np.vstack((f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]))
    _, ids, owners = np.unique(
        np.sort(edges, axis=1), axis=0, return_inverse=True, return_counts=True
    )
    order = np.argsort(ids)
    pairs = order[owners[ids[order]] == 2].reshape(-1, 2) % len(f)
    graph = coo_matrix((np.ones(len(pairs)), pairs.T), shape=(len(f), len(f)))
    _, labels = connected_components(graph, directed=False)
    sizes = np.bincount(labels)
    main = sizes.argmax()
    if sizes[main] <= 4:
        raise ValueError("Missing main surface")
    for fragment in np.flatnonzero(sizes):
        if fragment == main:
            continue
        tetra = f[labels == fragment]
        if len(tetra) != 4 or len(np.unique(tetra)) != 4:
            raise ValueError("Unexpected detached fragment")
    return f[labels == main]


def crease(f, columns, axis, at, near):
    """Split the edges that cross a plane where near() accepts the crossing, so the shell can fold there.

    Both faces of an edge share the new vertex, which keeps the shell closed. Also returns the parent of each face.
    """
    v = columns[0]
    ends, ids = np.unique(
        np.sort(f[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0, return_inverse=True
    )
    i, j = ends.T
    g = v[:, axis] - at
    crossing = (g[i] > 0) != (g[j] > 0)
    w = g[i] / np.where(crossing, g[i] - g[j], 1.0)
    cut = crossing & (w > 0.02) & (w < 0.98) & near(v[i] + (v[j] - v[i]) * w[:, None])
    fresh = np.full(len(ends), -1)
    fresh[cut] = len(v) + np.arange(cut.sum())
    i, j, w = i[cut], j[cut], w[cut]
    columns = [np.concatenate((a, a[i] + ((a[j] - a[i]).T * w).T)) for a in columns]

    # Turn each face until its cut edges come first.
    middle = fresh[ids].reshape(-1, 3)
    count = (middle >= 0).sum(axis=1)
    whole, one, two = (np.flatnonzero(count == k) for k in range(3))
    first = np.where(count == 1, middle.argmax(axis=1), middle.argmin(axis=1) + 1)
    turn = (first[:, None] + [0, 1, 2]) % 3
    a, b, c = np.take_along_axis(f, turn, axis=1).T
    p, q, _ = np.take_along_axis(middle, turn, axis=1).T
    pieces = [np.c_[a, p, c][one], np.c_[p, b, c][one]]
    pieces += [np.c_[p, b, q][two], np.c_[a, p, q][two], np.c_[a, q, c][two]]
    return np.vstack([f[whole], *pieces]), np.concatenate((whole, one, one, two, two, two)), columns


def dress_kerb(k, f, paved, data, n, uv, c):
    """Bring the kerb's outer lip down beside the exposed toe. Paint and UV stay as they were on the stone."""
    end, start, sides = TOES[k]

    def beyond(z):
        return np.max([side * z for side in sides], axis=0) - start

    def near(p):
        x, y, z = p.T
        return (x < end + RUNOUT + 1e-6) & (y + recess(k, x) > -KERB) & (beyond(z) > -ROUND - 1e-6)

    columns = [data, n, uv, c]
    for axis, at in (
        *((2, side * (start + r)) for side in sides for r in (-ROUND, ROUND)),
        (0, end),
        (0, end + RUNOUT / 2),
        (0, end + RUNOUT),
    ):
        f, parent, columns = crease(f, columns, axis, at, near)
        paved = paved[parent]
    data, n, uv, c = columns
    x, y, z = data.T
    out = beyond(z)
    drop = TOE_GRADE * np.where(out < ROUND, np.maximum(out + ROUND, 0.0) ** 2 / (4 * ROUND), out)
    drop *= (1.0 - smooth(end, end + RUNOUT, x)) * smooth(-KERB, 0.0, y + recess(k, x))
    moved = drop > 0.0
    data[:, 1] -= drop
    n[moved] = facing(data, f)[moved]
    return f, paved, data, n, uv, c


def check_granite(path, reference, data, n, uv, c):
    """Check all retained corners after writing, including seams between materials."""
    doc, access, binary = _glb(path.read_bytes())
    if [node["name"] for node in doc["nodes"]] != list(reference):
        raise ValueError("Granite parts changed during export")
    values = {
        "POSITION": data,
        "NORMAL": common.unit(n),
        "TEXCOORD_0": uv,
        "COLOR_0": np.c_[c, c, c] ** 1.85,
    }
    granite = common.pavilion_textures()["Granite"]
    points = []
    for node in doc["nodes"]:
        name = node["name"]
        (primitive,) = doc["meshes"][node["mesh"]]["primitives"]
        material = doc["materials"][primitive["material"]]
        texture = material["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        image = doc["images"][doc["textures"][texture]["source"]]
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        if material["name"] != "Granite" or binary[start : start + view["byteLength"]] != granite:
            raise ValueError(f"{name}: wrong pigment")
        corners = access(primitive["indices"]).ravel()
        for attr, original in values.items():
            actual = access(primitive["attributes"][attr])[corners]
            if not np.array_equal(actual, original[reference[name]].astype("<f4")):
                raise ValueError(f"{name}: {attr} changed during cleanup")
            if attr == "POSITION":
                points.append(actual)
    _, shell = np.unique(np.vstack(points), axis=0, return_inverse=True)
    shell = shell.reshape(-1, 3)

    # Every retained edge must have two faces, one in each direction.
    e = np.vstack((shell[:, [0, 1]], shell[:, [1, 2]], shell[:, [2, 0]]))
    _, counts = np.unique(np.sort(e, axis=1), axis=0, return_counts=True)
    if np.any(counts != 2) or len(np.unique(e, axis=0)) != len(e):
        raise ValueError("Open or folded granite surface")


def write_granite(target, scene, generator, parts, data, n, uv, c):
    """Export a closed stone mesh. Share seam and pigment checks between bridges and caves."""
    common.groups.clear()
    reference = {}
    for name, faces in parts.items():
        reference[name] = faces.ravel()
        ii, ids = np.unique(reference[name], return_inverse=True)
        common.push(
            name, "Granite", data[ii], uv[ii], np.c_[c, c, c][ii], ids.reshape(-1, 3), n[ii]
        )
    target.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=target.parent) as temp:
        file = Path(temp) / target.name
        common.write(file, True, scene=scene, generator=generator, palette=["Granite"])
        check_granite(file, reference, data, n, uv, c)
        file.replace(target)


def process(k, source, output):
    v, f = read_sculpt(source, SOURCES[k])
    if k == "f":
        v = v[:, [2, 1, 0]] * [1, 1, -1]
    data = ffit(v) if k == "f" else bfit(v)
    # Allow a small drip edge past the width of the stone walk.
    z = data[:, 2]
    z -= 0.075 * smooth(1.3, 1.59, -z) * smooth(-0.62, -0.095, data[:, 1])
    z[:] = np.sign(z) * np.where(
        abs(z) < 1.76, abs(z), 1.76 + 0.18 * np.tanh((abs(z) - 1.76) / 0.19)
    )
    data, f = fs.simplify(data.copy(), f.astype(np.int32), target_count=60000, agg=5.0)
    tri = data[f]
    keep = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) > 1.0e-8
    verts, f = np.unique(f[keep], return_inverse=True)
    data = data[verts]
    f = f.reshape(-1, 3)
    if k == "f":
        dress_vault(data, f)
    n, occ = relief(data, f)
    n[np.linalg.norm(n, axis=1) < 0.9] = [0.0, 1.0, 0.0]
    x, y, z = data.T
    # Dry pigment naturally darkens in the joints and under the arch.
    c = 0.96 - occ * 0.82 - 0.14 * smooth(0.4, 4.0, -y) - 0.15 * smooth(0.1, 0.8, -n[:, 1])
    c -= 0.06 * (1.0 - smooth(0.5, 1.64, abs(z))) * (1.0 - smooth(-1.0, 0.0, y))
    c = np.clip(c, 0.20, 1.0)
    uv = np.c_[x + 0.50 * z, y + 0.91 * z] / [3.4, 4.5]
    f = clean_shell(f)
    paved = (y[f].mean(axis=1) > -0.07) & (n[f, 1].mean(axis=1) > 0.38)
    f, paved, data, n, uv, c = dress_kerb(k, f, paved, data, n, uv, c)
    write_granite(
        output / (k + ".glb"),
        "Hongye",
        "Saejae / fitted stone span",
        {"Arch": f[~paved], "Deck": f[paved]},
        data,
        n,
        uv,
        c,
    )
    print("bounds", data.min(0), data.max(0), "loads", np.percentile(c, [1, 5, 50, 95]))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("key", choices=SOURCES)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    if (args.output / (args.key + ".glb")).resolve() == args.source.resolve():
        cli.error("Use a separate directory for the fitted bridge.")
    process(args.key, args.source, args.output)
