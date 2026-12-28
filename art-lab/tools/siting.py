"""Generate placement plans against the actual game, once per handoff."""
import json
from pathlib import Path
import shutil

SCRIPT = Path(__file__).with_name("siting_bake.gd")


def bake(project, delta, home, godot, name):
    rel = Path("art", name, "siting.json")
    out = delta / rel
    log = godot(project, home, "--fixed-fps", "60", "--disable-render-loop",
                "--script", SCRIPT, "--", name, out)
    if f"SITING {name} " not in log or not out.is_file():
        raise ValueError(f"{name}: missing Land placement review")
    stats = json.loads(out.read_text())["stats"]
    print("SITING", name, stats, flush=True)
    shutil.copyfile(out, project / rel)
