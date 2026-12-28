"""Review actual MultiMesh submissions against the selected spring/thaw sample.

The full six-map study and the D-only build use the same per-map contract.
The build never updates the contract. The explicit --review command records
a human-reviewed map revision after absolute invariants have passed.
"""
import argparse
import hashlib
import json
import math
import statistics
import struct
from collections import Counter, defaultdict
from pathlib import Path

import camera_sweep

SAMPLE = Path(__file__).with_name("art_sample.json")
TARGETS = Path(__file__).with_name("art_targets.json")
TILE = 10  # runtime/stream_grid.gd
STONE, LEDGE, FIXED = 1, 2, 4  # clearance/survey.gd
# The two hosts use different alpha tags for the same three crown profiles.
PROFILES = {0.: 0, 1.: 0, .31: 1, .25: 1, .62: 2, .625: 2}


def _read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def _sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def capture(final_bin):
    """Read the very last clearance/survey.gd snapshot, before it is deleted."""
    data = memoryview(Path(final_bin).read_bytes())
    pos = 0

    def take(n):
        nonlocal pos
        pos += n
        if pos > len(data):
            raise ValueError(f"{final_bin}: truncated mesh survey")
        return data[pos - n:pos]

    def count():
        return struct.unpack("<I", take(4))[0]

    def text():
        return bytes(take(count())).decode("utf-8")

    assets = []
    for _ in range(count()):
        rock = count()
        signature = hashlib.sha256()
        vertex_count = 0
        bottom, top = math.inf, -math.inf
        for _ in range(count()):
            shader, n = text(), count()
            vertex_count += n
            vertices = take(12 * n)
            signature.update(vertices)
            signature.update(take(4 * count()))  # indices
            if not rock:
                for _, y, _ in struct.iter_unpack("<fff", vertices):
                    bottom, top = min(bottom, y), max(top, y)
                take(16 * n)  # vertex colors
                if shader.endswith("/snow/leaves.gdshader"):
                    take(8 * n)
        assets.append((rock, top - bottom, signature.digest(), vertex_count))
    take(12)  # terrain origin and cell size
    take(4 * count() * count())
    roots, rock_models, labels = {}, Counter(), {}
    transforms = {}
    models = fixed = 0
    for _ in range(count()):
        key, mesh, flags = text(), count(), count()
        v = struct.unpack("<16f", take(64))
        if mesh >= len(assets) or assets[mesh][0] != (flags & STONE) or not all(map(math.isfinite, v)):
            raise ValueError(f"Invalid mesh or transform for {key}")
        if not flags & FIXED:
            # Distinct filenames or material tints do not establish shape diversity.
            original = labels.setdefault(assets[mesh][2], key)
            if original != key:
                raise ValueError(f"{original} and {key} use identical geometry")
        if flags & STONE:
            if flags & FIXED:
                fixed += 1
            else:
                rock_models[key] += 1
            continue
        x, y, z = v[:3]
        # Fixed map pines have no model suffix. Keep them out of the D ledger.
        kind, lod, variant = key.split("_") if not flags & FIXED else (key, "-1", "-1")
        profile = PROFILES.get(round(v[-1], 3))
        if profile is None:
            raise ValueError(f"Unknown crown tag for {key}")
        height = assets[mesh][1] * math.hypot(*v[6:9])
        if not math.isfinite(height) or height <= 0:
            raise ValueError(f"Invalid height for {key}")
        entry = dict(x=x, y=y, z=z, species=kind, variant=int(variant), profile=profile, flags=flags)
        root = roots.setdefault((x, z), dict(entry, height=round(height, 3), lods=[], vertices=[]))
        if any(root[k] != value for k, value in entry.items()) or int(lod) in root["lods"]:
            raise ValueError(f"Overlapping roots or LOD mismatch for {key} at {x},{z}")
        if transforms.setdefault((x, z), v[3:12]) != v[3:12]:
            raise ValueError(f"Tree transform changed across LODs for {key} at {x},{z}")
        root["vertices"].append(assets[mesh][3])
        # plant_rows submits near first; only the nearest model counts for height.
        root["lods"].append(int(lod))
        models += 1
    if pos != len(data) or not roots or not rock_models:
        raise ValueError(f"{final_bin}: incomplete or trailing survey data")
    return dict(roots=list(roots.values()), models=models, fixedMeshes=fixed,
                species=dict(Counter(r["species"] for r in roots.values())),
                rocks=dict(_families(rock_models)), rockModels=dict(rock_models))


def _families(models):
    result = Counter()
    for key, n in models.items():
        result[key.rsplit("_", 1)[0]] += n
    return result


