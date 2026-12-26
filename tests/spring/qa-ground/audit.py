#!/usr/bin/env python3
"""Compare test output against declared map geometry. Unrun cases and failed attempts remain visible."""

import argparse
import hashlib
import json
from collections import defaultdict
from pathlib import Path


def load(x):
    return json.loads(x.read_text(encoding="utf-8"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "runs",
        type=Path,
        nargs="+",
        help="Completed snapshot folders for a single source, profile and map, including check",
    )
    args = parser.parse_args()
    ident = None
    data = None
    got = defaultdict(set)
    expected = defaultdict(set)
    bad = []
    warnings = []
    directional = []
    obstacles = []
    ownership = []
    rim_ways = {}
    omitted = []
    routes = []
    states = set()
    for path in args.runs:
        manifest = load(path / "manifest.json")
        fp = hashlib.sha256(
            json.dumps(
                {k: v for k, v in manifest["sha256"].items() if k.startswith("game/")},
                sort_keys=True,
            ).encode()
        ).hexdigest()
        if ident is not None and ident != (fp, manifest["field"]):
            parser.error("Different game snapshots or fields")
        ident = (fp, manifest["field"])
        results = load(path / "results.json")
        for mode, run in results.items():
            if not run["finished"] or not run["ok"]:
                bad.append([str(path), mode, run["bad"], run.get("errors", [])])
            if not run["finished"]:
                continue
            if mode == "check":
                data = load(path / "check.jsonl")
                continue
            if mode in {"terrain", "cap"}:
                got[mode].add(("", ""))
                continue
            if mode == "joins":
                net = load(path / "joins.jsonl.net")
                routes.extend(net["routes"])
                omitted.extend(net["excluded"])
            for line in (path / (mode + ".jsonl")).read_text().splitlines():
                r = json.loads(line)
                key = r["id"]
                direction = str(r.get("direction", ""))
                states.add((r["opened"], r["carried"]))
                got[mode].add((key, direction))
                if mode == "floors" and r.get("centerline"):
                    centerline = r["centerline"]
                    obstacles.append({
                        "id": key, "direction": direction, "direct_ok": centerline["ok"],
                        "why": centerline["why"], "at": centerline["at"],
                        "obstacle": centerline["obstacle"], "hit_position": centerline["hit_position"],
                        "expected_block": r["expected_block"], "via": r["via"], "route_ok": r["ok"],
                    })
                if mode == "tops":
                    rim_ways[key] = {
                        "tested": r.get("tested"),
                        "landed": r.get("landed"),
                        "all_ways": r.get("all_ways"),
                    }
                if mode == "joins" and r.get("ok") and r.get("one_way"):
                    directional.append(
                        {
                            "pair": key, "direction": direction,
                            "result": r["one_way"], "air": r.get("air", 0),
                            "negative_controls": len(r.get("attempts", [])),
                            "sampled_floors": r.get("sampled_floors", {}),
                        }
                    )
                    continue
                if mode == "joins":
                    for floor in key.split("~"):
                        if floor in net["paths"] and floor not in r.get("sampled_floors", {}):
                            ownership.append([key, direction, floor])
                if r.get("air", 0) and mode != "straight":
                    warnings.append([mode, key, direction, "air", r["air"], r.get("air_first")])
                if mode == "joins" and r.get("ok") and r.get("m", 0) < 0.6:
                    warnings.append([mode, key, direction, "short", r.get("m")])
    if not data or not data.get("ok"):
        parser.error("Include successful check mode for the snapshot")
    if len(states) > 1:
        parser.error("Carry/open-link profiles differ. Audit each separately.")
    floors = {x["id"]: x["kind"] for x in data["segments"]}
    floors.update({key: "link" for key in data["links"]})
    for key in ("terrain", "cap"):
        expected[key].add(("", ""))
    for key, kind in floors.items():
        for d in ["EW", "WE", "NS", "SN"] if kind == "pad" else ["+", "-"]:
            expected["floors"].add((key, d))
    for k, n in data["walls"].items():
        for i in range(1, n + 1):
            expected["walls"].add((k, str(i)))
        expected["tops"].add((k, ""))
    for k in set(data["main_ends"]) | {k for k, v in data["props"].items() if v == "prayer"}:
        for d in ("straight", "steer"):
            expected["straight"].add((k, d))
    for k in {k for k, _ in got["slope"]}:
        for d in ("+", "-"):
            for off in ("-1.0 ", "-0.5 ", "", "0.5 ", "1.0 "):
                expected["slope"].add((k, off + d))
    routes = routes + [{"id": k, "via": v} for k, v in data["routes"].items()]
    pairs = set()
    used = set()
    for route in routes:
        for x, y in zip(route["via"], route["via"][1:]):
            if x in floors:
                used.add(x)
            if y in floors:
                used.add(y)
            if (x not in floors or y not in floors) and not route["id"].startswith("qa_"):
                continue
            if (x, y) in pairs or (y, x) in pairs:
                continue
            pairs.add((x, y))
            for d in ("+", "-"):
                expected["joins"].add((x + "~" + y, d))
    missing = {k: sorted(v - got[k]) for k, v in expected.items() if v - got[k]}
    report = {
        "map": ident[1],
        "sha256": ident[0],
        "inputs": sorted(states),
        "recorded_vs_expected": {k: [len(got[k] & v), len(v)] for k, v in expected.items()},
        "failed_runs": bad,
        "missing": missing,
        "unlinked_geometry": sorted(set(floors) - used),
        "join_ownership_review": ownership,
        "rim_routes": rim_ways,
        "slope_targets": sorted(set(k for k, _ in got["slope"])),
        "sample_warnings": warnings,
        "directional_checks": directional,
        "direct_obstacle_checks": obstacles,
        "separate_wall_or_encounter_props": omitted,
    }
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return int(bool(missing or bad or not got["slope"]))


if __name__ == "__main__":
    raise SystemExit(main())
