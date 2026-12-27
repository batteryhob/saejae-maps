"""Verify the assembled directory in independent Godot processes. Run outside the source tree."""
import argparse
import json
from pathlib import Path
import re
import tempfile

from prepare import MAPS, TOOLS, digest, godot

MODES = ("foundation", "painted", "study")


def _generated_sidecar(path, rel, expected):
    """Only unlisted sidecars paired with an inventoried source can be generated."""
    source = rel.rsplit(".", 1)[0]
    if source not in expected:
        return False
    if path.suffix == ".uid" and source.endswith((".gd", ".gdshader", ".gdshaderinc")):
        return re.fullmatch(rb"uid://[a-z0-9]+\r?\n?", path.read_bytes()) is not None
    if path.suffix == ".import" and source.endswith((".ttf", ".otf", ".png", ".jpg", ".jpeg", ".webp")):
        lines = path.read_text(encoding="utf-8").splitlines()
        return lines[:1] == ["[remap]"] and f'source_file="res://{source}"' in lines
    return False


def _check_tree(root, expected, imported):
    if root.is_symlink() or not root.is_dir():
        raise ValueError(f"Expected a real directory at {root}")
    missing = set(expected)
    pending = [root]
    while pending:
        for path in pending.pop().iterdir():
            rel = path.relative_to(root).as_posix()
            if path.is_symlink():
                raise ValueError(f"Unexpected symlink in {root.name}: {rel}")
            if path.is_dir():
                # Only a Godot project's top-level editor cache is disposable.
                if not (imported and rel == ".godot"):
                    pending.append(path)
            elif not path.is_file():
                raise ValueError(f"Unexpected special file in {root.name}: {rel}")
            elif rel in expected:
                if digest(path) != expected[rel]:
                    raise ValueError(f"Changed file in {root.name}: {rel}")
                missing.remove(rel)
            elif not (imported and _generated_sidecar(path, rel, expected)):
                raise ValueError(f"Unexpected file in {root.name}: {rel}")
    if missing:
        raise ValueError(f"Missing files in {root.name}: {sorted(missing)}")


def verify_inventories(out):
    """Check all three copies before loading any project code in Godot."""
    path = out / "manifest.json"
    if path.is_symlink() or not path.is_file():
        raise ValueError("Expected a regular manifest.json")
    manifest = json.loads(path.read_text(encoding="utf-8"))
    if manifest.get("mode") not in MODES or manifest.get("seasons") != MAPS:
        raise ValueError("Unexpected mode or map seasons")
    baseline, added = manifest.get("baseline"), manifest.get("added")
    if not isinstance(baseline, dict) or not isinstance(added, dict):
        raise ValueError("Missing or invalid package inventories")
    if any(p.startswith("art/") for p in baseline) or any(not p.startswith("art/") for p in added):
        raise ValueError("Only the overlay may supply art/ files")
    if "project.godot" not in baseline or any(f"art/{name}/ground.tscn" not in added for name in MAPS):
        raise ValueError("Missing game or seasonal ground entry")
    _check_tree(out / "overlay", added, False)
    _check_tree(out / "raw", baseline, True)
    _check_tree(out / "project", {**baseline, **added}, True)
    return manifest


def sample(project, home, name, mode):
    output = godot(project, home, "--audio-driver", "Dummy", "--resolution", "1280x720",
                   "--fixed-fps", "60", "--disable-render-loop", "--script",
                   TOOLS / "check_maps.gd", "--", name, mode)
    rows = [json.loads(line[len("ART_CHECK "):]) for line in output.splitlines()
            if line.startswith("ART_CHECK ")]
    if len(rows) != 1 or not rows[0]["ok"] or not rows[0]["digest"]:
        raise RuntimeError(output[-1500:])
    return rows[0]


def verify_package(out, expected_mode=None):
    manifest = verify_inventories(out)
    mode = manifest["mode"]
    if expected_mode and expected_mode != mode:
        raise ValueError(f"Expected {expected_mode} package, got {mode}")
    raw = out / "raw"
    project = out / "project"

    accounts = []
    with tempfile.TemporaryDirectory(dir=out) as location:
        work = Path(location)
        for name in MAPS:
            base = sample(raw, work / ("raw-" + name), name, "raw")
            art = sample(project, work / ("art-" + name), name, mode)
            if base["digest"] != art["digest"]:
                raise RuntimeError(f"Different map geometry, exits or camera in {name}")
            accounts.append({"before": base, "after": art})
            print("MATCH", name, art["digest"], art["shapes"], art["season"], flush=True)
        if mode in ("painted", "study"):
            # The pine slot can disappear without taking the entire D scene with it.
            pine = project / "art/d/d_pine1.tscn"
            unused = work / pine.name
            pine.rename(unused)
            try:
                without_pine = sample(project, work / "no-pine", "d", mode)
                if without_pine["digest"] != accounts[3]["before"]["digest"]:
                    raise RuntimeError("D changed when the pine Skin was removed")
                print("MATCH d without pine Skin", flush=True)
            finally:
                unused.rename(pine)
            trial = godot(project, work / "lod", "--script", TOOLS / "lod/check.gd")
            if "LOD errors=0" not in trial:
                raise RuntimeError(trial[-1500:])
            for row in trial.splitlines():
                if "flips=" in row or "LOD errors=" in row:
                    print(row)
    if verify_inventories(out) != manifest:
        raise ValueError("Package changed during the Godot checks")
    (out / "checks.json").write_text(json.dumps(accounts, indent=2)+"\n", encoding="utf-8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("--mode", choices=MODES, help="Require a specific prepared mode")
    args = cli.parse_args()
    verify_package(args.prepared.resolve(strict=True), args.mode)
