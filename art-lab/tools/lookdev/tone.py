"""Spatial measures of matched 16:9 Godot gameplay renders (NumPy and Pillow).

Usage: python3 tone.py DIRECTORY [--json report.json]
Match a-road100-{ref,pick,same}.png etc. A repeated control must match exactly.
Run per resolution. Static edges include valid brush and geometry detail.
A drop in this measure alone cannot establish less temporal shimmer.
"""

import argparse
import hashlib
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image

# Conservative rectangles for mini-map, place title, avatar and bottom prompts
# in these gameplay cameras. First three match lookdev/temporal.py at 800x450.
# Exclude the whole lower prompt strip. These are not material or depth masks.
EXCLUDE = [(643, 0, 800, 171), (275, 0, 525, 103), (347, 183, 454, 343), (0, 382, 800, 450)]
METRICS = ("fine", "local", "chroma", "sat_pct", "luma")


def region(height, width):
    if width * 9 != height * 16:
        raise ValueError("Check HUD bounds before measuring non-16:9 renders")
    keep = np.ones((height, width), dtype=bool)
    keep[:4] = keep[-4:] = keep[:, :4] = keep[:, -4:] = False
    for box in EXCLUDE:
        a, b, c, d = (round(v * width / 800) for v in box)
        keep[max(0, b - 4):d + 4, max(0, a - 4):c + 4] = False
    return keep


def measure(image, keep):
    rgb = image.astype(np.float32)
    y = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    # Same 3x3 binomial high-pass as temporal.py, in 8-bit display luma.
    blur = (y[:, :-2] + 2 * y[:, 1:-1] + y[:, 2:]) * 0.25
    blur = (blur[:-2] + 2 * blur[1:-1] + blur[2:]) * 0.25
    fine = np.abs(y[1:-1, 1:-1] - blur)[keep[1:-1, 1:-1]]
    # Measure changes at larger scales separately from pixel-size marks.
    # Average 8x8 cells per tile, using only fully retained tiles.
    cell = round(y.shape[1] / 160)
    tile = 8 * cell
    h, w = np.array(y.shape) // tile
    shape = (h, 8, cell, w, 8, cell)
    tiles = y[:h * tile, :w * tile].reshape(shape).mean(axis=(2, 5))
    valid = keep[:h * tile, :w * tile].reshape(shape).all(axis=(1, 2, 4, 5))
    local = tiles.std(axis=(1, 3))[valid]
    if not local.size:
        raise ValueError("No complete HUD-free tile")
    pixels = rgb[keep]
    bright = pixels.max(axis=1)
    chroma = bright - pixels.min(axis=1)
    saturation = 100 * chroma / np.maximum(bright, 1)
    values = (fine.mean(), local.mean(), chroma.mean(), saturation.mean(), y[keep].mean())
    return {name: round(float(value), 4) for name, value in zip(METRICS, values)}


def read(path):
    with Image.open(path) as im:
        return np.asarray(im.convert("RGB"))


def review(folder):
    pairs = {}
    shape = None
    for path in sorted(folder.glob("*-pick.png")):
        match = re.fullmatch(r"([a-f]-[\w-]+)-pick\.png", path.name)
        if not match:
            continue
        site = match[1]
        paths = {tag: folder / f"{site}-{tag}.png" for tag in ("ref", "pick", "same")}
        ref, pick, same = (read(p) for p in paths.values())
        if not np.array_equal(ref, same):
            raise ValueError(f"{site} has a different repeated control")
        if shape is None:
            shape = ref.shape
            keep = region(*shape[:2])
        if ref.shape != shape or pick.shape != shape:
            raise ValueError(f"{site} has a mismatched resolution")
        pairs[site] = {
            "ref": measure(ref, keep),
            "pick": measure(pick, keep),
            "mean_abs_rgb_change": round(float(np.abs(ref[keep].astype(float) - pick[keep]).mean()), 4),
            "sha256": {k: hashlib.sha256(p.read_bytes()).hexdigest() for k, p in paths.items()},
        }
    if not pairs:
        raise ValueError("No matching pick images")
    return {
        "width": shape[1], "height": shape[0], "pixels": int(keep.sum()),
        "excluded_at_800x450": EXCLUDE, "mask_pad_px": 4,
        "tile_px": 8 * round(shape[1] / 160), "views": pairs,
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("folder", type=Path)
    cli.add_argument("--json", type=Path)
    args = cli.parse_args()
    report = review(args.folder)
    print("ref -> pick".ljust(22), *(f"{name:>15}" for name in METRICS))
    for label, row in report["views"].items():
        print(f"{label:22}", *(f"{row['ref'][k]:6.2f} → {row['pick'][k]:6.2f}" for k in METRICS))
    if args.json:
        args.json.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
