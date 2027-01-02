"""Check the committed player assets in a fresh Godot project. Use --full for in-map tests."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
QA = ".agents/skills/saejae-integration-qa/scripts/verify.py"
RESOURCES = ("tests/vistas15/art_resources.gd", "jeongja/test_paint.gd",
             "tools/woodland/audit/forest_test.gd", "grotto/test_candles.gd", "tests/baked_spec.gd")
PLACEMENT = ("tests/campfire.gd", "tests/waymarks/check.gd abcdefghijklmno", "jeongja/test_placement.gd",
             "gwan/test_gate.gd f i l o", "hongye/test_bridges.gd abfk --fine",
             "tests/vistas15/bridge_walk.gd abf", "tests/vistas15/arch_corner.gd",
             "tests/vistas15/arch_foot.gd", "tests/vistas15/pass_mist.gd",
             "tests/vistas15/gate_walk.gd", "tests/vistas15/ground_wear.gd", "grotto/test_prayer.gd",
             "seonghwang/test_journey.gd 1 2 3 4 5", "tests/vistas15/collision_digest.gd")


def call(*args, stdout=None):
    print("+", *args, flush=True)
    subprocess.run([sys.executable, "-B", *args], cwd=ROOT, check=True, stdout=stdout)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--full", action="store_true", help="also load every map and exercise the landmarks")
    full = parser.parse_args().full
    os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
    call("tests/vistas15/architecture.py", "--negative", "--isolated")
    call("tests/vistas15/eaves.py", "--negative")
    call("tests/vistas15/masonry.py", "--negative")

    run = Path(tempfile.mkdtemp(prefix="saejae-assets-"))
    print("QA", run, flush=True)
    call(QA, "launch", run)
    for probe in RESOURCES + (PLACEMENT if full else ()):
        call(QA, "drive", run, *probe.split())
    evidence = run / "evidence"
    with (evidence / "player.json").open("w", encoding="utf-8") as manifest:
        call("tests/vistas15/inventory.py", "--qa", evidence / "sources.json", stdout=manifest)
    call(QA, "cleanup", run)
    print("ASSETS PASS", "full" if full else "resources", evidence)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
