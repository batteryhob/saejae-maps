#!/usr/bin/env python3
"""Measure water at recorded summer pad positions. Never launches a playthrough."""

import argparse
import gzip
import hashlib
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from collections import namedtuple
from pathlib import Path


HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / ".agents/skills/saejae-level-review/scripts"))
# What play.copy_project() and qa-ground/tool.py take from a project. A manifest may name no more.
from runtime_files import RUNTIME as GAME

Frame = namedtuple(
    "Frame",
    "rid tick physics x y z grounded walking floor carrying step "
    "reach run wet side shore depth surface bed",
)


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1048576), b""):
            digest.update(block)
    return digest.hexdigest()


def load(path):
    return json.loads(path.read_bytes())


def save(path, value):
    body = json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False)
    path.write_text(body + "\n", encoding="utf-8")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def in_game(src, key):
    parts = key.split("/")
    if parts[0] not in GAME or not {"", ".", ".."}.isdisjoint(parts):
        return False
    # A clean name can still leave through a link.
    root = src.resolve()
    real = (root / key).resolve()
    return any(real.is_relative_to(root / item) for item in GAME)


def check_source(src, hashes, meta, field, name, prefix="project/"):
    # The keys come from outside and sample() copies by them. Vet them all before the first hash.
    # Both recorders list project files as prefix + path, and their own scripts as bare names.
    stray = [k for k in meta["sha256"]
             if "/" in k and not (k.startswith(prefix) and in_game(src, k[len(prefix):]))]
    require(not stray, f"{name} manifest names files outside the replayed project: {stray}")
    recorded = {k[len(prefix):]: v for k, v in meta["sha256"].items() if k.startswith(prefix)}
    required = [
        "src/geo/water.gd", "src/geo/ground.gd", "src/geo/wall.gd",
        f"maps/{field}_data.gd", f"maps/{field}_water.gd",
    ]
    require(all(s in recorded for s in required), name + " missing geometry input hashes")
    changed = []
    for key, digest in recorded.items():
        path = src / key
        if key not in hashes:
            hashes[key] = sha(path) if path.is_file() else None
        if hashes[key] != digest:
            changed.append(key)
    require(not changed, f"{name} source differs from replay: {changed}")
    return len(recorded)


def collect(src, runs, plans, tmp):
    # Only use the single-map plans. Save, story and multi-map runs are separate.
    pad_runs = {}
    floors = {}
    hashes = {}
    for field in "ghi":
        plans_for_map = sorted((plans / field).glob("*.json"))
        require(plans_for_map, f"missing {field} plans at {plans}")
        with (tmp / (field + ".bin")).open("wb") as out:
            for plan in plans_for_map:
                name = field + "-" + plan.stem
                matches = [
                    p for ext in ("", ".gz")
                    for p in (runs / name).glob("*/000-map/frames.jsonl" + ext)
                ]
                require(len(matches) == 1, f"{name} expected one log, found {len(matches)}")
                path = matches[0]
                root = path.parents[1]
                meta = load(root / "manifest.json")
                result = load(path.parent / "result.json")
                require(meta["pad"] and meta["stage"] == 3 and not meta["partial"]
                        and not result["error"], f"{name} needs a complete stage 3 pad run")
                require(load(root / "plan.json") == load(plan), name + " plan differs")
                digest = meta["sha256"]["plan.json"]
                require(sha(root / "plan.json") == digest, name + " plan hash differs")
                verified = check_source(src, hashes, meta, field, name)
                rid = len(pad_runs)
                ticks = played = 0
                frame_hash = hashlib.sha256()
                opener = gzip.open if path.suffix == ".gz" else open
                with opener(path, "rb") as stream:
                    for raw in stream:
                        frame_hash.update(raw)
                        frm = json.loads(raw)
                        ticks += 1
                        require(frm["tick"] == ticks, f"{name} missing tick {ticks}")
                        if frm.get("map") != field or frm.get("paused") or "pos" not in frm:
                            continue
                        played += 1
                        idx = floors.setdefault(frm.get("floor", ""), len(floors))
                        # Godot positions already use float32. Never interpolate foot positions.
                        out.write(struct.pack(
                            "<11f", rid, ticks, frm["physics"], *frm["pos"],
                            frm["on_floor"], frm["state"] == "ground", idx,
                            frm["carrying"], frm["step"],
                        ))
                require(ticks == result["ticks"], name + " incomplete tick log")
                pad_runs[name] = {
                    "index": rid, "frames": str(path.relative_to(runs)),
                    "sha256_uncompressed": frame_hash.hexdigest(), "ticks": ticks,
                    "position_ticks": played, "godot": meta["godot"],
                    "plan_sha256": digest, "source_verified": verified,
                }
    save(tmp / "inputs.json", {"runs": pad_runs, "floors": list(floors), "sha256": hashes})


