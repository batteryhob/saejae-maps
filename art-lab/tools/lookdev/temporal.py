#!/usr/bin/env python3
"""Compare temporal changes in game renders on common, HUD-free regions.

Input: DIRECTORY/d-ford000-ref.png, d-ford000-edge2.png, etc. and d.log
from lookdev/render.gd. The optional unnumbered leading frame is excluded.
Typical: python3 temporal.py ../motion d-ford --json result.json
NumPy plus Pillow (fixed) or OpenCV headless 4.12 (fixed and pan).
No GUI, no generated or altered game images.
"""

import argparse
import json
from pathlib import Path
import re
import numpy as np

try:
    import cv2 as cv

    cv.setNumThreads(1)
except ImportError:
    from PIL import Image

    cv = None

BASE = (800, 450)
OCCLUSION = [(643, 0, 800, 171), (275, 0, 525, 103), (347, 183, 454, 343), (292, 382, 503, 450)]
CROPS = {
    "d-ford": {"willow": (105, 81, 288, 179), "grass": (75, 312, 281, 430)},
    "d-crest": {
        "cherry": (13, 24, 235, 144),
        "pine": (555, 40, 633, 136),
        "grass": (126, 326, 301, 434),
    },
}
STEPS = (8, 16)


def rect(box, shape):
    h, w = shape
    x, y, r, b = np.rint(np.array(box) * np.array([w / 800, h / 450] * 2)).astype(int)
    return np.s_[max(0, y) : min(h, b), max(0, x) : min(w, r)]


def base_mask(shape):
    a = np.ones(shape, np.uint8)
    a[:4, :] = a[-4:, :] = 0
    a[:, :4] = a[:, -4:] = 0
    for box in OCCLUSION:
        yy, xx = rect(box, shape)
        a[max(yy.start - 4, 0) : yy.stop + 4, max(xx.start - 4, 0) : xx.stop + 4] = 0
    return a


def yprime(bgr):
    if cv is None:
        return bgr.astype(np.float32) @ np.float32([0.0722, 0.7152, 0.2126])
    return cv.transform(bgr.astype(np.float32), np.float32([[0.0722, 0.7152, 0.2126]]))


def hi(y):
    if cv is None:
        g = np.pad(y, 1, mode="reflect")
        g = 0.25 * (g[:, :-2] + 2 * g[:, 1:-1] + g[:, 2:])
        return y - 0.25 * (g[:-2] + 2 * g[1:-1] + g[2:])
    return y - cv.GaussianBlur(y, (3, 3), 0)


def imread(path):
    if cv is None:
        with Image.open(path) as im:
            return np.asarray(im.convert("RGB"))[:, :, ::-1]
    return cv.imread(str(path))


def remap(image, p, linear=None):
    if linear is None:
        linear = cv.INTER_LINEAR
    return cv.remap(image, p, None, linear, borderMode=cv.BORDER_REPLICATE)


def flow(a, b):
    # Strong low-pass avoids following one-pixel details. The same reference
    # flow is applied to every treatment. Motion contains parallax and wind.
    def prepare(x):
        return cv.GaussianBlur(np.uint8(x + 0.5), (7, 7), 1.25)

    return cv.calcOpticalFlowFarneback(prepare(a), prepare(b), None, 0.5, 4, 29, 4, 7, 1.5, 0)


def alignment(a, b, base, pan):
    if not pan:
        return None, None, base.astype(bool), None
    # Symmetric midpoint resampling avoids comparing a blurred interpolated
    # frame to an untouched original. Reject occlusions and inconsistent flow.
    h, w = a.shape
    x, y = np.meshgrid(np.arange(w, dtype=np.float32), np.arange(h, dtype=np.float32))
    xy = np.stack([x, y], axis=-1)
    f, r = flow(a, b), flow(b, a)
    half = f * 0.5
    for _ in range(2):
        half = 0.5 * remap(f, xy - half)
    p, q = xy - half, xy + half
    err = 2 * half + remap(r, q)
    conf = (err[:, :, 0] ** 2 + err[:, :, 1] ** 2) < 1.15**2
    for coord in [p, q]:
        conf &= remap(base, coord, cv.INTER_NEAREST) > 0
        conf &= (
            (coord[:, :, 0] >= 3)
            & (coord[:, :, 0] < w - 3)
            & (coord[:, :, 1] >= 3)
            & (coord[:, :, 1] < h - 3)
        )
    return p, q, conf, f


