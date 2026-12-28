"""Reproduce the shader test on a --mode study --look previous build (X11)."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import lookdev
from prepare import KIT, MAPS, TOOLS, godot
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
            return dict(
                ticks=100, sites=[camera], stride=4, frames=14, pan=0.36, variants=[controls[0]] + end
            )
        variants = [controls[0]]
        return dict(ticks=100, sites=[camera], stride=4, frames=8, pan=0, variants=variants + end)
    if series == "pair":
        return dict(ticks=209, entries=[209], sites=spots, variants=[controls[0]] + end)
    # No road input before the two D sites in the isolated material tests.
    if map_id == "d":
        return dict(ticks=100, sites=spots[:2], variants=controls + end)
    return dict(ticks=209, entries=[209], sites=spots, variants=controls + end)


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


def capture(project, work, output, name, series):
    plan = recipe(name, series)
    config = output / (name + ".json")
    config.write_text(json.dumps(plan, indent=2) + "\n")
    env = dict(
        os.environ,
        HOME=str(work),
        XDG_DATA_HOME=str(work / "data"),
        XDG_CACHE_HOME=str(work / "cache"),
        XDG_CONFIG_HOME=str(work / "config"),
        D_STYLE="light",
        D_SEASON="spring",
        D_BRUSH="raw",
        D_ECO="on",
        D_MUK="all",
        D_CORD="on",
        D_RANGES="on",
        D_SHELTER="on",
    )
    resolution = {"wind": "800x450", "pan": "800x450", "pair": "1280x720", "sweep": "960x540"}[series]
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
        cmd, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800
    )
    (output / (name + ".log")).write_text(proc.stdout)
    if proc.returncode or "ERROR:" in proc.stdout or f"FINISH {name}" not in proc.stdout:
        raise RuntimeError(f"Check {name}.log before using captures")
    hashes = check_images(output, name, plan)
    (output / (name + "-sha256.json")).write_text(json.dumps(hashes, indent=2) + "\n")
    print("MATCH", name, len(hashes), "paired views with identical repeats", flush=True)


def run(source, output, names, series):
    if output.is_relative_to(source) or output.is_relative_to(TOOLS.parents[1]):
        raise ValueError("Write test outputs outside the game and build")
    manifest = verify_inventories(source)
    if manifest["mode"] != "study" or "art/shared/season/crown.gdshaderinc" in manifest["added"]:
        raise ValueError("Prepare a clean study with --look previous first")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        work = Path(temp)
        project = work / "project"
        # Exclude old imports. Test switches must never reach an exported build.
        shutil.copytree(source / "raw", project, ignore=shutil.ignore_patterns(".godot"))
        shutil.copytree(source / "overlay/art", project / "art")
        godot(project, work, "--import")
        lookdev.install(project / "art", trials=True)
        for name in names:
            capture(project, work, output, name, series)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--maps", choices=list(MAPS), nargs="+", default=["d"])
    cli.add_argument("--series", choices=["pair", "sweep", "wind", "pan"], default="pair")
    args = cli.parse_args()
    run(args.source.resolve(strict=True), args.output.resolve(), args.maps, args.series)
