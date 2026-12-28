"""Measure atlas coverage and the visible pink area of two distant groups.

These are CPU estimates before presentation compression. They do not model
every Godot sampler or MSAA resolve. Requires NumPy and Pillow.
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

# Half-open, measured on the D crest sweep at 960 x 540. Lock the camera.
BOXES = ((200, 254, 265, 299), (664, 255, 704, 291))


def samples(source):
    with Image.open(source) as image:
        alpha = image.getchannel("A")
    result = {}
    for name, x, y, base in (("pine", 0, 0, 0.29), ("cherry", 1, 0, 0.44), ("maple", 0, 1, 0.44)):
        values = []
        for level in range(7):
            size = alpha.width >> level
            part = alpha.resize((size, size), Image.Resampling.BOX).crop(
                (x * size // 2, y * size // 2, (x + 1) * size // 2, (y + 1) * size // 2)
            )
            a = np.asarray(part, dtype=np.float32) / 255
            ratio = float(np.mean(a >= base))
            if level == 0:
                target = ratio
            values.append([round(ratio, 4), round(float(np.quantile(a, 1 - target)), 4)])
        result[name] = dict(cutoff=base, box_coverage_and_equivalent_threshold=values)
    return result


def compare(sweep):
    records = {}
    labels = dict(json.loads((sweep / "d.json").read_text())["variants"])
    for tag, code in (("ref", "000000"), ("e1", "000010"), ("e2", "000020"), ("same", "000000")):
        if labels[tag] != code:
            raise ValueError(f"Wrong recipe for {tag}")
        path = sweep / f"d-crest-{tag}.png"
        with Image.open(path) as image:
            if image.size != (960, 540):
                raise ValueError("Check camera and output resolution before sampling")
            r, g, b = np.asarray(image.convert("RGB"), dtype=np.int16).transpose(2, 0, 1)
        mask = ((r - g) > 30) & ((r - b) > 12) & ((b - g) > 4)
        counts = [int(mask[y:bottom, x:right].sum()) for x, y, right, bottom in BOXES]
        records[tag] = dict(
            sha256=hashlib.sha256(path.read_bytes()).hexdigest(), pixels=counts, total=sum(counts)
        )
    if records["ref"] != records["same"] or not records["ref"]["total"]:
        raise ValueError("Missing or unstable cherry groups")
    return records


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("sweep", type=Path)
    args = cli.parse_args()
    atlas = args.prepared / "overlay/art/shared/sprays.png"
    print(json.dumps(dict(atlas=samples(atlas), boxes=BOXES, crest=compare(args.sweep)), indent=2))
