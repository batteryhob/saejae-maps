"""Replay D's 12 archived movement probes against a prepared spring overlay."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from prepare import KIT, LAB, digest, godot
from verify import verify_inventories

PROBES = KIT / "qa/movement"


def adapter(work):
    """Keep archived input, timings and data collection unchanged."""
    original = (PROBES / "walk.gd").read_text(encoding="utf-8")
    old = 'stage.piece("d_pine1").get_node_or_null("Skin")'
    new = 'stage.piece("ground").get_node_or_null("Skin/Dressing")'
    if original.count(old) != 1 or digest(PROBES / "chosen.json") != digest(KIT / "qa/chosen.json"):
        raise ValueError("Check archived walk adapter and camera sites before replay")
    script = work / "walk.gd"
    script.write_text(original.replace(old, new), encoding="utf-8")
    return script


def replay(source, work, script, trace):
    # Import and run only private copies. Preserve the package for a later visual review.
    project = work / "project"
    home = work / "home"
    home.mkdir(parents=True)
    shutil.copytree(source, project, ignore=shutil.ignore_patterns(".godot"))
    godot(project, home, "--import")
    trace.mkdir(parents=True)
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / "data"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_CACHE_HOME=str(home / "cache"),
               TRACE_DIR=str(trace), VIEWS=str(PROBES / "chosen.json"),
               CHECK_ART=str(int(trace.name == "spring")), D_STYLE="light", D_SEASON="spring",
               D_BRUSH="raw", D_MUK="all", D_ECO="on", D_CORD="on", D_RANGES="on", D_SHELTER="on")
    cmd = ["godot", "--headless", "--path", str(project), "--audio-driver", "Dummy",
           "--resolution", "1280x720", "--disable-render-loop", "--fixed-fps", "60",
           "--script", str(script)]
    log = trace / "walk.log"
    with log.open("w", encoding="utf-8") as stream:
        run = subprocess.run(cmd, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=600)
    text = log.read_text(encoding="utf-8")
    if run.returncode or "ERROR:" in text:
        raise RuntimeError(f"Replay failed at {trace}\n{text[-2500:]}")


def review(root, output):
    if output.is_relative_to(root) or output.is_relative_to(LAB.parent):
        raise ValueError("Use a new folder outside the game and build")
    info = verify_inventories(root)
    if info["mode"] not in ("painted", "study") or info["seasons"]["d"] != "spring":
        raise ValueError("Expected a prepared spring D overlay")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        work = Path(temp)
        script = adapter(work)
        recipe = [script, PROBES / "chosen.json", PROBES / "expected_views.json",
                  PROBES / "check.py", Path(__file__), root / "manifest.json"]
        (output / "recipe.sha256").write_text(
            "".join(f"{digest(p)}  {p.name}\n" for p in recipe), encoding="utf-8")
        for folder, season in (("raw", "raw"), ("project", "spring")):
            replay(root / folder, work / season, script, output / "trials" / season)
    # The archived comparator uses assertions. Isolate it from PYTHONOPTIMIZE.
    subprocess.run([sys.executable, "-I", "-B", str(PROBES / "check.py"), str(output), "spring"],
                   check=True, timeout=60)
    result = json.loads((output / "result.json").read_text(encoding="utf-8"))
    if not result["matches"] or len(result["sites"]) != 12 or result["per_map"]["action_recorded"] != 1440:
        raise ValueError("Incomplete movement comparison")
    print("MATCH D raw/spring, 12 sites x 120 action ticks, player, contacts, HUD and camera")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    review(args.prepared.resolve(strict=True), args.output.resolve())
