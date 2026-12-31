"""Reconcile automatic and prior-angle GL probes. Never relax sight_pairs.check.

Run with CROP --runtime GAME to plan, then add --full FULL and --locked LOCKED.
Each run directory has sources.sha256, <field>.log and <field>/<field>-glsight.json.
Use --full --only=<pairs> for both extra passes and --locked=<baseline JSON>
only for the last one. Never mix automatic and forced rows in a directory.
"""
import argparse
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".agents/skills/saejae-level-review/scripts"))
import sight_pairs as sight
from seasonal_play import require

CHECKS = ROOT / "docs/seasons/checks"
KEYS = ("foot", "camera", "yaw_deg", "pitch_deg", "fov_deg", "mark", "mark_r_m", "mark_by")


def baseline(fields, weather, coal):
    refs, digests, files = {}, {}, {}
    for path in (weather, coal):
        if path is None:
            continue
        data = path.read_bytes()
        report = json.loads(data)
        digest = sha256(data).hexdigest()
        require(Counter(r["verdict"] for r in report["targets"]) == report["count"], f"bad counts in {path}")
        for row in report["targets"]:
            f, key = row["map"], row["pair"]
            if f not in fields or (coal and (f in "jkl") != (path == coal)):
                continue
            require(key.startswith(f+"_") and key not in refs and "first" in row, f"invalid baseline {key}")
            refs[key], digests[f], files[f] = row, digest, str(path.resolve())
    require(set(files) == set(fields), "missing baseline fields")
    return refs, digests, files


def delta(old, row, crop=False):
    # A small prop may use its own mesh in a crop and a sphere at full resolution.
    ref = old.get("crop", old) if crop else old
    before, after = ref.get("first", old["first"]), row.get("first", {})
    diff = {k: [before[k], after.get(k)] for k in KEYS if before[k] != after.get(k)}
    if row["kind"] != old["type"]:
        diff["kind"] = [old["type"], row["kind"]]
    if not diff:
        sight.check(dict(old, first=before), row)
    return diff


def visible(frame):
    return frame.get("keep", -1) >= 0.5 and any(px > 0 for px in frame.get("art_px", []))


def verify(args):
    fields = args.fields
    require(fields and len(set(fields)) == len(fields) and set(fields) <= set(sight.MOTION), "invalid fields")
    require(not args.locked or args.full, "--locked requires --full")
    refs, digests, files = baseline(fields, args.baseline or CHECKS/"gl-weather.json",
                                    args.coal or (None if args.baseline else CHECKS/"gl-coal.json"))
    source = sight.sources(args.runtime)

    def load(folder, selected, size, locked=False):
        require((folder/"sources.sha256").read_text().strip() == source, f"wrong source {folder}")
        rows = sight.load(folder, selected, size)
        for key, row in rows.items():
            require(key in refs, f"unexpected {key}")
            if locked:
                require(row.get("locked_sha256") == digests[key[0]], f"wrong lock {key}")
            else:
                require("locked_sha256" not in row, f"forced sample in automatic run {key}")
        return rows

    def grouped(keys):
        return {f: sorted(k for k in keys if k.startswith(f+"_")) for f in fields}

    crop = load(args.crop, fields, [128, 128])
    require(crop.keys() == refs.keys(), f"missing crop {refs.keys()-crop.keys()}")
    changed, again = {}, set()
    for key, row in crop.items():
        if diff := delta(refs[key], row, crop=True):
            changed[key] = {"crop": diff}
        if key in changed or sight.recheck(refs[key], row):
            again.add(key)
    full = {}
    if args.full:
        full = load(args.full, sorted({p[0] for p in again}), [1280, 720])
        require(again <= full.keys(), f"missing full {again-full.keys()}")
        for key, row in full.items():
            if diff := delta(refs[key], row):
                changed.setdefault(key, {})["full"] = diff
    result = dict(runtime_sha256=source, baseline=files, baseline_sha256=digests, total=len(refs),
                  full=grouped(again), locked=grouped(changed), changed_pairs=changed,
                  exact_count=len(refs)-len(changed), changed_count=len(changed), full_count=len(again),
                  exact_pairs=sorted(refs.keys()-changed.keys()))
    if not args.full:
        return dict(result, status="plan")

    locked = load(args.locked, sorted({p[0] for p in changed}), [1280, 720], True) if args.locked else {}
    require(locked.keys() <= changed.keys(), f"extra locked {locked.keys()-changed.keys()}")
    failed, changes, targets = {}, {}, []
    for key, old in refs.items():
        row = full.get(key, crop[key])
        verdict = row["verdict"]
        reasons = []
        if old["verdict"] != verdict:
            changes[key] = [old["verdict"], verdict]
        if verdict not in ("clear", "turn") or (old["verdict"] == "clear" and verdict != "clear"):
            reasons.append(f"automatic {old['verdict']} -> {verdict}")
        if "first" not in row or not visible(row.get("best" if verdict == "turn" else "first", {})):
            reasons.append("no visible automatic frame")
        if row["kind"] != old["type"] or crop[key]["kind"] != old["type"]:
            reasons.append("target type changed")
        if key in changed:
            if key not in locked:
                reasons.append("missing locked measurement")
            else:
                view = locked[key]
                changed[key]["locked"] = view
                if diff := delta(old, view):
                    changed[key]["locked_delta"] = diff
                    reasons.append("prior view not reproduced")
                if view["verdict"] != "clear" or not visible(view.get("first", {})):
                    reasons.append("not visible at prior angle")
        if reasons:
            failed[key] = reasons
        item = dict(row, map=old["map"], type=row["kind"], window="full" if key in full else "crop")
        if key in full:
            item["crop"] = crop[key]
        targets.append(item)
    return dict(result, status="review" if failed else "checked", failures=failed, changes=changes,
                count=Counter(r["verdict"] for r in targets), targets=targets)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("crop", type=Path)
    parser.add_argument("--runtime", type=Path, required=True)
    parser.add_argument("--fields", default=sight.MOTION)
    parser.add_argument("--baseline", type=Path, help="Override the default weather + JKL coal reference")
    parser.add_argument("--coal", type=Path, help="Override JKL only")
    parser.add_argument("--full", type=Path)
    parser.add_argument("--locked", type=Path)
    try:
        report = verify(parser.parse_args())
        print(json.dumps(report, indent=1, allow_nan=False))
    except (ValueError, KeyError, TypeError, OSError) as exc:
        parser.error(str(exc))
    if report["status"] == "review":
        raise SystemExit(1)
