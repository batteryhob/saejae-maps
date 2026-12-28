"""Review 18 real gameplay frames, including a walk and a turn in each map.

Large tiles tolerate leaves moving between frames and minor MSAA differences.
Keep the reference small and separate from the playable package. Never refresh
it from CI, headless survey data or diagnostic cameras.
"""
import json
from pathlib import Path

from PIL import Image, ImageStat

from camera_reference import same_fov, same_transform

REFERENCE = Path(__file__).with_name("entry_colours.json")
# 8-bit RGB distance averaged across the frame and the four worst 80px cells.
# The local check catches a bare bend even when the lower meadow still renders.
MAX_MEAN = 3.0
MAX_LOCAL = 15.0


def signature(path):
    with Image.open(path) as image:
        if image.size != (1280, 720):
            raise ValueError(f"{path}: expected a 1280x720 gameplay capture")
        rgb = image.convert("RGB")
        return [[round(value) for value in ImageStat.Stat(rgb.crop((x, y, x+80, y+80))).mean]
                for y in range(0, 720, 80) for x in range(0, 1280, 80)]


def distance(actual, expected):
    if len(actual) != 144 or len(expected) != 144:
        raise ValueError("Missing regions in visual review")
    def delta(a, b):
        if len(a) != 3 or len(b) != 3:
            raise ValueError("Malformed patch")
        return sum(abs(x - y) for x, y in zip(a, b)) / 3

    changes = sorted(delta(a, b) for a, b in zip(actual, expected))
    return {"mean": sum(changes) / len(changes), "local": sum(changes[-4:]) / 4}


def survey(folder, frames):
    return {f["image"]: {"pose": f["camera"], "fov": f["fov"], "cells": signature(folder / f["image"])}
            for group in frames.values() for f in group}


def validate(folder, frames, report):
    expected = json.loads(REFERENCE.read_text())
    actual = survey(folder, frames)
    if actual.keys() != expected.keys():
        raise ValueError("Unreviewed view set")
    failures, result = [], {}
    for key, data in actual.items():
        ref = expected[key]
        if not same_transform(data["pose"], ref["pose"]) or not same_fov(data["fov"], ref["fov"]):
            failures.append(key + " pose changed")
        score = distance(data["cells"], ref["cells"])
        result[key] = score
        if score["mean"] > MAX_MEAN or score["local"] > MAX_LOCAL:
            failures.append(f"{key} RGB deviations {score}")
    report.write_text(json.dumps(result, indent=2)+"\n")
    if failures:
        raise ValueError("Visual review required\n" + "\n".join(failures))
    print("MATCH", len(actual), "gameplay frames against the reviewed colours")
