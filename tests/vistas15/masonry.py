"""Inspect the actual bridge exports without the original source sculpts.

B and F form one closed shell apiece. K has closed courses and vault stones. A uses the same stones as F, cut to the
terrain on the approach and reseated on the slope. Weld UV, paint and Arch/Deck seams by position
for inspection only. No repair, welding or rewriting of the game assets.
"""
import argparse
from pathlib import Path

import numpy as np

from eaves import PIGMENTS, ROOT, read_glb, require


def inspect_mesh(triangles, closed):
    side = triangles[:, 1:] - triangles[:, :1]
    require(np.all(np.linalg.norm(np.cross(side[:, 0], side[:, 1]), axis=1) > 0),
            "zero-area triangle")
    _, indices = np.unique(triangles.reshape(-1, 3), axis=0, return_inverse=True)
    faces = indices.reshape(-1, 3)
    require(len(np.unique(np.sort(faces, axis=1), axis=0)) == len(faces),
            "duplicate triangle")
    directed = faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    require(len(np.unique(directed, axis=0)) == len(directed), "folded or branched edge")
    if closed:
        _, counts = np.unique(np.sort(directed, axis=1), axis=0, return_counts=True)
        require(np.all(counts == 2), "open shell")


def underside(arch, x, z):
    # Rasterize projected triangles locally, keeping the lowest hit from below.
    height = np.full((len(x), len(z)), np.inf)
    lo, hi = arch.min(axis=1), arch.max(axis=1)
    left = x.searchsorted(lo[:, 0])
    right = x.searchsorted(hi[:, 0], side="right")
    front = z.searchsorted(lo[:, 2])
    back = z.searchsorted(hi[:, 2], side="right")
    for idx in np.flatnonzero((left < right) & (front < back)):
        a, b, c = arch[idx]
        u, v = b - a, c - a
        det = u[0] * v[2] - u[2] * v[0]
        if abs(det) < 1e-12:
            continue
        rows, cols = slice(left[idx], right[idx]), slice(front[idx], back[idx])
        dx, dz = x[rows, None] - a[0], z[None, cols] - a[2]
        i = (dx * v[2] - dz * v[0]) / det
        j = (dz * u[0] - dx * u[2]) / det
        hit = (i >= -1e-9) & (j >= -1e-9) & (i + j <= 1 + 1e-9)
        patch = height[rows, cols]
        np.minimum(patch, a[1] + i * u[1] + j * v[1], where=hit, out=patch)
    return height


def check_west_vault(arch):
    """Sample the central 40 m along three lines, including both faces of the ring."""
    dx = np.arange(-2000, 2001) / 100
    # Nominal inner arc in ungraded asset space. Allow for bevels, the key
    # stone and the continuous bedding behind the narrow radial joints.
    expected = -24.95 + np.sqrt(22.6**2 - dx**2)
    height = underside(arch, dx - 2.2, np.array([-1.5, 0.0, 1.5]))
    delta = height - expected[:, None]
    require(np.all((-0.18 < delta) & (delta < 0.30)), "K west vault profile")
    require(np.mean(delta < 0.04) > 0.95, "K west exposed arch bedding")

    # Look at both faces above the key, staying clear of the vertical joint.
    for sign in (-1, 1):
        faces = arch[:, :, [0, 2, 1]] * [1, sign, 1]
        face = underside(faces, -2.2 + np.array([-.45, -.25, .25, .45]), np.array([-.65, -.55]))
        require(np.all(face < -1.62), "K west gap over keystone")


