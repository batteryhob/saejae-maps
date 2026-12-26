"""Compare the same three-field input trace before and after adding inert test scenes in a temporary copy."""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
EMPTY = '[gd_scene format=3]\n\n[node name="Probe" type="Node3D"]\n'
# No mesh or script. The huge solid and second camera would disrupt play if imported as gameplay.
SENTINEL = """[gd_scene load_steps=2 format=3]

[sub_resource type="BoxShape3D" id="BoxShape3D_probe"]
size = Vector3(160, 10, 160)

[node name="Probe" type="Node3D"]

[node name="ConflictingCamera" type="Camera3D" parent="."]
current = true

[node name="ConflictingBody" type="StaticBody3D" parent="."]

[node name="Shape" type="CollisionShape3D" parent="ConflictingBody"]
position = Vector3(0, 4, 0)
shape = SubResource("BoxShape3D_probe")
"""


def trial(source, label, root):
    plan = HERE / "plans" / "round-trip.json"
    log = root / (label + ".log")
    with log.open("w") as out:
        result = subprocess.run([sys.executable, str(HERE / "play.py"), str(plan),
                                 "--source", str(source)], stdout=out, stderr=subprocess.STDOUT)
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
                        help="Also put an invalid camera and a static collision body in each replacement.")
    opts = parser.parse_args()
    folder = Path(tempfile.mkdtemp(prefix="saejae-skin-qa-"))
    print(folder, flush=True)
    source = folder / "test-game"
    source.mkdir()
    for filename in ("main.tscn", "project.godot"):
        shutil.copyfile(opts.source / filename, source / filename)
    for name in ("src", "maps", "fonts", "pieces"):
        if (opts.source / name).is_dir():
            shutil.copytree(opts.source / name, source / name)
    base = trial(source, "plain", folder)
    for name in "abc":
        location = source / "art" / name
        location.mkdir(parents=True)
        (location / f"{name}_fire1.tscn").write_text(SENTINEL if opts.adversarial else EMPTY)
    modified = trial(source, "probe", folder)
    log = (modified / "engine.log").read_text(errors="replace")
    for name in "abc":
        marker = f"art/{name}/{name}_fire1.tscn"
        lines = [s for s in log.splitlines() if marker in s]
        expected = 1 if name == "c" else 2
        if lines.count("SKIN_LOADED res://" + marker) != expected:
            raise RuntimeError(f"Missing or unexpected Skin scene on {name} arrival")
        if opts.adversarial and (not any("카메라" in s for s in lines) or not any("충돌" in s for s in lines)):
            raise RuntimeError(f"No camera and collision rejection evidence for {name}")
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