def save(name, bin_path, output_path):
    audit = dict(capture(bin_path), map=name)
    path = Path(output_path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(audit, separators=(",", ":"), allow_nan=False) + "\n", encoding="utf-8")
    return audit


def repeats(roots, model_radius=6):
    """Use the original TREES.md spring tests on XZ distance, once per root."""
    cells = defaultdict(list)
    same_model, same_profile = [], []
    for row in roots:
        if row["flags"] & (LEDGE | FIXED):
            continue
        x, z = row["x"], row["z"]
        i, j = math.floor(x / 8), math.floor(z / 8)
        model = row["species"], row["variant"]
        for u in range(i - 1, i + 2):
            for v in range(j - 1, j + 2):
                for a, b, profile in cells.get((u, v, model), ()):
                    d = (x-a)**2 + (z-b)**2
                    if d <= model_radius**2:
                        same_model.append((model, a, b, x, z))
                    if d <= 64 and row["profile"] == profile:
                        same_profile.append((model, a, b, x, z))
        cells[i, j, model].append((x, z, row["profile"]))
    return same_model, same_profile


def forward_count(roots, camera):
    """Ground roots in the handoff's 60 m, ±45° XZ sector, independent of LOD and pitch.

    This measures placement. Occlusion, canopy height and draw distance still need
    the matching Godot frame. Fixed game pines and ledge trees are outside the ledger.
    """
    x, y, z = camera["origin"]
    dx, dy, dz = camera["forward"]  # -camera.global_basis.z
    if not all(map(math.isfinite, (x, y, z, dx, dy, dz))) or not (dx or dz):
        raise ValueError("Invalid 209 camera transform")
    total = 0
    for r in roots:
        if r["flags"]:
            continue
        u, v = r["x"] - x, r["z"] - z
        # dot >= |cross| includes both edges without normalising either vector.
        if 0 < u*u + v*v <= 60*60 and u*dx + v*dz >= abs(u*dz - v*dx):
            total += 1
    return total


def measure(name, audit, placement, camera=None):
    """Reject lost species, lost variants, LOD holes and duplicate identities even on review."""
    if camera is None:
        camera = _read(SAMPLE)["entry209"].get(name)
    if not camera:
        raise ValueError(f"{name}: missing 209 camera")
    roots = audit["roots"]
    counts = dict(roots=len(roots), models=sum(len(r["lods"]) for r in roots),
                  stones=sum(audit["rockModels"].values()), fixedMeshes=audit["fixedMeshes"])
    if (audit["map"] != name or counts != placement["after"] or counts["models"] != audit["models"]
            or audit["species"] != Counter(r["species"] for r in roots)
            or audit["rocks"] != _families(audit["rockModels"])
            or len({(r["x"], r["z"]) for r in roots}) != len(roots)):
        raise ValueError(f"{name}: placement, mesh survey or unique root counts disagree")
    for r in roots:
        if r["flags"] and (r["flags"], r["lods"]) not in ((FIXED, [-1]), (LEDGE, [0])):
            raise ValueError(f"{name}: invalid special tree or LOD")
    regular = [r for r in roots if not r["flags"]]
    if not regular:
        raise ValueError(f"{name}: no planted trees")
    shapes, variants, heights = defaultdict(set), defaultdict(set), defaultdict(list)
    for r in regular:
        if r["lods"] != [0, 1, 2]:
            raise ValueError(f"{name}: missing LOD at {r['x']},{r['z']}")
        sizes = r.get("vertices", [])
        if len(sizes) != 3 or not sizes[0] > sizes[1] > sizes[2] > 0:
            raise ValueError(f"{name}: wrong geometry detail for {r['species']} at {r['x']},{r['z']}: {sizes}")
        if r["height"] <= 0 or not math.isfinite(r["height"]):
            raise ValueError(f"{name}: invalid tree height")
        heights[r["species"]].append(r["height"])
        variants[r["species"]].add(r["variant"])
        shapes[r["species"]].add(r["profile"])
    issues = []
    sweep = camera_sweep.corridor(name)
    for r in regular:
        if camera_sweep.blocks(r["x"], r["z"], sweep):
            issues.append(f"entrance camera blocked by {r['species']} at {r['x']}, {r['z']}")
    for kind, choices in variants.items():
        if choices != {0, 1, 2}:
            issues.append(f"{kind} expected all three variants, found {sorted(choices)}")
    for kind in audit["rocks"]:
        if not all(audit["rockModels"].get(f"{kind}_{v}", 0) > 0 for v in range(3)):
            issues.append(f"{kind} missing rock variant")
    for label, pairs in zip(("6m model", "8m crown"), repeats(regular)):
        if pairs:
            issues.append(f"{label} repeats {len(pairs)} e.g. {pairs[0]}")
    # The restored layout passes the stronger radius even for differently
    # tinted crowns. Keep both historical counters for old-release diagnostics.
    nearby, _ = repeats(regular, model_radius=8)
    if nearby:
        issues.append(f"8m model repeats {len(nearby)} e.g. {nearby[0]}")
    values = {"trees": counts["roots"], "stones": counts["stones"],
              "front209": forward_count(roots, camera),
              "tufts": placement["meadow"]["after"]["tufts"],
              "silver": placement["meadow"]["after"]["silver"],
              "medianHeight": round(statistics.median(r["height"] for r in regular), 2)}
    # Per-species height and occupied cells guard against replacing the
    # stand by a cluster of small saplings merely to reach the original count.
    values["treeCells"] = len({(math.floor(r["x"]/TILE), math.floor(r["z"]/TILE)) for r in regular})
    for kind, sizes in heights.items():
        values["tree." + kind] = len(sizes)
        values["height." + kind] = round(statistics.median(sizes), 2)
        values["profiles." + kind] = len(shapes[kind])
    for kind, n in audit["rocks"].items():
        values["rock." + kind] = n
    for kind, group in placement["flora"]["after"].items():
        values["flora." + kind] = group["roots"]
    return values, issues


