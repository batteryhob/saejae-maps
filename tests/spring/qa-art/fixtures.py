"""S1 tests/handoff and tests/collision fixture families, bound to actual map ids."""

from contextlib import contextmanager
import re

RECORDER = """extends Node3D
var observed := ""
func on_state(state: String):
    observed = state
"""
SHELL = """[gd_scene format=3]

[ext_resource type="Script" path="res://art/record.gd" id="1"]

[sub_resource type="BoxMesh" id="Unit"]
size = Vector3(0.1, 0.1, 0.1)

[sub_resource type="BoxShape3D" id="StrayBox"]
size = Vector3(160, 10, 160)

[node name="Fixture" type="Node3D"]
script = ExtResource("1")

[node name="UnitMesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Unit")
"""
STRAY = """
[node name="StrayCamera" type="Camera3D" parent="."]
current = true

[node name="StrayBody" type="StaticBody3D" parent="."]

[node name="Shape" type="CollisionShape3D" parent="StrayBody"]
position = Vector3(0, 4, 0)
shape = SubResource("StrayBox")
"""


@contextmanager
def overlay(files):
    """Replace only the selected files in a private game copy. Restore even on failure."""
    original = {}
    try:
        for path, content in files.items():
            original[path] = path.read_bytes() if path.exists() else None
            path.write_bytes(content if isinstance(content, bytes) else content.encode("utf-8"))
        yield
    finally:
        for path, data in original.items():
            if data is None:
                path.unlink(missing_ok=True)
            else:
                path.write_bytes(data)


def fixtures(game, field, plain):
    art = game / "art"
    files = {art / "record.gd": RECORDER}
    for name in plain["selected"]:
        if not re.fullmatch(r"[a-zA-Z0-9_]+", name):
            raise ValueError(f"Unexpected id {name!r}")
        files[art / field / (name + ".tscn")] = SHELL
    return files


def rejection_errors(field, code, text, files):
    """Every malformed scene must be rejected before the map goes live."""
    issues = []
    if code != 2 or "HANDOFF " in text or f"[map {field}] " in text:
        issues.append(f"expected exit 2 before play, got {code}")
    errors = [line for line in text.splitlines() if "ERROR:" in line]
    for path in files:
        marker = f"ERROR: map {field}: {path.stem} 교체 장면을 쓸 수 없다."
        resource = f"res://{path.parent.parent.name}/{field}/{path.name}"
        match = [line for line in errors if line.startswith(marker) and resource in line]
        if len(match) != 1:
            issues.append("expected one rejection for " + resource)
        else:
            errors.remove(match[0])
    return issues + errors


def node(name, kind, parent=".", attrs=""):
    link = "" if parent is None else f' parent="{parent}"'
    return f'\n[node name="{name}" type="{kind}"{link}]\n{attrs}\n'


def shape(parent=".", disabled=False):
    attrs = 'shape = SubResource("box")'
    if disabled:
        attrs += "\ndisabled = true"
    return node("Shape", "CollisionShape3D", parent, attrs)


def body(x, layer, name="solid", *, kind="StaticBody3D", parent=".", attrs="", disabled=False):
    props = f"position = Vector3({x + 11300}, 10, 12000)\ncollision_layer = {layer}\n{attrs}"
    path = name if parent == "." else f"{parent}/{name}"
    return node(name, kind, parent, props) + shape(path, disabled)


def scene(children, root="Node3D"):
    header = '[gd_scene format=3]\n\n[sub_resource type="BoxShape3D" id="box"]\n'
    return header + node("Probe", root, None) + children