def collect_motor(src, motor, tmp):
    """Append local, per-path tests using separate run IDs. These have no physics clock."""
    source = load(tmp / "inputs.json")
    trials = {}
    files = {}
    for field in "ghi":
        root = motor / field
        footprints = root / "floors.jsonl.positions"
        if not footprints.is_file():
            continue
        meta = load(root / "manifest.json")
        require(str(meta["stage"]) == "3" and meta["field"] == field and "--carry" in meta["args"],
                f"{field} expected a stage 3 --carry motor manifest")
        verified = check_source(src, source["sha256"], meta, field, "motor " + field, "game/")
        results = root / "floors.jsonl"
        with results.open() as stream:
            checks = [json.loads(raw) for raw in stream]
        files[field] = {
            "positions_sha256": sha(footprints), "results_sha256": sha(results),
            "source_verified": verified, "segments_sha256": meta["sha256"]["segments.gd"],
        }
        seen = 0
        with footprints.open() as stream, (tmp / (field + ".bin")).open("ab") as out:
            for raw in stream:
                trial = json.loads(raw)
                check = checks[seen]
                seen += 1
                name = trial["id"] + "/" + trial["direction"]
                require(name == check["id"] + "/" + check["direction"] and name not in trials,
                        f"ambiguous motor result: {name}")
                require(check["mode"] == "floors" and check["field"] == field,
                        f"motor field mismatch: {name}")
                require(len(trial["points"]) == check["ticks"] + 1, name + " incomplete positions")
                if trial["direction"] not in ("+", "-"):
                    continue
                rid = len(source["runs"]) + len(trials)
                ok = bool(check["ok"] and not check["lost"] and check["carried"])
                trials[name] = {
                    "index": rid, "ticks": check["ticks"], "stone": check["carried"],
                    "ok": ok, "air_ticks": check["air"], "lost": check["lost"],
                }
                if not ok:
                    continue
                labels = source["floors"]
                if trial["id"] not in labels:
                    labels.append(trial["id"])
                idx = labels.index(trial["id"])
                for n, (tick, x, y, z, grounded) in enumerate(trial["points"]):
                    require(n == tick, f"{name} expected local sample {n}, found {tick}")
                    # -2 distinguishes the local, position-initialised trial. Only on_floor
                    # is recorded, so never claim a pad input, physics clock or action state.
                    out.write(struct.pack("<11f", rid, n, n, x, y, z, grounded, True, idx, True, -2))
        require(seen == len(checks), field + " motor positions do not cover result records")
    source["motor"] = {"trials": trials, "files": files}
    save(tmp / "inputs.json", source)


def sample(src, tmp, exe):
    # No generated artifacts inside the actual project. Rebuild the replayed project in a copy
    # from its whole recorded file list, art and pieces included. check_source() kept every key
    # inside the project and matched every file.
    game = tmp / "sample-game"
    hashes = load(tmp / "inputs.json")["sha256"]
    for key in hashes:
        (game / key).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src / key, game / key)
    env = dict(os.environ, HOME=str(tmp), TMPDIR=str(tmp), XDG_CACHE_HOME=str(tmp / "cache"),
               XDG_DATA_HOME=str(tmp / "data"), XDG_CONFIG_HOME=str(tmp / "cfg"))

    def godot(name, *options, quiet=False):
        run = subprocess.run([exe, "--headless", *options], cwd=tmp, env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             text=True, timeout=600)
        ok = not run.returncode and "ERROR:" not in run.stdout
        if not (ok and quiet):
            print(run.stdout, flush=True)
        require(ok, f"Godot {name} failed")

    # Same condition and step as import_assets() in tests/spring/qa-travel/play.py.
    if any(key.endswith((".import", ".glb")) for key in hashes):
        print("Importing assets into the sampler copy", flush=True)
        godot("import", "--path", str(game), "--import", quiet=True)
    godot("sampler", "--single-threaded-scene", "--path", str(game),
          "--script", str(HERE / "fords.gd"), "--", str(tmp))
    for key, digest in hashes.items():
        require(sha(game / key) == digest, "sampler input changed: " + key)


