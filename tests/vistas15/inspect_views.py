"""Verify existing shots.gd and cross_sections.gd captures. Print JSON to stdout."""

import argparse
from hashlib import sha256
import json
import math
from pathlib import Path
import re
from statistics import mean

from PIL import Image

from inventory import check_tree, fingerprint, inventory


HERE = Path(__file__).resolve().parent
FOV = 65.0  # src/player/camera.gd
OPEN = 88.0  # gwan/gate.gd, left leaf only
BANDS = ((1, 6), (6, 12), (12, 26), (26, 36))
FIELDS = "abcdefghijklmno"
GATES = "fil"


def check(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_bytes())


def log_rows(path, prefix):
    lines = path.read_text().splitlines()
    errors = [s for s in lines if re.search(r"\b(ERROR|FATAL|FAIL)\b", s)]
    check(not errors, f"{path} {errors[:2]}")
    return [s[len(prefix):] for s in lines if s.startswith(prefix)]


def vector(value, n):
    # Godot's JSON.stringify emits vectors as strings, e.g. "(170.0, 204.0, -253.0)".
    point = tuple(map(float, value.strip("()").split(",")))
    check(len(point) == n and all(map(math.isfinite, point)), f"Invalid vector {value}")
    return point


def yaw_gap(a, b):
    return abs((a - b + 180) % 360 - 180)


def valid_fov(pitch, fov):
    # camera.gd follows terrain. Only upward peeking can widen the field of view.
    if pitch <= 10:
        return fov == FOV
    t = min(1, (pitch - 10) / (90 - FOV / 2 - 10))
    return FOV <= fov <= FOV + (72 - FOV) * t * t * (3 - 2 * t) + 1e-5


