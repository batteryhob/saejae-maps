"""Compare the same three-field input trace before and after adding inert test scenes in a temporary copy."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess
import sys
import tempfile

from play import game_tools

HERE = Path(__file__).resolve().parent
EMPTY = '[gd_scene format=3]\n\n[node name="Probe" type="Node3D"]\n'
# A skin may add neither a physics body nor its own camera.
CAMERA = """
[node name="ConflictingCamera" type="Camera3D" parent="."]
current = true
"""
BODY = """
[node name="ConflictingBody" type="StaticBody3D" parent="."]
"""


def rejected(source, root):
    # Check each failure independently. The loader stops on the first invalid node.
    _, import_copy = game_tools()
    import_copy(source)
    for reason, extra in (("카메라", CAMERA), ("충돌", BODY)):
        (source / "art/a/a_plinth.tscn").write_text(EMPTY + extra)
        cmd = ["godot", "--headless", "--path", str(source), "--fixed-fps", "60",
               "--quit-after", "600", "res://maps/a.tscn"]
        result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                env=dict(os.environ, XDG_DATA_HOME=str(root / "data")), timeout=300)
        (root / (reason + ".log")).write_text(result.stdout)
        if result.returncode != 2 or not any("a_plinth" in line and reason in line and "ERROR:" in line
                                              for line in result.stdout.splitlines()):
            raise RuntimeError(f"No {reason} rejection in {root}")
    print("SKIN_CHECK camera and collision rejected separately")


def trial(source, label, root):
    plan = HERE / "plans" / "round-trip.json"
    log = root / (label + ".log")
    with log.open("w") as out:
        result = subprocess.run([sys.executable, str(HERE / "play.py"), str(plan),
                                 "--source", str(source)], stdout=out, stderr=subprocess.STDOUT,
                                 env=dict(os.environ, TMPDIR=str(root)))
    if result.returncode:
        raise RuntimeError(f"Failed trace. See {log}")
    job = Path(log.read_text().splitlines()[0])
    phase = next(job.glob("000-*"))
    print(label, phase, flush=True)
    return phase


def sha(path):
    with path.open("rb") as file:
        digest = hashlib.sha256()
        for chunk in iter(lambda: file.read(65536), b""):
            digest.update(chunk)
        return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=HERE.parent)
    parser.add_argument("--adversarial", action="store_true",
                        help="Test rejection of a camera and a collision body in separate replacements.")
    opts = parser.parse_args()
    folder = Path(tempfile.mkdtemp(prefix="saejae-skin-qa-"))
    print(folder, flush=True)
    source = folder / "test-game"
    copy_project, _ = game_tools()
    copy_project(opts.source, source)
    if opts.adversarial:
        rejected(source, folder)
        return
    base = trial(source, "plain", folder)
    for name in "abc":
        (source / "art" / name / f"{name}_plinth.tscn").write_text(EMPTY)
    modified = trial(source, "probe", folder)
    log = (modified / "engine.log").read_text(errors="replace")
    for name in "abc":
        marker = f"art/{name}/{name}_plinth.tscn"
        lines = [s for s in log.splitlines() if marker in s]
        expected = 1 if name == "c" else 2
        if lines.count("SKIN_LOADED res://" + marker) != expected:
            raise RuntimeError(f"Missing or unexpected Skin scene on {name} arrival")
    evidence = {}
    for key in ("frames.jsonl", "result.json"):
        evidence[key] = [sha(folder / key) for folder in (base, modified)]
    (folder / "comparison.json").write_text(json.dumps(evidence, indent=2))
    for key, (a, b) in evidence.items():
        if a != b:
            raise RuntimeError(f"{key} differs. Inspect both input traces for timing and state.")
    print("SKIN_CHECK three maps, five arrivals, same frames and outcome")


if __name__ == "__main__":
    main()
