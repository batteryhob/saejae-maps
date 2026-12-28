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
PROBE_TICKS = (209, 269)
EFFECTS = ("verge", "exposure", "herbs")
# Reject isolated antialias noise. Require changes of at least five levels
# in one 8-bit channel, over several pixels in two separate 16 px cells.
MIN_LEVELS = 5
MIN_PIXELS = 64
MIN_TILES = 2


def capture(source, mode, target, scratch, name):
    home = scratch / (mode + "-" + name)
    home.mkdir()
    cmd = ["godot", "--path", str(source), "--display-driver", "x11",
           "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
           "--resolution", "1280x720", "--disable-render-loop", "--fixed-fps", "60",
           "--script", str(TOOLS / "entry.gd"), "--", name, str(target), mode]
    run = subprocess.run(cmd, env=review_env(home), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, check=False, timeout=600)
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


def _pixels(path):
    import numpy as np
    from PIL import Image

    with Image.open(path) as image:
        if image.size != (1280, 720):
            raise ValueError(f"{path}: wrong gameplay buffer")
        return np.asarray(image.convert("RGB"), dtype=np.int16)


def _change(reference, other):
    import numpy as np

    # Ignore the sky, minimap, altitude and bottom text as well as the
    # centre-line actor. Keep the two near-field corners for grass.
    delta = np.max(np.abs(reference-other), axis=2)
    delta[:256] = 0
    delta[256:560, 528:752] = 0
    delta[560:, 224:1056] = 0
    changed = delta >= MIN_LEVELS
    counts = changed.reshape(45, 16, 80, 16).sum(axis=(1, 3))
    return {"pixels": int(changed.sum()), "tiles": int((counts >= 4).sum()),
            "peak": int(delta.max())}


def probe(target, name):
    """The paired captures use precisely one material intervention per draw."""
    text = (target / (name + ".log")).read_text(encoding="utf-8")
    rows = [json.loads(line[6:]) for line in text.splitlines() if line.startswith("PROBE ")]
    expected = [f"{name}-{tick:03d}.png" for tick in PROBE_TICKS]
    if ([row["image"] for row in rows] != expected
            or any(min(row["ground"], row["herbs"]) < 1 for row in rows)):
        raise ValueError(f"{name}: missing live terrain or meadow controls")
    passed = set()
    for row in rows:
        key = Path(row["image"]).stem
        base = _pixels(target / row["image"])

        def variant(label):
            path = target / "probes" / f"{key}-{label}.png"
            if not path.is_file():
                raise ValueError(f"{key}: missing {label} capture")
            return _pixels(path)

        # The restored frame is a strict, full-screen control. A moving
        # animation or a late shadow update must not pass as surface colour.
        if (base != variant("restore")).any():
            raise ValueError(f"{key}: restored gameplay frame changed")
        row["restored"] = True
        row["off"] = {}
        for label in EFFECTS:
            change = _change(base, variant(label))
            row["off"][label] = change
            if change["pixels"] >= MIN_PIXELS and change["tiles"] >= MIN_TILES:
                passed.add(label)
    missing = set(EFFECTS) - passed
    if missing:
        raise ValueError(f"{name}: no visible response to {sorted(missing)} in walk or turn: {rows}")
    print("PROBE", name, "restored gameplay buffer, visible verge and two exposures", flush=True)
    return rows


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
    effects = {name: probe(output / "study", name) for name in MAPS}
    (output / "probes.json").write_text(json.dumps(effects, indent=2)+"\n", encoding="utf-8")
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
