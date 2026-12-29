"""Rebuild G/H/I in an isolated copy using the game renderer's placement hooks."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

import numpy as np

from fit import fit

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2]
RUNTIME = HERE.parent / "placement" / "runtime"
sys.path.insert(0, str(RUNTIME))
from wash import raster, _water


def godot(folder, script=None, *args):
    env = dict(os.environ, HOME=str(folder / "home"), GODOT_SILENCE_ROOT_WARNING="1")
    env.pop("SJ_BASE_FOREST", None)
    cmd = ["godot", "--headless", "--path", str(folder / "game")]
    cmd += ["--script", str(script), "--", *map(str, args)] if script else ["--import"]
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            env=env, text=True, timeout=1200)
    print(result.stdout, flush=True)
    if result.returncode or "ERROR:" in result.stdout:
        raise RuntimeError(f"Godot failed while running {script or 'import'}")


def light_field(folder, m, work):
    out = raster(m, work / "contact.res.samples")
    # Sample actual river sections from the map's hydrology. The other three
    # channels use the same fitted-mesh canopy and terrain survey as A–F.
    banks = np.array(json.loads((work / "banks.json").read_text()), dtype=np.float32)
    if not len(banks):
        raise ValueError(f"{m}: no river sections")
    origin = np.fromfile(work / "contact.res.samples", "<f4", count=2)
    out[:, :, 1] = _water(out.shape[:2], banks, origin) * 255
    h, w, _ = out.shape
    out.tofile(work / "wash.rgba")
    godot(folder, RUNTIME / "wash.gd", work / "wash.rgba", w, h, work / "wash.res")
    for artifact in ("contact.res", "wash.res"):
        shutil.copyfile(work / artifact, folder / "game" / "art" / m / artifact)


def survey(folder, m, label):
    work = folder / m
    binary = work / f"{label}.bin"
    godot(folder, RUNTIME / "survey.gd", m, binary, work / "contact.res")
    report = work / f"{label}.txt"
    with report.open("w") as stream:
        subprocess.run([folder / "solve", binary], stdout=stream, check=True, timeout=1200)
    return report


def build(folder, m):
    art = folder / "game" / "art"
    work = folder / m
    work.mkdir()
    # Never feed an earlier relocation or fit back into candidate generation.
    (art / "shared" / "groves" / f"{m}.json").write_text("[]\n")
    (art / m / "clearance.json").write_text('{"trees":[],"stones":[]}\n')
    godot(folder, HERE / "plan.gd", m, work)

    def publish_to_copy():
        shutil.copyfile(work / "siting.json", art / m / "siting.json")
        shutil.copyfile(work / "edge.json", art / "shared" / "edge" / f"{m}.json")

    publish_to_copy()
    light_field(folder, m, work)
    fit(work, survey(folder, m, "candidates"))
    publish_to_copy()
    shutil.copyfile(work / "clearance.json", art / m / "clearance.json")
    report = survey(folder, m, "final")
    lines = report.read_text().splitlines()
    if len(lines) != 1 or not lines[0].startswith("COUNT "):
        raise RuntimeError(f"{m}: inspect unresolved collisions in {report}")
    _, roots, lods, stones, fixed = lines[0].split()
    counts = json.loads((work / "siting.json").read_text())["stats"]["selected"]
    if (int(lods) != 3 * int(roots) or int(roots) != counts["trees"] + counts["young"]
            or int(stones) != counts["outcrops"] or int(fixed) <= 0):
        raise RuntimeError(f"{m}: unexpected submission counts in {report}")
    light_field(folder, m, work)
    print(m, lines[0], flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="New directory outside the project")
    parser.add_argument("maps", choices=["g", "h", "i"], nargs="+")
    args = parser.parse_args()
    folder = args.out.resolve()
    if folder.is_relative_to(PROJECT) or folder.exists():
        parser.error("--out must be a new directory outside the project")
    folder.mkdir(parents=True)
    game = folder / "game"
    game.mkdir()
    for tree in ("src", "art", "fonts", "maps"):
        shutil.copytree(PROJECT / tree, game / tree)
    for name in ("project.godot", "main.tscn"):
        shutil.copyfile(PROJECT / name, game / name)
    subprocess.run([os.environ.get("CXX", "g++"), "-std=c++17", "-O3", "-ffp-contract=off",
                    RUNTIME.parent / "solver" / "solve.cpp", "-o", folder / "solve"], check=True)
    godot(folder)
    for m in dict.fromkeys(args.maps):
        build(folder, m)


if __name__ == "__main__":
    main()
