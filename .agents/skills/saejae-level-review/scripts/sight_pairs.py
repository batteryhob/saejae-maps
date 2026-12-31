"""Reconcile gl_sight.gd crop and full-frame measurements against the same targets."""
from collections import Counter
import argparse
import json
from pathlib import Path

from seasonal_play import MOTION, lines, require, sources


def read(path):
    return json.loads(path.read_bytes())


def load(root, fields, size):
    pairs = {}
    for field in fields:
        log = lines(root/(field+".log"))
        report = read(root/field/(field+"-glsight.json"))
        require(report["frame"] == size and report["map"] == field, f"wrong frame {field}")
        end = f"맵 {field} 단서 {len(report['pairs'])}개:"
        require(sum(line.startswith(end) for line in log) == 1, f"incomplete {field} run")
        for stand, info in report["stands"].items():
            require(info["floor"], f"no ground contact {stand}")
        require(Counter(q["verdict"] for q in report["pairs"]) == report["count"],
                f"inconsistent verdicts {field}")
        for row in report["pairs"]:
            name = row["pair"]
            require(name not in pairs and name.startswith(field+"_"), f"unexpected pair {name}")
            pairs[name] = row
    return pairs


def check(old, new):
    key = old["pair"]
    require("first" in new, f"no first frame for {key} ({new['verdict']})")
    require(new["kind"] == old["type"], f"target type changed {key}")
    for k in ("foot", "camera", "yaw_deg", "pitch_deg", "fov_deg", "mark", "mark_r_m"):
        require(old["first"][k] == new["first"][k], f"{k} changed at {key}")


def recheck(old, current):
    return old["window"] == "full" or current["verdict"] != "clear" or current["first"]["keep"] < 0.6


def regressed(result):
    """Flag blocked clues and any previously clear clue which now needs a turn."""
    return bool(set(result["count"])-{"clear", "turn"}) or any(
        before == "clear" and after != "clear" for before, after in result["changes"].values()
    )


def verify(base, crop_root, full_root, runtime, fields=MOTION):
    source = sources(runtime)
    for folder in (crop_root, full_root):
        if folder:
            require((folder/"sources.sha256").read_text().strip() == source, f"wrong source {folder}")
    ref = {r["pair"]: r for r in read(base)["targets"] if r["map"] in fields}
    crop = load(crop_root, fields, [128, 128])
    require(set(crop) == set(ref), "Missing or unexpected crop pairs: " + str(set(crop)^set(ref)))
    again = set()
    for key, row in ref.items():
        check(row, crop[key])
        if recheck(row, crop[key]):
            again.add(key)
    if full_root is None:
        return {f: sorted(k for k in again if k.startswith(f+"_")) for f in fields}
    full = load(full_root, sorted({p[0] for p in again}), [1280, 720])
    require(again <= set(full) <= set(ref), f"missing {again-set(full)}, extra {set(full)-set(ref)}")
    rows, changes = [], {}
    for key, old in ref.items():
        chosen = full.get(key, crop[key])
        check(old, chosen)
        item = dict(map=old["map"], pair=key, type=old["type"], window="crop",
                    first=chosen["first"], verdict=chosen["verdict"])
        if "best" in chosen:
            item["best"] = chosen["best"]
        if key in full:
            item["window"] = "full"
            item["crop"] = crop[key]
        if old["verdict"] != chosen["verdict"]:
            changes[key] = [old["verdict"], chosen["verdict"]]
        rows.append(item)
    return dict(runtime_sha256=source, count=Counter(r["verdict"] for r in rows), changes=changes, targets=rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("crop", type=Path)
    parser.add_argument("--runtime", type=Path, required=True)
    parser.add_argument("--full", type=Path, help="Omit to list full-frame cases for --only")
    parser.add_argument("--baseline", type=Path, default=Path("docs/nature/checks/gl-sight.json"))
    args = parser.parse_args()
    result = verify(args.baseline, args.crop, args.full, args.runtime)
    print(json.dumps(result, indent=1, allow_nan=False))
    if args.full and regressed(result):
        raise SystemExit(1)
