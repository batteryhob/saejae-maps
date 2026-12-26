"""S1 tests/handoff and tests/collision fixture families, bound to actual map ids."""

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


def fixtures(game, field, plain):
    art = game / "art"
    art.mkdir()
    (art / "record.gd").write_text(RECORDER, encoding="utf-8")
    (art / field).mkdir()
    for name in plain["selected"]:
        if not re.fullmatch(r"[a-zA-Z0-9_]+", name):
            raise ValueError(f"Unexpected id {name!r}")
        scene = SHELL + (STRAY if name == plain["feature"] else "")
        (art / field / (name + ".tscn")).write_text(scene, encoding="utf-8")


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
    props = [r["id"] for k in ("hint", "loot", "dummy") for r in meta["props"] if r["kind"] == k]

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
        add("link", links, scene(body(715, 1)))
        add("crown", trees, scene(body(720, 1) + body(725, 0, "Crown")), [(720, "solid", [1])])
        add("trigger", props, scene(shape(), "Area3D"))
        add(
            "disabled-shape",
            normal + solids,
            scene(body(730, 1) + body(735, 1, "Unused", disabled=True)),
            [(730, "solid", [1])],
        )
    else:
        add("wrong-ground-root", ["ground"], scene(shape(), "StaticBody3D"))
        add("missing-wet-layer", wet, scene(body(755, 3)))
        add("bad-crown", trees, scene(body(720, 1) + body(725, 2, "Crown")))
        add("solid-climb-only", normal + solids, scene(body(700, 1) + body(740, 2, "ClimbOnly")))
        add("wall-climb-only", walls, scene(grip + body(745, 2, "ClimbOnly")))
        add("unexpected-grip", normal + solids, scene(body(730, 3)))
        add("no-grip", walls, scene(body(750, 1)))
        add("no-world", walls, scene(body(760, 2)))
        add("link-not-removed", links, scene(body(715, 1, attrs="disable_mode = 2")))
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
    plan = {"cases": slots, "untested": omitted, "targets": targets}
    for key in ("link", "link-not-removed"):
        if key in slots:
            opened = next(row["open"] for row in meta["links"] if row["id"] == slots[key])
            plan["link_open"] = opened
            if good and opened:
                targets[12015] = (slots[key] + "/solid", [1])
    return out, plan


def malformed_visual(game, field, plain):
    path = game / "art" / field
    path.mkdir(parents=True)
    ids = [k for k in plain["selected"] if k not in {"ground", "player", "Sky", "BOSS", "start"}]
    bad = dict(zip(ids, ("Node", "Camera3D", "CollisionShape3D", "CollisionPolygon3D")))
    for name, kind in bad.items():
        (path / (name + ".tscn")).write_text("[gd_scene format=3]\n\n" + node("Broken", kind, None))
    return bad


def verify_collision(mode, field, plan, got, errors, badart):
    issues = []
    valid = mode == "controls"
    ids = set(plan["cases"].values())
    if set(got["scenes"]) != ids:
        issues.append("wrong tested piece ids")
    remaining = list(errors)
    for k in ids:
        path = f"res://pieces/{field}/{k}.tscn"
        scene = got["scenes"].get(k, {})
        if scene.get("path") != (path if valid else ""):
            issues.append("unexpected scene " + k)
        if not scene.get("shapes") or not scene.get("bodies"):
            issues.append("unusable shape " + k)
        if not valid:
            matches = [
                m for m in remaining if m.startswith(f"ERROR: map {field}: {k} ") and path in m
            ]
            if len(matches) == 1:
                remaining.remove(matches[0])
            else:
                issues.append("no unique rejection " + k)
    for k in badart:
        path = f"res://art/{field}/{k}.tscn"
        matches = [m for m in remaining if m.startswith(f"ERROR: blockout: {k} ") and path in m]
        if len(matches) == 1:
            remaining.remove(matches[0])
        else:
            issues.append("no unique bad visual rejection " + k)
    issues.extend(remaining)
    for item in ("link", "link-not-removed"):
        if item in plan["cases"]:
            scene = got["scenes"][plan["cases"][item]]
            opened = plan["link_open"]
            if (
                scene["visible"] != opened
                or scene["mode"] != (0 if opened else 4)
                or any(b[2] for b in scene["bodies"])
            ):
                issues.append("incorrect bridge state or removal mode")
            cycle = got.get("link_cycles", {}).get(plan["cases"][item], [])
            expected_states = [opened, False, True, opened]
            if (
                [step["phase"] for step in cycle] != ["initial", "disabled", "enabled", "restored"]
                or [step["visible"] for step in cycle] != expected_states
                or [step["deck"] for step in cycle] != expected_states
                or [step["mode"] for step in cycle] != [0 if s else 4 for s in expected_states]
            ):
                issues.append("incorrect bridge collision cycle")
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
