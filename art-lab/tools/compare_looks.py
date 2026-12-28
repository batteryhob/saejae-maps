"""Reproduce paired shader trials on a clean study with the matching base palette (X11)."""

import argparse
import hashlib
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

import lookdev
from lookdev import chae
from prepare import KIT, MAPS, TOOLS, godot, review_env
from verify import verify_inventories


def recipe(map_id, series):
    controls = [["ref", lookdev.PREVIOUS]]
    for i, count in enumerate(lookdev.LEVELS):
        for level in range(1, count + 1):
            values = list(lookdev.PREVIOUS)
            values[i] = str(level)
            controls.append([lookdev.GROUPS[i][0] + str(level), "".join(values)])
    end = [["pick", lookdev.SELECTED], ["same", lookdev.PREVIOUS]]
    sites = json.loads((KIT / "qa/chosen.json").read_text())
    by_name = {r[0]: r for r in sites}
    spots = [by_name[k] for k in ("ford", "crest", "falls")] if map_id == "d" else []
    if series in ("wind", "pan"):
        end.insert(0, ["prior", lookdev.FIRST_PASS])
        if map_id != "d":
            raise ValueError("The fixed wind and pan probes use D's ford")
        camera = next(r for r in spots if r[0] == "ford")
        if series == "pan":
            return {
                "ticks": 100, "sites": [camera], "stride": 4, "frames": 14, "pan": 0.36, "variants": [controls[0]] + end
            }
        variants = [controls[0]]
        return {"ticks": 100, "sites": [camera], "stride": 4, "frames": 8, "pan": 0, "variants": variants + end}
    if series == "pair":
        return {"ticks": 209, "entries": [209], "sites": spots, "variants": [controls[0]] + end}
    # No road input before the two D sites in the isolated material tests.
    if map_id == "d":
        return {"ticks": 100, "sites": spots[:2], "variants": controls + end}
    return {"ticks": 209, "entries": [209], "sites": spots, "variants": controls + end}


def chae_recipe(name, series):
    plan = recipe(name, "pan" if series == "drift" else series)
    plan["palette"] = "chae"
    # The controller squares the distance beyond its 0.2 dead zone.
    # Measure fine motion and a clearly visible sweep separately.
    if series == "drift":
        plan.update(frames=42, stride=4, pan=0.22)
    if series == "pan":
        plan.update(frames=27, stride=4, pan=0.42)
    labels = [("ref", chae.REFERENCE)]
    if series == "sweep":
        if name == "d":
            plan["ticks"] = 209
            plan["entries"] = [209]
        labels.extend([("thin", "11111"), ("moss", "21111"), ("bold", "22222")])
    labels.extend([("pick", chae.SELECTED), ("same", chae.REFERENCE)])
    plan["variants"] = labels
    return plan


def check_images(output, name, plan):
    labels = ["road" + str(v) for v in plan.get("entries", [])]
    for row in plan.get("sites", []):
        labels.append(row[0])
        labels.extend(f"{row[0]}{i:03d}" for i in range(plan.get("frames", 0)))
    hashes = {}
    for view in labels:
        by_variant = {}
        for tag, _ in plan["variants"]:
            path = output / f"{name}-{view}-{tag}.png"
            by_variant[tag] = hashlib.sha256(path.read_bytes()).hexdigest()
        if by_variant["same"] != by_variant["ref"]:
            raise ValueError(f"{name}-{view}: time or camera drift between paired renders")
        if by_variant["pick"] == by_variant["ref"]:
            raise ValueError(f"{name}-{view}: selected shader had no visible effect")
        hashes[view] = by_variant
    return hashes


def capture(project, work, output, name, series, palette="classic"):
    plan = chae_recipe(name, series) if palette == "chae" else recipe(name, series)
    config = output / (name + ".json")
    config.write_text(json.dumps(plan, indent=2) + "\n")
    resolution = {"wind": "800x450", "drift": "800x450", "pan": "800x450", "pair": "1280x720", "sweep": "960x540"}[series]
    cmd = [
        "godot",
        "--path",
        str(project),
        "--display-driver",
        "x11",
        "--rendering-method",
        "gl_compatibility",
        "--audio-driver",
        "Dummy",
        "--resolution",
        resolution,
        "--disable-render-loop",
        "--fixed-fps",
        "60",
        "--script",
        str(TOOLS / "lookdev/render.gd"),
        "--",
        name,
        str(output),
        str(config),
    ]
    proc = subprocess.run(
        cmd, env=review_env(work), text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False, timeout=1800
    )
    (output / (name + ".log")).write_text(proc.stdout)
    if proc.returncode or "ERROR:" in proc.stdout or f"FINISH {name}" not in proc.stdout:
        raise RuntimeError(f"Check {name}.log before using captures")
    hashes = check_images(output, name, plan)
    (output / (name + "-sha256.json")).write_text(json.dumps(hashes, indent=2) + "\n")
    print("MATCH", name, len(hashes), "paired views with identical repeats", flush=True)


def run(source, output, names, series, palette="classic"):
    if output.is_relative_to(source) or output.is_relative_to(TOOLS.parents[1]):
        raise ValueError("Write test outputs outside the game and build")
    if not names or len(set(names)) != len(names):
        raise ValueError("Select each map once")
    if series in ("drift", "wind", "pan") and list(names) != ["d"]:
        raise ValueError("Use D alone for the ford camera probes")
    if series == "drift" and palette != "chae":
        raise ValueError("The drift test requires the chae palette")
    manifest = verify_inventories(source)
    classic = "art/shared/season/crown.gdshaderinc" in manifest["added"]
    pinned = "art/shared/season/ridge.gdshaderinc" in manifest["added"]
    if manifest["mode"] != "study" or pinned or classic != (palette == "chae"):
        base = "classic" if palette == "chae" else "previous"
        raise ValueError(f"Prepare a clean study with --look {base} first")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        work = Path(temp)
        project = work / "project"
        # Exclude old imports. Test switches must never reach an exported build.
        shutil.copytree(source / "raw", project, ignore=shutil.ignore_patterns(".godot"))
        shutil.copytree(source / "overlay/art", project / "art")
        godot(project, work, "--import")
        if palette == "chae":
            chae.masks(project, project / "art", work, names, godot)
        installer = chae.install if palette == "chae" else lookdev.install
        installer(project / "art", trials=True)
        for name in names:
            capture(project, work, output, name, series, palette)
    if verify_inventories(source) != manifest:
        raise ValueError("Study changed during the paired renders")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--palette", choices=("classic", "chae"), default="classic")
    cli.add_argument("--maps", choices=list(MAPS), nargs="+", default=["d"])
    cli.add_argument("--series", choices=["pair", "sweep", "wind", "pan", "drift"], default="pair")
    args = cli.parse_args()
    run(args.source.resolve(strict=True), args.output.resolve(), args.maps, args.series, args.palette)
