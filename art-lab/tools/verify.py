"""Verify the assembled directory in independent Godot processes. Run outside the source tree."""
import argparse
import json
from pathlib import Path
import tempfile

from prepare import MAPS, TOOLS, digest, godot, inventory


def sample(project, home, name, mode):
    output = godot(project, home, "--audio-driver", "Dummy", "--resolution", "1280x720",
                   "--fixed-fps", "60", "--disable-render-loop", "--script",
                   TOOLS / "check_maps.gd", "--", name, mode)
    rows = [json.loads(line[len("ART_CHECK "):]) for line in output.splitlines()
            if line.startswith("ART_CHECK ")]
    if len(rows) != 1 or not rows[0]["ok"] or not rows[0]["digest"]:
        raise RuntimeError(output[-1500:])
    return rows[0]


def verify_package(out):
    manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
    mode = manifest["mode"]
    raw = out / "raw"
    project = out / "project"
    if inventory(out / "overlay") != manifest["added"]:
        raise ValueError("Overlay differs from its manifest")
    for group in ("baseline", "added"):
        for rel, sha in manifest[group].items():
            if group == "added" and (not rel.startswith("art/") or rel in manifest["baseline"]):
                raise ValueError(rel)
            if group == "baseline" and digest(raw / rel) != sha:
                raise ValueError("Raw file changed: " + rel)
            if not rel.endswith(".import") and digest(project / rel) != sha:
                raise ValueError("Play copy changed: " + rel)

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
        if mode == "painted":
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
    (out / "checks.json").write_text(json.dumps(accounts, indent=2)+"\n", encoding="utf-8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    verify_package(cli.parse_args().prepared.resolve(strict=True))