def _audit(build, reviewing=None):
    build = Path(build)
    manifest = _read(build / "manifest.json")
    mode = manifest["mode"]
    if mode == "foundation":
        return {}, []
    contract = _read(SAMPLE)
    sample = contract["maps"]
    targets = _read(TARGETS)
    expected = {"d"} if mode == "painted" else set(sample)
    placement = _read(build / "placement.json")
    hashes = manifest.get("treeAuditSha256", {})
    if mode == "study" and (set(manifest.get("seasons", {})) != expected or
                            set(contract["entry209"]) != expected):
        raise ValueError("Unexpected map set in seasons, samples or camera coverage")
    if mode not in ("painted", "study") or placement.keys() != expected or hashes.keys() != expected:
        raise ValueError("Unexpected map set; review the sample and survey coverage")
    measurements, errors = {}, []
    for name in sorted(expected):
        if reviewing is not None and reviewing != name:
            continue
        path = build / "tree-audit" / f"{name}.json"
        if path.is_symlink() or not path.is_file() or _sha(path) != hashes[name]:
            raise ValueError(f"{name}: missing or changed mesh audit")
        camera = contract["entry209"].get(name)
        inventory = _read(path)
        values, issues = measure(name, inventory, placement[name], camera)
        exceptions = Counter(r["flags"] for r in inventory["roots"] if r["flags"])
        if mode == "study" and exceptions != ({FIXED: 3, LEDGE: 3} if name == "d" else {}):
            raise ValueError(f"{name}: unreviewed exclusions from tree LOD coverage: {exceptions}")
        layout = manifest["baseline"][f"maps/{name}_data.gd"]
        if camera["layout"] != layout:
            issues.append("refresh the 209 camera for this layout")
        if not values["front209"]:
            issues.append("empty 209 approach")
        measurements[name] = dict(layout=layout, floors=values)
        for key, amount in sample[name].items():
            if key != "front209" and amount and not values.get(key):
                issues.append(f"missing {key}")
        if reviewing is None:
            target = targets.get(name)
            if not target or target["layout"] != layout or not target["note"].strip():
                issues.append("unreviewed map revision")
                floors = sample[name]
            else:
                floors = target["floors"]
                if floors.keys() != values.keys():
                    issues.append("coverage categories changed")
            for key, floor in floors.items():
                if values.get(key, 0) < floor:
                    issues.append(f"{key} {values.get(key,0)} < {floor}")
        errors.extend(f"{name}: {detail}" for detail in issues)
    return measurements, errors


def check(build):
    return _audit(build)[1]


def validate(build):
    issues = check(build)
    if issues:
        raise ValueError("Art regression:\n" + "\n".join(issues))


def review(build, name, note):
    if not note or not note.strip():
        raise ValueError("Provide the reason for the reviewed changes")
    measurements, issues = _audit(build, reviewing=name)
    if name not in measurements or issues:
        raise ValueError("Review blocked: " + "\n".join(issues))
    targets = _read(TARGETS)
    targets[name] = dict(measurements[name], note=note.strip())
    TARGETS.write_text(json.dumps(targets, ensure_ascii=False, sort_keys=True, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("--review", metavar="MAP")
    parser.add_argument("--note")
    args = parser.parse_args()
    if args.review:
        review(args.build, args.review, args.note)
    else:
        validate(args.build)