def stats_add(acc, group, key, mask, da, db, a, b):
    if not np.any(mask):
        return
    l, r = da[mask], db[mask]
    dv = np.abs(l - r)
    vals = np.array(
        [
            dv.size,
            dv.sum(dtype=np.float64),
            0.5 * (np.abs(l).sum(dtype=np.float64) + np.abs(r).sum(dtype=np.float64)),
            np.abs(a[mask] - b[mask]).sum(dtype=np.float64),
            *(np.count_nonzero(dv >= t) for t in STEPS),
        ]
    )
    row = acc.setdefault(group, {}).setdefault(key, dict(totals=np.zeros_like(vals), pairs=[]))
    row["totals"] += vals
    row["pairs"].append(round(float(dv.mean()), 5))


def finalize(acc):
    out = {}
    for group, entries in acc.items():
        bylabel = out[group] = {}
        for key, row in entries.items():
            n, h, detail, luma, t8, t16 = row["totals"]
            bylabel[key] = {
                "sample_pixels": int(n),
                "hf_mean": h / n,
                "hf_level": detail / n,
                "luma_mean": luma / n,
                "hf_ge8_pct": 100 * t8 / n,
                "hf_ge16_pct": 100 * t16 / n,
                "pair_hf_means": row["pairs"],
            }
    return out


def evaluate(source, names, pan, prefix, rois=None):
    if pan and cv is None:
        raise ValueError("Install opencv-python-headless for pan compensation.")
    ref = names[0]
    prev = None
    acc = {}
    checks = []
    pairs = []
    for idx, collection in source:
        frame = collection[ref]
        shape = frame.shape[:2]
        if prev is None:
            base = base_mask(shape)
            boxes = dict(rois if rois is not None else CROPS.get(prefix, {}))
            offs = {k: np.zeros(2, dtype=float) for k in boxes}
            h, w = shape
        if not all(v is not None and v.shape == (h, w, 3) for v in collection.values()):
            raise ValueError(f"Frame {idx}: size/load mismatch.")
        if "same" in collection:
            drift = np.abs(frame.astype("int16") - collection["same"])
            checks.append([idx, int(drift.max()), int(np.count_nonzero(drift.max(2)))])
        here = {k: yprime(v) for k, v in collection.items()}
        if prev is None:
            prev = here
            continue
        p, q, valid, f = alignment(prev[ref], here[ref], base, pan)
        # Exclude UI/player and only count interior pixels. The two scene
        # regions follow their local median displacement under a small pan.
        regions = {"view": valid}
        ext = {}
        for tag, box in boxes.items():
            x, y, r, b = np.asarray(box) * np.array([w / 800, h / 450] * 2)
            step = np.zeros(2)
            offset = offs[tag]
            if pan:
                x0, y0, x1, y1 = np.rint(np.array([x, y, r, b]) + np.tile(offset, 2)).astype(int)
                sl = np.s_[max(y0, 0) : max(y1, 0), max(x0, 0) : max(x1, 0)]
                sample = f[sl][valid[sl]]
                if len(sample) >= 12:
                    step = np.median(sample, axis=0)
            bounds = np.rint(np.array([x, y, r, b]) + np.tile(offset + 0.5 * step, 2)).astype(int)
            offs[tag] += step
            x0, y0, x1, y1 = bounds
            visible = np.zeros_like(valid)
            sl = np.s_[max(y0, 0) : max(y1, 0), max(x0, 0) : max(x1, 0)]
            visible[sl] = valid[sl]
            ext[tag] = dict(
                box=bounds.tolist(),
                usable_percent=round(float(100 * visible.sum() / max(1, (x1 - x0) * (y1 - y0))), 2),
            )
            if visible.sum() >= 0.45 * (x1 - x0) * (y1 - y0):
                regions[tag] = visible
        if pan and valid.sum() < 0.5 * base.sum():
            raise ValueError("Insufficient pan alignment. Use smaller frame strides.")
        pairs.append(
            dict(frame=idx, usable_percent=round(float(100 * valid.sum() / base.sum()), 2), roi=ext)
        )
        for key in names:
            a, b = prev[key], here[key]
            if pan:
                a, b = remap(a, p, cv.INTER_CUBIC), remap(b, q, cv.INTER_CUBIC)
            da, db = hi(a), hi(b)
            for tag, region in regions.items():
                stats_add(acc, tag, key, region, da, db, a, b)
        prev = here
    if not pairs:
        raise ValueError("Need at least two consecutive frames.")
    return dict(
        viewport=[w, h],
        method="reference-flow-midpoint" if pan else "fixed",
        repeat_max_rgb_and_changed_pixels=checks,
        alignment=pairs,
        regions=finalize(acc),
    )


