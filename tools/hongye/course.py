"""Set B's string course, brackets and niches back into one granite wall.

The sculpt carries a second moulding under the coping that A and F do not have, and its arch
stones step in and out near the crown. Only points move, along the width and a little within
the face. The triangles, the coping, the deck, the soffit and the round of the arch stay as
fit.py made them. Run it on any export of `fit.py b`, whether or not the kerb has been dressed.
The output is marked, so it cannot be set back twice.

    python3 -B tools/hongye/course.py hongye/b.glb hongye/b.glb
"""

import argparse
import json
import struct
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.sparse import coo_matrix

import fit

FITTED, SET_BACK = "Saejae / fitted stone span", "Saejae / fitted stone span, plain wall"
TOP = -0.10  # everything from here up belongs to fit.py
JOINT = 0.12  # relief kept between neighbouring stones under the coping
STEP = 0.35  # share of each step between the arch stones that is taken out


def set_back(v, f, fixed):
    """Return the points with both side faces laid on one quiet, slightly battered wall."""
    x, y, z = v.T
    out = abs(z)
    h = y + 0.64 * np.maximum(abs(x) - 7.022, 0.0)  # bfit() bends every course down past the ends
    ring = np.hypot(x - 0.05, y + 5.96) - 4.36  # height above the round of the soffit

    # F stands on one plane under its coping. B gets the same, from its frieze to its spandrels.
    wall = PchipInterpolator([-1.3, -0.86, -0.45, TOP], [1.585, 1.578, 1.605, 1.655])(
        np.clip(h, -1.3, TOP)
    )
    wall += 0.075 * (z < 0) * fit.smooth(-0.62, -0.095, h)  # the drip edge process() adds here
    wall += 0.12 * fit.smooth(5.5, 6.2, abs(x))  # the rubble piers stand out from the span
    # How far each course stood out from that wall: frieze, string course, brackets.
    proud = np.interp(
        h,
        [-0.93, -0.86, -0.68, -0.645, -0.43, -0.39, TOP],
        [-0.013, 0.062, 0.058, 0.178, 0.168, 0.0, 0.02],
    )
    # Keep a trace of the upright joints, and none along the edges of the string course.
    joint = JOINT * fit.smooth(0.01, 0.06, abs(h + 0.41)) * fit.smooth(0.01, 0.06, abs(h + 0.665))
    laid = wall + joint * (out - wall - proud)
    # Lower down the stones keep their own faces and lose a part of each step between them.
    crown = fit.smooth(-2.6, -1.7, h) * fit.smooth(5.6, 5.0, abs(x)) * fit.smooth(0.06, 0.28, ring)
    eased = out + STEP * crown * (wall + 0.10 * fit.smooth(1.04, 0.0, ring) - out)

    belt = fit.smooth(-0.94, -0.87, h) * fit.smooth(TOP, TOP - 0.015, h)
    reach = fit.smooth(-0.32, -0.20, out - wall) * (h < TOP)  # the niches, but not the end faces
    reach[fixed] = 0.0
    new = v.copy()
    new[:, 2] += np.sign(z) * reach * (eased + belt * (laid - eased) - out)

    # The undersides of the old mouldings now lie in the wall. Ease them apart where they fold over.
    edges = f[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    near = coo_matrix((np.ones(len(edges)), edges.T), shape=(len(v),) * 2).tocsr()
    near = near.multiply(1.0 / near.sum(axis=1)).tocsr()
    flat = f[(belt * reach)[f].min(axis=1) > 0.5]
    facing = np.sign(z[flat[:, 0]])
    for _ in range(200):
        a, b, c = new[flat].transpose(1, 0, 2)
        folded = np.unique(flat[facing * np.cross(b - a, c - a)[:, 2] < 1e-6])
        if not len(folded):
            break
        new[folded, :2] += 0.5 * (near[folded] @ new[:, :2] - new[folded, :2])
    return new


def paint(v, f):
    """Shade the stone by the rules of fit.process()."""
    x, y, z = v.T
    n, occ = fit.relief(v, f)
    c = 0.96 - occ * 0.82 - 0.14 * fit.smooth(0.4, 4.0, -y) - 0.15 * fit.smooth(0.1, 0.8, -n[:, 1])
    c -= 0.06 * (1.0 - fit.smooth(0.5, 1.64, abs(z))) * (1.0 - fit.smooth(-1.0, 0.0, y))
    c = np.clip(c, 0.20, 1.0) ** 1.85
    uv = np.c_[x + 0.50 * z, y + 0.91 * z] / [3.4, 4.5]
    return {"POSITION": v, "NORMAL": n, "TEXCOORD_0": uv, "COLOR_0": np.c_[c, c, c]}


def process(source, target):
    doc, access, data = fit._glb(bytearray(source.read_bytes()))
    if doc["asset"]["generator"] != FITTED:
        raise ValueError(f"{source}: expected a fresh export of fit.py b")
    arch, deck = (doc["meshes"][node["mesh"]]["primitives"][0] for node in doc["nodes"])
    rows = [{k: access(i) for k, i in part["attributes"].items()} for part in (arch, deck)]
    count = len(rows[0]["POSITION"])
    # The parts meet at equal positions. Weld them so that the shading runs across the seam.
    v, own = np.unique(np.vstack([r["POSITION"] for r in rows]), axis=0, return_inverse=True)
    paved = own[access(deck["indices"]).ravel().astype(int) + count]
    f = np.r_[own[access(arch["indices"]).ravel()], paved].reshape(-1, 3)
    new = set_back(v.astype(float), f, paved).astype("<f4")

    moved = np.any(new != v, axis=1)
    fresh = np.zeros(len(v), bool)
    fresh[f[moved[f].any(axis=1)]] = True  # the neighbours' shading changes too
    fresh[paved] = False
    fresh &= v[:, 1] < TOP
    for name, value in paint(new.astype(float), f).items():
        rows[0][name][fresh[own[:count]]] = value[own[:count][fresh[own[:count]]]]
    points = rows[0]["POSITION"]
    box = {"min": points.min(axis=0).tolist(), "max": points.max(axis=0).tolist()}
    doc["accessors"][arch["attributes"]["POSITION"]].update(box)

    doc["asset"]["generator"] = SET_BACK
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    size = 28 + len(head) + len(data)
    target.write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, size, len(head), b"JSON")
        + head
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    print(target, moved.sum(), "of", len(v), "points moved")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("target", type=Path)
    args = cli.parse_args()
    process(args.source, args.target)