def cases(meta, mode, requested=None):
    """Allocate distinct, real ids. Missing fixture roles are reported explicitly."""
    good = mode == "controls"
    out = {}
    targets = {}
    omitted = []
    slots = {}

    def ids(name, pred=lambda r: True):
        return [r["id"] for r in meta[name] if pred(r)]

    solids = ids("solids")
    trees = ids("solids", lambda r: r["kind"] == "pine")
    normal = [k for k in solids if k not in trees]
    wet = ids("walls", lambda r: r["wet"])
    walls = ids("walls")
    links = ids("links")
    props = [r["id"] for k in ("hint", "loot", "stone") for r in meta["props"] if r["kind"] == k]

    def add(key, names, desc, hits=()):
        if requested is not None and key not in requested:
            return
        pos = next((x for x in names if x not in out), None)
        if pos is None:
            omitted.append(key)
            return
        slots[key] = pos
        out[pos] = desc
        for x, path, layer in hits:
            targets[x + 11300] = (pos + "/" + path, layer)

    grip = body(705, 3, "grip") + body(710, 1, "slick")
    if good:
        add("plain", normal, scene(body(700, 1)), [(700, "solid", [1])])
        add("wall", wet + walls, scene(grip), [(705, "grip", [1, 2]), (710, "slick", [1])])
        add("link", links, scene(body(715, 1)), [(715, "solid", [1])])
        add("crown", trees, scene(body(720, 1) + body(725, 0, "Crown")), [(720, "solid", [1])])
        add("trigger", props, scene(shape(), "Area3D"))
    else:
        add("disabled-shape", normal + solids, scene(body(730, 1) + body(735, 1, "Unused", disabled=True)))
        add("wrong-ground-root", ["ground"], scene(shape(), "StaticBody3D"))
        add("missing-wet-layer", wet, scene(body(755, 3)))
        add("bad-crown", trees, scene(body(720, 1) + body(725, 2, "Crown")))
        add("solid-climb-only", normal + solids, scene(body(700, 1) + body(740, 2, "ClimbOnly")))
        add("wall-climb-only", walls, scene(grip + body(745, 2, "ClimbOnly")))
        add("unexpected-grip", normal + solids, scene(body(730, 3)))
        add("no-grip", walls, scene(body(750, 1)))
        add("no-world", walls, scene(body(760, 2)))
        add(
            "extra-area", solids + walls, scene(body(775, 1) + body(780, 8, "Extra", kind="Area3D"))
        )
        add(
            "second-trigger",
            props,
            scene(shape() + node("Other", "Area3D") + shape("Other"), "Area3D"),
        )
        add(
            "trigger-solid",
            props,
            scene(shape() + node("Extra", "StaticBody3D") + shape("Extra"), "Area3D"),
        )
        add(
            "subviewport",
            walls + solids,
            scene(
                node("Island", "SubViewport", attrs="own_world_3d = true")
                + body(765, 3, "grip", parent="Island")
                + body(770, 1, "slick", parent="Island")
            ),
        )
        add("process-mode", solids + walls, scene(body(785, 1, attrs="process_mode = 3")))
        add(
            "character-body",
            walls + solids,
            scene(
                body(790, 3, "grip")
                + body(795, 1, "slick")
                + body(800, 1, "Actor", kind="CharacterBody3D")
            ),
        )
    return out, {"cases": slots, "untested": omitted, "targets": targets}


def malformed_visual(game, field, plain):
    path = game / "art" / field
    ids = [k for k in plain["selected"] if k not in {"ground", "player", "Sky", "BOSS", "start"}]
    broken = ["[gd_scene format=3]\n" + node("Broken", kind, None)
              for kind in ("Node", "Camera3D", "CollisionShape3D", "CollisionPolygon3D")]
    # Use two separate nested scenes so a camera cannot mask the collision error.
    broken += ["[gd_scene format=3]\n" + node("Art", "Node3D", None) + node("Stray", kind)
               for kind in ("Camera3D", "StaticBody3D")]
    if len(ids) < len(broken):
        raise ValueError("Too few visuals for rejection checks")
    return {path / (name + ".tscn"): scene for name, scene in zip(ids, broken)}


def verify_collision(field, plan, got):
    issues = []
    ids = set(plan["cases"].values())
    if set(got["scenes"]) != ids:
        return ["wrong tested piece ids"]
    for k in ids:
        path = f"res://pieces/{field}/{k}.tscn"
        scene = got["scenes"][k]
        if scene.get("path") != path:
            issues.append("unexpected scene " + k)
        if not scene.get("shapes") or not scene.get("bodies"):
            issues.append("unusable shape " + k)
    if "trigger" in plan["cases"]:
        scene = got["scenes"][plan["cases"]["trigger"]]
        if scene["bodies"] != [["Area3D", 8, 0]]:
            issues.append("invalid trigger")
    for x in range(12000, 12161, 5):
        suffix, layers = plan["targets"].get(x, ("", []))
        for layer in (1, 2, 8):
            expected = got["root"] + "/Pieces/" + suffix if layer in layers else ""
            actual = got["queries"][str(x)][str(layer)]
            if actual != [expected, [expected] if expected else []]:
                issues.append(f"{x} {layer}: expected {expected} got {actual}")
    return issues
