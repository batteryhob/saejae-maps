"""Match six gameplay spawns, forward walks and turns on X11, without setting a pose."""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from prepare import LAB, MAPS, TOOLS, digest, godot, review_env
from verify import verify_inventories
import camera_sweep

TICKS = [100, 209, 269]


def capture(source, mode, target, scratch, name):
    home = scratch / (mode + "-" + name)
    home.mkdir()
    cmd = ["godot", "--path", str(source), "--display-driver", "x11",
           "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
           "--resolution", "1280x720", "--disable-render-loop", "--fixed-fps", "60",
           "--script", str(TOOLS / "entry.gd"), "--", name, str(target), mode]
    run = subprocess.run(cmd, env=review_env(home), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, check=False, timeout=300)
    (target / (name + ".log")).write_text(run.stdout, encoding="utf-8")
    if run.returncode:
        raise RuntimeError(run.stdout[-2000:])


def frames(target, name):
    text = (target / (name + ".log")).read_text(encoding="utf-8")
    if "ERROR:" in text:
        raise RuntimeError(text[-2000:])
    result = [json.loads(line[6:]) for line in text.splitlines() if line.startswith("ENTRY ")]
    if [v["tick"] for v in result] != TICKS:
        raise ValueError(f"{name} missing frames")
    if result[0]["actor"] == result[1]["actor"] or result[1]["camera"] == result[2]["camera"]:
        raise ValueError(f"{name} missing walk or turn")
    for v in result:
        if v["image"] != f'{name}-{v["tick"]}.png' or not (target / v["image"]).is_file():
            raise ValueError(f"{name} missing image")
    return result


def compare(raw, study):
    results = {}
    for name in MAPS:
        left, right = frames(raw, name), frames(study, name)
        if left != right:
            raise ValueError(f"{name} player, camera or floor state changed")
        for frame in left:
            file = frame["image"]
            if digest(raw / file) == digest(study / file):
                raise ValueError(f"{name} identical art and blockout")
            frame["before_sha256"] = digest(raw / file)
            frame["after_sha256"] = digest(study / file)
        results[name] = left
        print("MATCH", name, len(left), "gameplay camera pairs", flush=True)
    return results


def review(root, output):
    if output.is_relative_to(root) or output.is_relative_to(LAB.parent):
        raise ValueError("Use a new folder outside the game and build")
    info = verify_inventories(root)
    if info["mode"] != "study":
        raise ValueError("Expected --mode study")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        for folder, mode in (("raw", "raw"), ("project", "study")):
            target = output / mode
            target.mkdir()
            godot(root / folder, Path(temp), "--import")
            for name in MAPS:
                capture(root / folder, mode, target, Path(temp), name)
                frames(target, name)
    for name in MAPS:
        sweeps = [camera_sweep.verify(name, (output / mode / (name + ".log")).read_text())
                  for mode in ("raw", "study")]
        if sweeps[0] != sweeps[1]:
            raise ValueError(f"{name}: player or camera changed while turning")
    result = compare(output / "raw", output / "study")
    if verify_inventories(root) != info:
        raise ValueError("Study changed during capture")
    (output / "entries.json").write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    shutil.copyfile(root / "manifest.json", output / "manifest.json")
    import visual_check
    visual_check.validate(output / "study", result, output / "visual.json")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    review(args.prepared.resolve(strict=True), args.output.resolve())
