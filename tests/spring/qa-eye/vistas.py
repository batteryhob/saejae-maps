"""Imported QA-only validations and comparison from tests/viewpoints/vistas.py."""
import math
from pathlib import Path


def verify_rows(rows):
    if not rows or len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Empty views or duplicate ID")
    for r in rows:
        if r.get("shot", True) is not True:
            raise ValueError("This runner expects photos for every viewpoint")
        if not (r["map"].isascii() and r["map"].isalnum()
                and r["id"].startswith(r["map"]+"-") and Path(r["id"]).name == r["id"]):
            raise ValueError("Invalid map or shot")
        if not all(math.isfinite(r[k]) for k in ("x", "y", "z", "yaw_deg", "pitch_deg")):
            raise ValueError("Invalid coordinates")
        for area in r.get("reserve", []):
            l, t, right, bottom = area["rect"]
            if not (0 <= l < right <= 1 and 0 <= t < bottom <= 1 and area["why"].strip()):
                raise ValueError("Bad framing region for "+r["id"])


def compare(rows, before, now):
    old = {r["id"]: r for r in before}
    if set(old) != {r["id"] for r in rows}:
        raise ValueError("Different viewpoints")
    changes = []
    for r in now:
        prev = old[r["id"]]
        for k in ["camera", "player", "requested"]:
            if math.dist(prev[k], r[k]) > 0.02:
                changes.append((r["id"], k))
        for k in ["yaw_deg", "pitch_deg", "aspect", "fov"]:
            if abs(prev[k]-r[k]) > 0.01:
                changes.append((r["id"], k))
        delta = sum(a != b for u, v in zip(prev["range_m"], r["range_m"], strict=True)
                    for a, b in zip(u, v, strict=True))
        if delta:
            changes.append((r["id"], "layer 1", delta))
        print(r["id"], "different PNG" if r["image_sha256"] != prev["image_sha256"]
              else "identical PNG", "layer 1 sample deltas", delta)
    if changes:
        raise ValueError("Check geometry or viewpoint changes: "+str(changes))
