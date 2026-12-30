"""Read-only placement statistics for the Saejae art review. No visual pass/fail."""
import argparse
from collections import Counter
import ast
import json
import math
from pathlib import Path
import re
from statistics import median
import struct

from trail_density import profile

TREE_KEYS = set("birch cherry deciduous gold hornbeam maple oak pine willow zelkova".split())


def read(path):
    return json.loads(path.read_bytes())


def xz(x, z):
    # GroveLayout looks up roots by single-precision Godot Vector2 keys.
    if not math.isfinite(x) or not math.isfinite(z):
        raise ValueError("Non-finite XZ")
    return struct.unpack("ff", struct.pack("ff", x, z))


def tree_rows(art, field):
    if field == "d":
        # D shares a ledger between trees and rocks.
        code = (art / "d/field.gd").read_text(encoding="utf-8")
        stones = ast.literal_eval(code.split("const STONES = ", 1)[1].splitlines()[0])
        ledger = read(art / "d/site/ledger.json")
        return [r for tile in ledger.values() for r in tile if r[0] not in stones]
    return read(art / field / "siting.json")["trees"]


def roots(art, field, rows, young):
    original = [xz(*r[1:3]) for r in rows]
    valid = {xz(*r[:2]) for r in read(art / field / "clearance.json")["trees"]}
    code = (art / "shared/clearance.gd").read_text(encoding="utf-8")
    stands = ast.literal_eval(code.split("const YOUNG_STANDS := ", 1)[1])
    shift = {}
    for row in stands.get(field, []):
        point = xz(*row[:2])
        if len(row) == 9 and point in valid:
            dx, dz = xz(row[6], row[8])
            shift[point] = xz(point[0] + dx, point[1] + dz)
    aliases = {v: k for k, v in shift.items()}
    moves = {}
    for x, z, new_x, _, new_z in read(art / "shared/groves" / (field + ".json")):
        point = xz(x, z)
        key = aliases.get(point, point)
        if key in moves:
            raise ValueError(f"{field}: duplicate relocation {key}")
        moves[key] = xz(new_x, new_z)
    unknown = moves.keys() - set(original) - {xz(*r[1:3]) for r in young}
    if unknown:
        raise ValueError(f"{field}: unmatched relocations {len(unknown)}")
    return [moves.get(p, shift.get(p, p)) for p in original]


def sample(points, trees):
    return [[x, z, sum(math.dist((x, z), t) <= 30 for t in trees)]
            for x, z in sorted(set(points))]


def summary(area, adults, young, herbs, silver, samples):
    if not samples or not math.isfinite(area) or area <= 0:
        raise ValueError("Missing sight positions or invalid walkable area")
    counts = [s[2] for s in samples]
    return dict(walk_m2=area, adults=adults, adults_per_walk_ha=round(adults*10000/area, 2),
                young=young, extra_herbs=herbs, silver_in_extra_herbs=silver,
                sites=len(counts), median_30m=median(counts), empty_30m=counts.count(0))


def old_shrub_sources(art, edges, adult_keys):
    """Regression signals for known placements. Not a classifier for arbitrary new meshes."""
    issues = {}
    for field, edge in edges.items():
        if edge["young"]:
            issues[f"{field}/edge/young"] = len(edge["young"])
        count = sum(r[0].split("_")[0] in adult_keys for r in edge["herbs"])
        if count:
            issues[f"{field}/edge/herbs"] = count
    if "d" in edges:
        # D included miniature tree rows inside two manual arrays at the waterfall.
        tree_row = re.compile(r"""\[\s*[-+.\deE]+\s*,\s*[-+.\deE]+\s*,\s*["'](\w+)["']\s*,""")
        for path in (art/"d/fall").glob("*.gd"):
            code = re.sub(r"#.*", "", path.read_text(encoding="utf-8"))
            count = sum(kind in adult_keys for kind in tree_row.findall(code))
            if count:
                issues[f"d/fall/{path.name}"] = count
    return issues


def transferred(rows, previous):
    def key(r):
        return r[0].split("_")[0], struct.pack("<fff", *r[1:4])
    fingerprints = {key(r) for r in previous}
    return sum(key(row) in fingerprints for row in rows) if fingerprints else 0


def live_rows(record, field, ledger):
    """Use actual living roots, after season, fit and grove relocation have run."""
    heights = record["heights"]
    live = []
    short = []
    for model, x, z, scale in record["trees"]:
        height = heights[model] * scale
        if not math.isfinite(height) or height <= 0:
            raise ValueError(f"{field}: invalid tree height {model}")
        live.append(xz(x, z))
        # Same two-part flag as placement/infill/stands.py. Not an aesthetic rejection.
        if scale < 0.72 and height < 5.0:
            short.append([model, x, z, round(scale, 4), round(height, 3)])
    if not live or len(live) > ledger or (field not in "kl" and len(live) != ledger):
        raise ValueError(f"{field}: {len(live)} live roots for {ledger} rows")
    return live, short