def xyz(row):
    return [row.x, row.y, row.z]


def consecutive(a, b):
    # A missing sample, a scene change, or a gap in either clock must not bridge two walks.
    return a.rid == b.rid and b.tick == a.tick + 1 and b.physics == a.physics + 1


def in_part(row, part):
    return row.reach == part["reach"] and part["from"] <= row.run <= part["to"]


def side_name(value):
    return "left" if value > 0 else "right"


def sample_info(row, labels):
    fields = ({"trial_path": labels[row.floor]} if row.step == -2 else
              {"physics": row.physics, "floor": labels[row.floor]})
    return {
        "tick": row.tick, **fields, "pos": xyz(row),
        "side_m": row.side, "shore_m": row.shore,
        "reach": row.reach, "run_m": row.run, "wet": row.wet, "depth_m": row.depth,
        "surface_m": row.surface, "bed_m": row.bed, "on_floor": row.grounded,
    }


def bank(rows, at, step):
    while 0 <= at < len(rows):
        point = rows[at]
        # An exposed stone inside the water ribbon (shore=0) cannot end a crossing.
        if not point.wet and point.shore > 0.0:
            return at
        nxt = at + step
        if not 0 <= nxt < len(rows) or not consecutive(rows[min(at, nxt)], rows[max(at, nxt)]):
            break
        at = nxt
    return None


def check(rows, zone, names, labels):
    evidence = []
    rejected = []
    visited = set()
    wet_ticks = 0
    for part in zone["parts"]:
        for k, row in enumerate(rows):
            if not in_part(row, part) or not row.wet:
                continue
            wet_ticks += 1
            if k == 0:
                continue
            prev = rows[k - 1]
            if not (prev.side < 0 <= row.side or prev.side > 0 >= row.side):
                continue
            if not consecutive(prev, row) or not prev.wet or not in_part(prev, part):
                continue
            left, right = bank(rows, k, -1), bank(rows, k, 1)
            reason = []
            if left is None or right is None:
                reason.append("no dry banks on one continuous clock")
            else:
                begin, end = rows[left], rows[right]
                segment = rows[left:right + 1]
                wetted = [p for p in segment if p.wet]
                stride = max(math.dist(xyz(a), xyz(b)) for a, b in zip(segment, segment[1:]))
                if begin.side * end.side >= 0:
                    reason.append("same bank")
                if any(p.reach != part["reach"] for p in segment):
                    reason.append("not one reach")
                if any(not p.grounded or not p.walking for p in segment):
                    reason.append("not continuously grounded")
                if any(not in_part(p, part) for p in wetted):
                    reason.append("wet samples outside ford")
                if labels[row.floor] != zone["path"]:
                    reason.append("different trail at centre")
                # Same reset detection as tests/spring/qa-ground/segments.gd.
                if stride > 1.0:
                    reason.append("position reset")
            if reason:
                rejected.append({("trial" if row.step == -2 else "plan"): names[row.rid], "tick": row.tick, "reasons": reason})
                continue
            # A bend can flip side several times in one bank-to-bank passage.
            if (left, right) in visited:
                continue
            visited.add((left, right))
            peak = max(wetted, key=lambda p: p.depth)
            centre = zone["deepest_section_surface_xyz"]
            evidence.append({
                ("trial" if row.step == -2 else "plan"): names[row.rid],
                "direction": side_name(begin.side) + " to " + side_name(end.side),
                "dry_in": sample_info(begin, labels), "dry_out": sample_info(end, labels),
                "centre_bracket": [sample_info(p, labels) for p in (prev, row)],
                "deepest_step": sample_info(peak, labels),
                "wet_ticks": len(wetted), "ground_ticks": len(segment),
                "carried_ticks": sum(p.carrying for p in segment),
                "peak_depth_m": peak.depth,
                "peak_above_feet_m": max(0.0, max(p.surface - p.y for p in wetted)),
                "nearest_to_deepest_section_xz_m": min(
                    math.hypot(p.x - centre[0], p.z - centre[2]) for p in segment
                ),
                "max_step_m": stride,
                "path_xz_m": sum(math.hypot(a.x - b.x, a.z - b.z)
                                 for a, b in zip(segment, segment[1:])),
            })
    return dict(
        zone, wet_samples=wet_ticks, verified_crossings=len(evidence),
        directions=sorted(set(e["direction"] for e in evidence)),
        peak_observed_m=max((e["peak_depth_m"] for e in evidence), default=None),
        crossings=evidence, rejected=rejected,
    )