def check_soffit(arch, width, name):
    """Sample the underside at 1 cm spacing in the middle four metres.

    Stay inside the edge stones. Compare across the span at the same X so
    neither the arch profile nor the steep deck on A counts as a protrusion.
    """
    x = np.arange(-200, 201) / 100
    half = round(width * 0.32 * 100)
    z = np.arange(-half, half + 1) / 100
    height = underside(arch, x, z)
    require(np.isfinite(height).all(), f"{name} missing soffit")
    # Both neighbours 20 cm away must be higher. A cross slope alone is fine.
    step = 20
    drop = np.minimum(height[:, :-2 * step], height[:, 2 * step:]) - height[:, step:-step]
    row, col = np.unravel_index(drop.argmax(), drop.shape)
    peak = drop[row, col]
    require(peak <= 0.10, f"{name} soffit protrusion {peak:.3f} m at x={x[row]}, z={z[col + step]}")
    return peak


def check(path, closed):
    parts, pigments = read_glb(path)
    require(pigments == {"Granite": PIGMENTS["Granite"]}, "granite pigment")
    require(parts.keys() == {"Arch", "Deck"}, "expected Arch and Deck")
    require(all(set(p) == {"Granite"} for p in parts.values()), "granite binding")
    triangles = np.concatenate([p["Granite"] for p in parts.values()])
    inspect_mesh(triangles, closed)
    if path.stem == "k":
        check_west_vault(parts["Arch"]["Granite"])
    peak = check_soffit(parts["Arch"]["Granite"], {"a": 2.0, "k": 3.2}.get(path.stem, 3.4), path.name)
    print(path.name, len(triangles), "closed shell" if closed else "laid stone",
          f"soffit protrusion {peak * 1000:.1f} mm")


def negative():
    v = np.array([[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]], dtype=float)
    t = v[[[0, 1, 2], [1, 0, 3], [2, 1, 3], [0, 2, 3]]]
    inspect_mesh(t, True)
    inspect_mesh(t[:-1], False)
    bent = t.copy()
    bent[0] = t[0, ::-1]
    for bad, closed, reason in [
        (v[[[0, 0, 1]]], False, "zero-area triangle"),
        (np.concatenate([t, t[:1, ::-1]]), False, "duplicate triangle"),
        (bent, False, "folded or branched edge"),
        (t[:-1], True, "open shell"),
    ]:
        try:
            inspect_mesh(bad, closed)
        except ValueError as exc:
            require(str(exc) == reason, f"expected {reason}, got {exc}")
        else:
            raise ValueError(f"accepted {reason}")
        print("rejected", reason)

    # A slope is fine. Add a local 15 cm protrusion below it.
    slope = np.array([[-2, 1, -1], [2, -1, -1], [2, -1, 1], [-2, 1, 1]], dtype=float)
    arch = slope[[[0, 1, 2], [2, 3, 0]]]
    check_soffit(arch, 2.0, "slope")
    stone = [[[-0.1, 0.05, 0], [0, -0.15, 0.1], [0.1, -0.05, 0]]]
    try:
        check_soffit(np.concatenate([arch, stone]), 2.0, "test")
    except ValueError as exc:
        require(str(exc).startswith("test soffit protrusion 0.150 m"), str(exc))
    else:
        raise ValueError("accepted soffit protrusion")
    print("rejected soffit protrusion")

    slab = slope * [15, 0, 2] - [0, 0.5, 0]
    try:
        check_west_vault(slab[[[0, 1, 2], [2, 3, 0]]])
    except ValueError as exc:
        require(str(exc) == "K west vault profile", str(exc))
    else:
        raise ValueError("accepted flat deck in place of west vault")
    print("rejected flat west deck")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--negative", action="store_true")
    parser.add_argument("--directory", type=Path, default=ROOT / "hongye")
    args = parser.parse_args()
    for asset in ("grotto/cave", "seokdeung/lantern"):
        _, pigments = read_glb(ROOT / (asset + ".glb"))
        require(pigments == {"Granite": PIGMENTS["Granite"]}, f"{asset} granite pigment")
    print("granite reference: grotto and lantern")
    for key in "abfk":
        check(args.directory / f"{key}.glb", key in "bfk")
    if args.negative:
        negative()