def picture(path):
    with Image.open(path) as image:
        check(image.format == "PNG", path)
        rgb = image.convert("RGB")
        # Ignore the HUD margins. A blank world with a visible minimap must still fail.
        w, h = rgb.size
        scene = rgb.crop((w // 5, h // 5, 4 * w // 5, 4 * h // 5))
        check(any(a != b for a, b in scene.getextrema()), f"Flat image {path}")
    return rgb.size, sha256(path.read_bytes()).hexdigest()


def frames(folder, plan, gate_maps, has_models):
    logs = {}
    for line in log_rows(folder / "engine.log", "CAM "):
        key, raw = line.split(" ", 1)
        logs.setdefault(key, []).append(json.loads(raw))
    check(logs.keys() == plan.keys(), f"Camera map list {folder}")
    result = {}
    sizes = set()
    for key, cases in plan.items():
        file = folder / (key + ".json")
        rows = read(file)
        check(len(rows) == len(cases) == len(logs[key]), f"Camera count {file}")
        state = "open" if key == "o" else "shut"
        approached = False
        for case, row, log in zip(cases, rows, logs[key]):
            name, x, z, yaw, pitch, *mode = case
            tag = f"{key}-{name}"
            image = folder / (tag + ".png")
            check(tag not in result and row["tag"] == tag, f"Shot order {image}")
            # shots.gd requests full JSON precision only for the sidecar, not the log.
            check(row.keys() == log.keys() and all(
                math.isclose(value, log[k], abs_tol=1e-10) if isinstance(value, float) else value == log[k]
                for k, value in row.items()), f"Camera log mismatch {image}")
            check(row["ok"] is True and row["on_floor"] is True, f"Player pose {image}")
            check(valid_fov(row["pitch"], row["fov"]), f"FOV {image}")
            feet = vector(row["feet"], 3)
            eye = vector(row["eye"], 3)
            # Return uses the gate arrival transform, not the rounded X/Z in the plan.
            if mode != ["return"]:
                check(math.dist(feet[::2], (x, z)) < .61, f"Feet outside shot {image}")
            # shots.gd reports the requested camera controls snapped to 0.01°, not the clipped sight.
            check(yaw_gap(row["yaw"], yaw) <= .011 and abs(row["pitch"] - pitch) <= .011,
                  f"Camera direction {image}: {row['yaw']}, {row['pitch']}")
            if mode == ["unlock"]:
                state = "open"
            if key in gate_maps or "gate" in row:
                check(row["gate"] == state, f"Gate state {image}")
            if has_models and (key in gate_maps or row.get("assets", {}).get("gate")):
                if key == "o":
                    # The summit is always unlocked. At a distance the leaves still wait for approach.
                    approached |= math.dist(feet, (203, 292.2358, 67)) <= 27.0 + 6.85 * .74
                    check(row.get("left") == (OPEN if approached else 0), f"Summit door {image}")
                else:
                    check(row.get("left") == (OPEN if state == "open" else 0), f"Left door {image}")
            else:
                check("left" not in row, f"Unexpected leaf {image}")
            size, digest = picture(image)
            sizes.add(size)
            result[tag] = dict(row, feet=feet, eye=eye, sha256=digest)
    check(len(sizes) == 1, f"Mixed resolution {folder}")
    return sizes.pop(), result


def compare(original, candidate):
    check(original.keys() == candidate.keys(), "Different shot lists")
    changes = {}
    maxima = {}
    for tag, a in original.items():
        b = candidate[tag]
        check(a.get("gate") == b.get("gate"), f"Gate state changed {tag}")
        delta = dict(yaw_deg=yaw_gap(a["yaw"], b["yaw"]), pitch_deg=abs(a["pitch"] - b["pitch"]),
                     fov_deg=abs(a["fov"] - b["fov"]),
                     feet_xz_m=math.dist(a["feet"][::2], b["feet"][::2]),
                     feet_y_m=abs(a["feet"][1] - b["feet"][1]), eye_m=math.dist(a["eye"], b["eye"]),
                     arm_m=math.dist([u-v for u, v in zip(a["eye"], a["feet"])],
                                     [u-v for u, v in zip(b["eye"], b["feet"])]))
        for field, value in delta.items():
            maxima[field] = max(maxima.get(field, 0), round(value, 4))
        if any(round(value, 4) for value in delta.values()):
            changes[tag] = {k: round(v, 4) for k, v in delta.items()}
    return {"max_abs_delta": maxima, "changed_poses": changes}


def sections(qa, name, maps):
    data = read(qa / f"width-{name}.json")
    check(data.keys() == maps.keys(), f"Width maps {name}")
    logs = log_rows(qa / f"width-{name}.log", "SECTION ")
    axial_logs = log_rows(qa / f"width-{name}.log", "AXIAL ")
    for key, group in data.items():
        ref = f"{name}/{key}"
        rows, triangles = group["rows"], group["mesh_triangles"]
        check(triangles == 0 if name == "baseline" else triangles > 0, f"Gate mesh {ref}")
        check(logs.count(f"{key} {len(rows)} {triangles}") == 1, f"Section log {ref}")
        check([r["distance"] for r in rows] == [n / 2 for n in range(2, 73)], f"Stations {ref}")
        axial, parts = group["axial"], group["parts"]
        check(axial_logs.count(f"{key} {len(axial)} {len(parts)}") == 1, f"Axial log {ref}")
        check([r["distance"] for r in axial] == [n / 10 for n in range(10, 141)], f"Axial stations {ref}")
        check(sum(parts.values()) == triangles and all(x > 0 for x in parts.values()), f"Model inventory {ref}")
        lamps = group["gate"].get("lamps", {})
        for row in rows + axial + [lamp["row"] for lamp in lamps.values()]:
            label = f"{ref} at {row['distance']} m"
            vector(row["xz"], 2)
            check(abs(math.hypot(*vector(row["axis"], 2)) - 1) < .00001, f"Axis {label}")
            for width, clear in (row["left"], row["right"]):
                check(0 <= clear <= width <= 20, f"Invalid side {label}")
            for i, field in enumerate(("terrain", "open")):
                # Each side and the total are rounded separately to centimetres.
                check(abs(row["left"][i] + row["right"][i] - row[field]) < .011, f"{field} {label}")
    return data


def gate_summary(group, ref):
    gate = group["gate"]
    origin = vector(gate["origin"], 3)
    yaw = math.radians(gate["yaw"])
    dx, dz = math.sin(yaw), math.cos(yaw)
    for row in group["axial"] + [lamp["row"] for lamp in gate.get("lamps", {}).values()]:
        z = row["distance"]
        check(math.dist(vector(row["xz"], 2), (origin[0]+z*dx, origin[2]+z*dz)) < .001
              and math.dist(vector(row["axis"], 2), (-dz, dx)) < .00001, f"Local axis {ref}")
    if not group["parts"]:
        return {}
    scale = vector(gate["scale"], 3)
    check(min(scale) > 0 and max(scale) - min(scale) < .00001, f"Tower scale {ref}")
    meshes = {path.removesuffix("/Stone") for path in group["parts"] if path.endswith("/Stone")}
    original = ref.startswith("original/")
    check(len(meshes) == 2 if original else len(meshes) == 6, f"Lantern mesh count {ref}: {len(meshes)}")
    # Historical 9617af8 logs use short names. Current evidence uses the full parent path.
    lamps = gate["lamps"]
    check(meshes == lamps.keys() or (original and meshes == {"Seokdeung/" + k for k in lamps}),
          f"Lantern sections do not match meshes {ref}")
    result = {"scale": scale[0], "doors": gate["doors"], "lamps": {}, "lantern_count": len(meshes)}
    hinge_z = gate.get("tower_z", 0) + 6.85 * scale[0]
    for side, sign in (("Left", -1), ("Right", 1)):
        check(f"Doors/{side}" in group["parts"], f"Missing door {ref}/{side}")
        door = gate["doors"][side]
        hx, _, hz = vector(door["hinge"], 3)
        check(door["angle"] == -sign * OPEN and math.dist((hx, hz), (sign*5.76*scale[0], hinge_z)) < .001,
              f"Door geometry {ref}/{side}")
    for path, lamp in lamps.items():
        x, _, z = vector(lamp["local"], 3)
        row, edges = lamp["row"], lamp["edges"]
        # A lamp on a bend can cross the extended gate axis. Its row is still a gate section.
        check(abs(row["distance"] - z) < .001 and edges["inner"] < abs(x) < edges["outer"]
              and 0 <= edges["beyond"][1] <= edges["beyond"][0] <= 20, f"Lantern geometry {ref}/{path}")
        result["lamps"][path] = {
            "local_xz": (round(x, 4), round(z, 4)), "world": lamp["world"],
            "center_left_m": round(row["left"][1], 2), "center_right_m": round(row["right"][1], 2),
            "inner_edge_m": round(edges["inner"], 2), "outer_edge_m": round(edges["outer"], 2),
            "outside_m": round(edges["beyond"][1], 2)}
    # Retain the single-pair summary only at a shared, symmetric station.
    left = min(result["lamps"].values(), key=lambda lamp: (lamp["local_xz"][1], lamp["local_xz"][0]))
    right = min(result["lamps"].values(), key=lambda lamp: (lamp["local_xz"][1], -lamp["local_xz"][0]))
    lx, lz = left["local_xz"]
    rx, rz = right["local_xz"]
    if lx < 0 < rx and math.dist((-lx, lz), (rx, rz)) < .001:
        result["center_open_m"] = round(left["center_left_m"] + right["center_right_m"], 2)
        result["center_silhouette_m"] = round(left["inner_edge_m"] + right["inner_edge_m"], 2)
    return result


def stats(rows):
    summary = {}
    for field in ("terrain", "open"):
        values = [r[field] for r in rows]
        summary[field] = {"min_m": round(min(values), 2), "avg_m": round(mean(values), 3),
                          "min_at_m": rows[values.index(min(values))]["distance"]}
    return summary


def widths(qa, name, maps):
    builds = {n: sections(qa, n, maps) for n in ("baseline", "original")}
    builds[name] = sections(qa, name, dict.fromkeys(GATES))
    out = {}
    for key in GATES:
        # No L gate in the historical captures. Report actual widths without fabricating a baseline.
        groups = {k: data[key] for k, data in builds.items() if key in data}
        # Compare the same tower and doors. Lantern groups can grow or change names.
        if key in maps:
            fixed = {build: {p: n for p, n in groups[build]["parts"].items() if not p.endswith("/Stone")}
                     for build in (name, "original")}
            check(fixed[name] == fixed["original"], f"Missing or extra gate geometry {key}")
        for mode in ("rows", "axial"):
            stations = [[(r["distance"], vector(r["xz"], 2), vector(r["axis"], 2))
                         for r in g[mode]] for g in groups.values()]
            check(all(s == stations[0] for s in stations), f"Cross-section axes changed {key}/{mode}")
        bands = {}
        for start, end in BANDS:
            band = {}
            for build, group in groups.items():
                rows = [r for r in group["rows"] if start <= r["distance"] <= end]
                band[build] = stats(rows)
            bands[f"{start}-{end}"] = {"stations": len(rows), "builds": band}
        axial = {k: dict(stats(g["axial"]), **gate_summary(g, f"{k}/{key}")) for k, g in groups.items()}
        out[key] = {"mesh_triangles": {k: g["mesh_triangles"] for k, g in groups.items()},
                    "stations": len(groups[name]["rows"]), "bands": bands,
                    "axial": {"stations": len(groups[name]["axial"]), "builds": axial}}
    return out


def pavilion_sites(files, sites):
    """A retained survey coordinate by itself never installs a building."""
    active = set()
    for key in FIELDS:
        body = f"pieces/{key}/annex.tscn" in files
        art = f"art/{key}/annex.tscn" in files
        check(body == art, f"Incomplete annex pair: {key}")
        if body:
            check(key in sites, f"Missing pavilion site: {key}")
            active.add(key)
    return active


def pavilions(logs, active):
    """Check all playable maps independently of the nine historical preview cameras."""
    fields = {}
    for path in logs:
        rows = log_rows(path, "[jeongja] ")
        check(rows, f"No placement results in {path}")
        for row in rows:
            match = re.fullmatch(r"([a-o]) installed=(true|false) failures=0", row)
            check(match, f"Failed pavilion placement in {path}: {row}")
            key = match[1]
            check(key not in fields, f"Repeated pavilion check {key}")
            fields[key] = match[2] == "true"
            check(fields[key] == (key in active), f"Pavilion and scenes disagree: {key}")
    check(sorted(fields) == list(FIELDS), f"Missing pavilion checks: {sorted(set(FIELDS) - fields.keys())}")
    return {"fields": fields, "count": len(active),
            "log_sha256": [sha256(path.read_bytes()).hexdigest() for path in logs]}


def inspect(qa, name, pavilion_logs=()):
    check(name not in ("baseline", "original", "pretest"), "Candidate must have its own capture directory")
    gates = read(HERE / "gates.json")
    result = {"candidate": name, "base_fov_deg": FOV, "widths": widths(qa, name, gates),
              "scope": "Inclusive station ranges in metres. terrain is slope-limited. open also clips "
                       "to the opened gate mesh at sampled heights, not player capsule clearance. "
                       "axial uses BOSS +Z 1–14 m, left = local -X. Lantern edges are the full silhouette "
                       "in the lamp centre plane, outside_m starts beyond it. "
                       "arm_m measures change of the eye-minus-feet vector. Shots record the left leaf only. "
                       "Yaw/pitch are camera inputs. Pitch above 10 degrees permits adaptive FOV."}
    files = inventory()
    check_tree(qa / name, files)
    result["inventory_sha256"] = fingerprint(files)
    active = pavilion_sites(files, read(qa / name / "jeongja/sites.json"))
    if pavilion_logs:
        result["pavilions"] = pavilions(pavilion_logs, active)
    groups = {"gates": ["original", "pretest"], "sites": ["baseline", "original"], "lower": ["baseline"],
              "approaches": [], "crossing": []}
    for group, refs in groups.items():
        plan = gates if group == "gates" else read(HERE / f"{group}.json")
        if group == "crossing":
            check(set(plan) == {"a"} and len(plan["a"]) == 4, "Bridge camera list")
        if group == "approaches":
            check(set(plan) == set(GATES) and all(len(rows) == 2 for rows in plan.values()), "Gate approach list")
        size, after = frames(qa / "shots" / f"{name}-{group}", plan, GATES, True)
        for tag, row in after.items():
            assets = row.get("assets", {})
            key = tag.split("-", 1)[0]
            expected = "pavilion" if key in active else "pavilion_absent"
            check(assets.get(expected) and not ("pavilion" in assets and "pavilion_absent" in assets),
                  f"Unexpected pavilion state in {tag}")
            check(assets.get("grotto") and assets.get("plinth") and assets.get(f"{key}_stone1")
                  and all(assets.values()), f"Missing actual model in {tag}")
            if group == "crossing":
                check(assets.get("bridge"), f"No arch in {tag}")
            if key in GATES:
                gate = result["widths"][key]["axial"]["builds"][name]
                check(assets.get("gate") and assets.get("lantern_count") == gate["lantern_count"]
                      and gate["lamps"].keys() <= assets.keys(), f"Gate or lanterns differ in {tag}")
        comparisons = {}
        hashes = {}
        for ref in refs:
            old_size, before = frames(qa / "shots" / f"{ref}-{group}", plan, gates, ref != "baseline")
            check(size == old_size, f"Resolution mismatch {ref}-{group}")
            comparisons[ref] = compare(before, after)
            hashes[ref] = {tag: row["sha256"] for tag, row in before.items()}
        if group == "sites":
            subset = {k: [r for r in rows if r[0] == "pavilion"] for k, rows in plan.items()}
            old_size, review = frames(qa / "shots/original-review", subset, gates, True)
            check(size == old_size and len(review) == 9, "Incomplete original pavilion preview")
            for tag, row in review.items():
                previous = row["assets"]
                check(previous.get("pavilion") and all(previous.values()), f"Invalid original preview: {tag}")
                retained = {k for k in previous if k != "pavilion" and not k.startswith("Seokdeung/")}
                check(retained <= after[tag]["assets"].keys(), f"Missing original structures: {tag}")
            comparisons["original-review"] = compare(review, {tag: after[tag] for tag in review})
            hashes["original-review"] = {tag: row["sha256"] for tag, row in review.items()}
        result[group] = dict(size=size, count=len(after), comparisons=comparisons,
                             reference_sha256=hashes, shots=after)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("qa", type=Path)
    parser.add_argument("candidate")
    parser.add_argument("--pavilion-log", type=Path, action="append",
                        help="Also verify jeongja/test_placement.gd on A–O. Repeat for separate map groups.")
    args = parser.parse_args()
    try:
        report = inspect(args.qa, args.candidate, args.pavilion_log)
        print(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False))
    except (OSError, KeyError, ValueError, TypeError) as error:
        parser.exit(1, f"Invalid vista evidence: {error}\n")