def summarize(zones):
    passages = [e for z in zones.values() for e in z["crossings"]]
    return {
        "ford_count": len(zones), "crossings": len(passages),
        "both_directions": sum(len(z["directions"]) == 2 for z in zones.values()),
        "ground_ticks": sum(e["ground_ticks"] for e in passages),
        "wet_ticks": sum(e["wet_ticks"] for e in passages),
        "carrying_crossings": sum(e["carried_ticks"] == e["ground_ticks"] for e in passages),
        "max_step_m": max((e["max_step_m"] for e in passages), default=None),
        "missing": [k for k, z in zones.items() if not z["verified_crossings"]],
        "one_direction": [k for k, z in zones.items() if len(z["directions"]) == 1],
        "fords": zones,
    }


def analyze(tmp):
    source = load(tmp / "inputs.json")
    names = list(source["runs"])
    labels = source["floors"]
    if "motor" in source:
        names += list(source["motor"]["trials"])
    pad_zones, motor_zones = {}, {}
    for field in "ghi":
        with (tmp / (field + ".jsonl")).open() as stream:
            rows = [Frame(*json.loads(line)) for line in stream]
        pad_rows = [r for r in rows if r.step != -2]
        for key, zone in load(tmp / (field + "-zones.json")).items():
            pad_zones[key] = check(pad_rows, zone, names, labels)
            if "motor" in source:
                matching = [r for r in rows if r.step == -2 and labels[r.floor] == zone["path"]]
                motor_zones[key] = check(matching, zone, names, labels)
    report = {
        "source_sha256": source["sha256"],
        "pad": dict(
            summarize(pad_zones), runs=source["runs"], run_count=len(source["runs"]),
            ticks=sum(a["ticks"] for a in source["runs"].values()),
        ),
    }
    if "motor" in source:
        motor = source["motor"]
        summary = summarize(motor_zones)
        # Bank directions and + / - test directions are distinct. Require one opposing pair.
        summary["unproven_pairs"] = []
        for key, zone in motor_zones.items():
            spans = zone["crossings"]
            opposite = any(
                a["trial"].endswith("/+") and b["trial"].endswith("/-")
                and a["direction"] != b["direction"] for a in spans for b in spans
            )
            if not opposite:
                summary["unproven_pairs"].append(key)
        report["motor"] = dict(summary, **motor)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True, help="Replayed Godot project")
    parser.add_argument("--runs", type=Path, required=True, help="Parent of g-main, h-main, i-main etc.")
    parser.add_argument("--plans", type=Path, help="Override the tests/summer plan directory")
    parser.add_argument("--motor", type=Path, help="Optional parent of g/h/i floors.jsonl.positions")
    parser.add_argument("--out", type=Path, default=Path("ford-crossings.json"))
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    src = args.source.resolve()
    options = (src / "tests/summer", HERE, Path.cwd() / "tests/summer")
    plans = args.plans or next((p for p in options if (p / "g/main.json").is_file()), None)
    require(plans, "provide --plans /path/to/tests/summer")
    if hasattr(os, "sched_getaffinity"):
        os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="ford-qa-", dir=args.out.resolve().parent) as work:
        tmp = Path(work)
        collect(src, args.runs.resolve(), plans, tmp)
        if args.motor:
            collect_motor(src, args.motor.resolve(), tmp)
        sample(src, tmp, args.godot)
        report = analyze(tmp)
    save(args.out, report)
    for label in ("pad", "motor"):
        if label in report:
            print(label, {k: v for k, v in report[label].items()
                          if k not in ("runs", "trials", "files", "fords")})
    pad = report["pad"]
    failed = bool(pad["missing"] or not pad["ford_count"])
    if "motor" in report and report["motor"]["unproven_pairs"]:
        failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
