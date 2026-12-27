"""Rebuild and compare both ground-cover sets without loading the game map.

Run from the kit root with Python 3.10+, bash, NumPy and Godot 4.7.2.
Only the new output folder and a temporary Godot project receive any writes.
"""

import argparse
import csv
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MEADOW = HERE.parent / "brushmeadow"
KIT = HERE.parents[1]
PATCH = KIT / "patch"
ASSETS = (
    "plants/blade.tres",
    "art/hanji.png",
    "src/herbs.gdshader",
    "src/paint.gdshaderinc",
    "art/d/looks/light/herbs.gdshader",
    "art/d/looks/light/meadow.gdshaderinc",
    "art/d/snow/herbs.gdshader",
    "art/d/view/clear.gdshaderinc",
)


def rows(path, field):
    with path.open(encoding="utf-8-sig", newline="") as src:
        return {r[field]: r for r in csv.DictReader(src)}


def compare(project, out):
    catalog = rows(KIT / "audit/files.csv", "리소스")
    herbs = rows(MEADOW / "triangles.csv", "파일")
    shrubs = rows(HERE / "plants.csv", "리소스")
    loaded = json.loads((out / "loaded.json").read_text(encoding="utf-8"))
    actual = {item["path"]: item for item in loaded.values()}
    names = {f"res://plants/{f.name}" for f in (project / "plants").glob("*.res")}
    if len(herbs) != 54 or len(shrubs) != 30 or len(names) != 84:
        raise SystemExit("Expected 54 meadow and 30 mountain meshes.")
    if names != herbs.keys() | shrubs.keys() or names != actual.keys():
        raise SystemExit("Delivered, rebuilt and inspected mesh paths differ.")
    failures = []
    with (out / "check.csv").open("w", encoding="utf-8-sig", newline="") as dst:
        writer = csv.writer(dst)
        writer.writerow(
            ["경로", "삼각형", "정점", "재질", "키트 SHA256", "재생성 SHA256", "검사"]
        )
        for path in sorted(names):
            current = actual[path]
            old = catalog[path]
            ref = herbs.get(path) or shrubs[path]
            expected = hashlib.sha256((PATCH / path[6:]).read_bytes()).hexdigest()
            digest = current["sha256"]
            checks = {
                "SHA256": expected
                == digest
                == old["SHA256"]
                == ref.get("SHA256", expected),
                "triangles": current["triangles"]
                == int(old["삼각형"])
                == int(ref.get("신규 삼각형") or ref["삼각형"]),
                "vertices": current["vertices"] == int(old["정점"]),
                "material": current["material"] == old["재질"] == ref["재질"],
            }
            errors = [name for name, ok in checks.items() if not ok]
            if errors:
                failures.append(path)
            writer.writerow(
                [
                    path,
                    current["triangles"],
                    current["vertices"],
                    current["material"],
                    expected,
                    digest,
                    ", ".join(errors) or "OK",
                ]
            )
    if failures:
        raise SystemExit(f"{len(failures)} mismatches. See {out / 'check.csv'}.")


def run(out):
    out.mkdir(parents=True)
    env = os.environ.copy()
    env.update(
        OPENBLAS_NUM_THREADS="1",
        OMP_NUM_THREADS="1",
        LP_NUM_THREADS="1",
        PYTHONDONTWRITEBYTECODE="1",
        PYTHONOPTIMIZE="0",
    )
    log = out / "build.log"
    with tempfile.TemporaryDirectory(prefix="saejae-plants-") as work:
        root = Path(work)
        stage = root / "project"
        stage.mkdir()
        for var in (
            "HOME",
            "XDG_DATA_HOME",
            "XDG_CONFIG_HOME",
            "XDG_CACHE_HOME",
            "TMPDIR",
        ):
            target = root / var
            target.mkdir()
            env[var] = str(target)
        shutil.copyfile(HERE / "catalog.godot", stage / "project.godot")
        for item in ASSETS:
            (stage / item).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(PATCH / item, stage / item)

        def command(*args):
            print(" ".join(map(str, args)), flush=True)
            result = subprocess.run(
                args,
                check=False,
                env=env,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            with log.open("a", encoding="utf-8") as file:
                file.write(result.stdout)
            if result.returncode or "ERROR:" in result.stdout:
                raise SystemExit(f"Command failed. See {log}.\n{result.stdout[-1000:]}")

        command("godot", "--headless", "--path", stage, "--editor", "--import")
        command(sys.executable, "-B", MEADOW / "verify.py")
        command("bash", MEADOW / "build.sh", stage)
        command("bash", HERE / "build.sh", stage)
        command(
            "godot",
            "--headless",
            "--path",
            stage,
            "--script",
            HERE / "inspect.gd",
            "--",
            out / "loaded.json",
            "--all",
        )
        compare(stage, out)
        print(f"84 meshes matched, including SHA256. See {out / 'check.csv'}.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "output", type=Path, help="new report directory outside the kit"
    )
    output = parser.parse_args().output.resolve()
    if output.exists() or KIT in output.parents:
        parser.error("Choose a NEW directory outside the kit.")
    for program in ("bash", "godot", "python3"):
        if not shutil.which(program):
            parser.error(f"Install {program} and add it to PATH.")
    run(output)
