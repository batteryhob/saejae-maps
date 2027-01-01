#!/usr/bin/env python3
"""Exercise real L materials and collision in memory. Keep the expected failures separate."""
from collections import Counter
import json
from pathlib import Path
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "saejae-integration-qa/scripts"))
import verify

# Extend the actual driver, so all route, lighting and visibility checks still run.
PROBE = """extends "res://tools/woodland/audit/nine.gd"

func check_mount(stage: Node, skin: Node, layer: Node, id: String) -> void:
    var rock := stage.get_node("Pieces/l_cave/Skin/Granite/Rock") as MeshInstance3D
    rock.get_active_material(0).set_shader_parameter("pigment", 0)
    var wall := stage.get_node("Props/BOSS/Skin/Tower/Wall") as MeshInstance3D
    wall.get_active_material(0).set_shader_parameter("pigment", 0)
    var body := stage.get_node("Pieces/l_gwan/solid") as StaticBody3D
    body.set_collision_layer_value(1, false)
    super.check_mount(stage, skin, layer, id)
"""

EXPECTED = [
    "ERROR: l missing gate collision",
    "ERROR: l wrong finish on Props/BOSS/Skin/Tower/Wall:0",
    "ERROR: l wrong finish on l_cave/Skin/Granite/Rock:0",
]


def run(directory):
    verify.doctor(directory)
    out = Path(tempfile.mkdtemp(prefix="finish-test-", dir=directory / "evidence"))
    probe = out / "wrong_pigment.gd"
    probe.write_text(PROBE, encoding="utf-8")
    # Require a green control through the same map, engine, and profile isolation.
    _, clean = verify.invoke(directory, "control", ["--script", "res://tools/woodland/audit/nine.gd",
                                                   "--", "l"], window=True, folder=out)
    for tag in ("l", "l-high"):
        verify.check(any(s.startswith(f"NINE {tag} ") and "floor=120 " in s for s in clean.splitlines()),
                     f"missing control walk {tag}")
    verify.check("NINE l failures=0" in clean.splitlines(), "incomplete control")
    try:
        verify.invoke(directory, "faults", ["--script", probe, "--", "l"], window=True, folder=out)
    except ValueError:
        bad, = out.glob("faults-*")
        lines = (bad / "godot.log").read_text(encoding="utf-8").splitlines()
        errors = [line.strip() for line in lines if "ERROR:" in line]
        if (json.loads((bad / "command.json").read_text(encoding="utf-8"))["exit"] != 1
                or "NINE l failures=6" not in lines or Counter(errors) != Counter(EXPECTED * 2)):
            raise
    else:
        raise SystemExit("Failed to detect missing granite paint or collision")
    verify.doctor(directory)
    print("FINISH TEST PASS", out)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: test_finishes.py LAUNCHED_RUN")
    run(Path(sys.argv[1]).resolve(strict=True))