def discover(folder, prefix, labels, limit, initial=False):
    regex = re.compile(re.escape(prefix) + r"(\d+)-(.+)\.png$")
    paths = {}
    for f in folder.iterdir():
        hit = regex.fullmatch(f.name)
        if hit:
            rec = paths.setdefault(int(hit[1]), {})
            if hit[2] in rec:
                raise ValueError("Duplicate index")
            rec[hit[2]] = f
    if initial:
        paths[-1] = {f.name[len(prefix) + 1 : -4]: f for f in folder.glob(prefix + "-*.png")}
    ids = sorted(paths)[:limit]
    if not ids or ids != list(range(ids[0], ids[-1] + 1)):
        raise ValueError(f"No sequence or missing index {ids}")
    labels = labels or ["ref"] + sorted(set(paths[ids[0]]) - {"ref"})
    if len(set(labels)) != len(labels):
        raise ValueError("Duplicate label")
    for i in ids:
        missing = set(labels) - set(paths[i])
        if missing:
            raise ValueError(f"Frame {i} missing {missing}")

    def source():
        for i in ids:
            yield i, {k: imread(paths[i][k]) for k in labels}

    return source(), labels, ids


def mode_from_log(folder, prefix, ids):
    name = prefix.split("-", 1)[0]
    log = folder / (name + ".log")
    matcher = re.compile(re.escape(prefix) + r"(\d+)$")
    camera = {}
    if log.exists():
        for line in log.read_text().splitlines():
            if line.startswith("VIEW "):
                row = json.loads(line[5:])
                m = matcher.fullmatch(row[0] + "-" + row[1])
                if row[0] + "-" + row[1] == prefix:
                    camera[-1] = (row[2], row[3])
                elif m:
                    camera[int(m[1])] = (row[2], row[3])
    if set(ids) - set(camera):
        raise ValueError("Camera log incomplete. Pass --mode fixed or --mode pan explicitly.")
    return len(set(camera[i] for i in ids)) > 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("prefix")
    parser.add_argument("--labels", nargs="+", help="First is reference")
    parser.add_argument("--mode", choices=("auto", "fixed", "pan"), default="auto")
    parser.add_argument("--limit", type=int)
    parser.add_argument("--json", type=Path)
    parser.add_argument(
        "--include-initial",
        action="store_true",
        help="Use unnumbered leading frame (only for identical time step)",
    )
    parser.add_argument(
        "--roi",
        nargs=5,
        action="append",
        metavar=("NAME", "X", "Y", "R", "B"),
        help="Replace default ROIs in 800x450 canvas coordinates",
    )
    opts = parser.parse_args()
    source, labels, ids = discover(
        opts.folder, opts.prefix, opts.labels, opts.limit, opts.include_initial
    )
    pan = mode_from_log(opts.folder, opts.prefix, ids) if opts.mode == "auto" else opts.mode == "pan"
    boxes = {k: [int(v) for v in box] for k, *box in opts.roi} if opts.roi else None
    d = evaluate(source, labels, pan, opts.prefix, boxes)
    d.update(series=opts.prefix, frame_ids=ids)
    if any(row[1] for row in d["repeat_max_rgb_and_changed_pixels"]):
        raise ValueError("The A/A control changed within a tick")
    if opts.json:
        opts.json.write_text(json.dumps(d, indent=2) + "\n")
    print(opts.prefix, d["method"], d["viewport"], len(ids), "frames")
    if d["repeat_max_rgb_and_changed_pixels"]:
        print(
            "same vs reference max RGB delta",
            max(row[1] for row in d["repeat_max_rgb_and_changed_pixels"]),
        )
    print("region  variant       HFΔ   HFlevel   |ΔY|   >=8%  >=16%  vs first HFΔ%")
    for group, entries in d["regions"].items():
        baseline = entries[labels[0]]["hf_mean"]
        for k, r in entries.items():
            change = 100 * (r["hf_mean"] / baseline - 1) if baseline else float("nan")
            print(
                f"{group:7} {k:10} {r['hf_mean']:6.3f} {r['hf_level']:7.3f} {r['luma_mean']:7.3f} {r['hf_ge8_pct']:6.2f} {r['hf_ge16_pct']:6.2f} {change:7.2f}"
            )


if __name__ == "__main__":
    main()