def audit(root, areas, sight, groups, *, legacy_root=None, trails=None, canopy=None):
    if not groups or any(len(g) != 3 or not g.isalpha() for g in groups):
        raise ValueError("Specify three map letters per stage")
    fields = "".join(groups)
    if len(set(fields)) != len(fields):
        raise ValueError("Repeated map ID")
    maps, stages, edges, adult_keys = {}, {}, {}, TREE_KEYS.copy()
    moved = {}
    for field in fields:
        edge = read(root / "art/shared/edge" / (field + ".json"))
        edges[field] = edge
        rows = tree_rows(root / "art", field)
        adult_keys.update(r[0].split("_")[0] for r in rows)
        young = edge["young"]
        if legacy_root is not None:
            old = read(legacy_root/"art/shared/edge"/(field+".json"))
            count = transferred(rows, old["young"])
            if count:
                moved[field+"/adult_ledger"] = count
        positions = roots(root / "art", field, rows + young, [])
        trees = positions[:len(rows)]
        small = None
        if canopy is not None:
            data = read(canopy/(field+"-canopy.json"))
            # The old renderer merged edge saplings into the living tree batches.
            # Remove exactly those roots before comparing to the main ledger.
            if young:
                recruits = set(positions[len(rows):])
                grouped = data["trees"]
                data["trees"] = [t for t in grouped if xz(*t[1:3]) not in recruits]
                if len(grouped) - len(data["trees"]) != len(young):
                    raise ValueError(f"{field}: could not isolate saplings")
            living, small = live_rows(data, field, len(rows))
            if set(living) - set(trees):
                raise ValueError(f"{field}: runtime roots outside the planting ledger")
            trees = living
        pts = [xz(*r["first"]["foot"][::2]) for r in sight["targets"] if r["map"] == field]
        samples = sample(pts, trees)
        herbs = edge["herbs"]
        silver = sum(r[0].split("_")[0] == "silver" for r in herbs)
        maps[field] = summary(areas[field]["walk_after"], len(trees), len(young),
                              len(herbs), silver, samples)
        maps[field]["ledger_rows"] = len(rows)
        maps[field]["small_tree_review"] = small
        maps[field]["xz_adults_30m"] = samples
        maps[field]["extra_by_kind"] = dict(sorted(Counter(r[0].split("_")[0] for r in herbs).items()))
        if trails is not None:
            maps[field]["trail"] = profile(trails[field], pts, trees)
    for group in groups:
        keys = ("walk_m2", "adults", "young", "extra_herbs", "silver_in_extra_herbs")
        totals = [sum(maps[m][k] for m in group) for k in keys]
        stages[group] = summary(*totals, [s for m in group for s in maps[m]["xz_adults_30m"]])
    issues = old_shrub_sources(root/"art", edges, adult_keys)
    issues.update(moved)
    return dict(stages=stages, maps=maps, old_shrub_sources=issues,
                adult_basis="living roots" if canopy else "ledger before seasonal replacement",
                checked_transfers=legacy_root is not None, visual_review="unmeasured")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("groups", nargs="+", help="e.g. abc def ghi jkl mno")
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--reject-miniatures", action="store_true",
                        help="fail on old young, adult-in-herb or D fall miniature placements")
    parser.add_argument("--legacy-root", type=Path, help="previous root to match edge rows against current tree ledgers")
    parser.add_argument("--canopy", type=Path, help="census raw/ folder for actual living roots and height review")
    parser.add_argument("--trails", type=Path, help="output of trails.gd for this terrain")
    parser.add_argument("--areas", type=Path, default=Path("docs/preart/checks/counts.json"))
    parser.add_argument("--sight", type=Path, default=Path("docs/nature/checks/gl-sight.json"))
    args = parser.parse_args()
    try:
        result = audit(args.root, read(args.root/args.areas), read(args.root/args.sight),
                       args.groups, legacy_root=args.legacy_root, canopy=args.canopy, trails=read(args.trails) if args.trails else None)
    except (OSError, KeyError, TypeError, IndexError, ValueError, SyntaxError, OverflowError) as err:
        parser.error(f"Cannot measure this placement version: {err}")
    print(json.dumps(result, indent=2, allow_nan=False))
    if args.reject_miniatures and result["old_shrub_sources"]:
        raise SystemExit(1)
