"""Inspect the actual bridge exports without the original source sculpts.

B and F form one closed shell apiece. A uses the same stones as F, cut to the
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


def check(path, closed):
    parts, pigments = read_glb(path)
    require(pigments == {"Granite": PIGMENTS["Granite"]}, "granite pigment")
    require(parts.keys() == {"Arch", "Deck"}, "expected Arch and Deck")
    require(all(set(p) == {"Granite"} for p in parts.values()), "granite binding")
    triangles = np.concatenate([p["Granite"] for p in parts.values()])
    inspect_mesh(triangles, closed)
    print(path.name, len(triangles), "closed shell" if closed else "laid stone")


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


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--negative", action="store_true")
    parser.add_argument("--directory", type=Path, default=ROOT / "hongye")
    args = parser.parse_args()
    for asset in ("grotto/cave", "seokdeung/lantern"):
        _, pigments = read_glb(ROOT / (asset + ".glb"))
        require(pigments == {"Granite": PIGMENTS["Granite"]}, f"{asset} granite pigment")
    print("granite reference: grotto and lantern")
    for key in "abf":
        check(args.directory / f"{key}.glb", key in "bf")
    if args.negative:
        negative()
