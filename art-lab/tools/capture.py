"""Capture actual 1280x720 game views in a disposable build using X11 / Xvfb."""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from prepare import KIT, TOOLS, godot, review_env
from verify import verify_inventories
from movement import reference
from camera_reference import check_survey


def check_quality(samples, painted):
    expected = {"post_aa": 0, "scale": 1.0, "brush": False, "ink": painted, "eco": painted}
    for sample in samples:
        for key, value in expected.items():
            if sample.get(key) != value:
                raise ValueError(f"{sample['id']}: D {key} expected {value}, got {sample.get(key)}")


def capture(root, name, target, scratch):
    source = root / name
    target.mkdir()
    godot(source, scratch, "--import")
    env = review_env(scratch, WIDTH="1280", CHECK_ART=str(int(name == "project")),
                     OUT=str(target), SAMPLES=str(KIT / "qa/chosen.json"))
    cmd = ["godot", "--path", str(source), "--display-driver", "x11",
           "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
           "--resolution", "1280x720", "--disable-render-loop", "--fixed-fps", "60",
           "--script", str(TOOLS / "survey.gd")]
    run = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         env=env, text=True, check=False, timeout=360)
    if run.returncode or "ERROR:" in run.stdout:
        print(run.stdout[:3000])
        raise RuntimeError(run.stdout[-2000:])
    frames = [json.loads(row[5:]) for row in run.stdout.splitlines() if row.startswith("VIEW ")]
    quality = [json.loads(row[8:]) for row in run.stdout.splitlines() if row.startswith("QUALITY ")]
    wanted = [r[0] for r in json.loads((KIT / "qa/chosen.json").read_text())]
    if ([r["row"][0] for r in frames] != wanted or [q["id"] for q in quality] != wanted
            or any(not (target / (key+".png")).is_file() for key in wanted)):
        raise ValueError(f"{name}: missing capture")
    (target / "camera.json").write_text(json.dumps({"views":frames, "quality":quality}, indent=2)+"\n")
    check_quality(quality, name == "project")
    return frames, [q["fov"] for q in quality]


def review(root, output):
    info = verify_inventories(root)
    if info["mode"] not in ("painted", "study"):
        raise ValueError("Build --mode painted first")
    if output.is_relative_to(root) or output.is_relative_to(TOOLS.parents[1]):
        raise ValueError("Use a new folder outside the game and build")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        before = capture(root, "raw", output / "raw", Path(temp) / "raw")
        after = capture(root, "project", output / "spring", Path(temp) / "painted")
    if before != after:
        raise ValueError("Player, view direction or FOV changed. Check both camera.json files")
    reviewed = reference(info)
    check_survey(before, reviewed)
    same = [p.name for p in (output / "raw").glob("*.png")
            if p.read_bytes() == (output / "spring" / p.name).read_bytes()]
    if same:
        raise ValueError("Identical render, check the D layer: " + str(same))
    if verify_inventories(root) != info:
        raise ValueError("Package changed during camera checks")
    for name in ("manifest.json", "checks.json"):
        shutil.copyfile(root / name, output / name)
    print("MATCH camera, player and FOV across", len(before[0]), "pairs at 1280x720")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    review(args.prepared.resolve(strict=True), args.output.resolve())
