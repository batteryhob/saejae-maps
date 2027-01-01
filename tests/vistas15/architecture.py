"""Check scene slots, static dependencies and asset ownership before Godot import."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from inventory import BUILDINGS, inventory, require

ROOT = Path(__file__).resolve().parents[2]
FIELDS = "abcdefghijklmno"
WAYMARKS = {f"waymark/{name}" for name in ("guide.glb", "jangseung.glb", "glyphs.png", "forks.json", "timber.gd", "forks.gd")}
CAMP = "art/shared/campfire/campfire.gd"
PILE = "art/shared/piles/pile.gd"
PILE_COUNTS = {"j": 4, "k": 5, "l": 4, "m": 5, "n": 6, "o": 6}
TEXT = ("project.godot", ".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc")
REF = re.compile(r"""["'](?:\*(?=res://))?((?:res://)?[\w./-]+\.(?:gd|res|tscn|tres|gdshader|gdshaderinc|glb|ttf|jpg|png|json))["']""")


def references(root, name):
    """Literal resource paths only. Map-specific slots are checked separately."""
    for line in (root / name).read_text().splitlines():
        if line.lstrip().startswith(("#", ";")) and not line.lstrip().startswith("#include"):
            continue
        for ref in REF.findall(line):
            if ref.startswith("res://"):
                yield ref.removeprefix("res://")
            elif (name.endswith((".tscn", ".tres")) or "load(" in line
                  or line.lstrip().startswith(("extends ", "#include"))):
                yield (Path(name).parent / ref).as_posix()


def reachable(graph, roots):
    pending = list(roots)
    seen = set()
    while pending:
        parent = pending.pop()
        if parent not in seen:
            seen.add(parent)
            pending.extend(graph.get(parent, ()))
    return seen


def copy_sources(root, folder, keys):
    for key in keys:
        (folder/key).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(root/key, folder/key)


def isolated_load(root, physical):
    """Load only the declared physical closure, with no art, autoloads or import cache."""
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work)
        copy_sources(root, folder, physical)
        (folder/"project.godot").write_text("config_version=5\n")
        keys = sorted(k for k in physical if k.endswith((".tscn", ".gd", ".res", ".tres")))
        proc = subprocess.run(["godot", "--headless", "--path", work,
                               "--script", str(Path(__file__).with_name("load_geometry.gd").resolve()),
                               "--", *keys], capture_output=True, text=True, timeout=120)
        output = proc.stdout + proc.stderr
        require(not proc.returncode and "ERROR:" not in output and f"LOADED {len(keys)}" in output, output)


def physical_files(deps):
    """The travel state, map data and solid geometry must survive an art swap."""
    roots = {"src/map_data.gd", "src/journey.gd", "src/schema.gd"}
    roots.update(p for p in deps if p.startswith(("pieces/", "src/geo/", "src/props/"))
                 or p.startswith("src/player/") and p != "src/player/pose.gd"
                 or p.startswith("maps/") and p.endswith(".gd"))
    physical = reachable(deps, roots)
    leaks = sorted(p for p in physical if p.startswith(("art/", "src/view/"))
                   or p in {"src/player/pose.gd", "src/map_root.gd"}
                   or p.endswith((".gdshader", ".gdshaderinc", ".glb", ".jpg", ".png", ".ttf")))
    require(not leaks, f"Physics depends on visuals: {leaks}")
    return physical


def graph(root, files, isolated, bare):
    deps = {name: set(references(root, name)) for name in files if name.endswith(TEXT)}
    for parent, links in deps.items():
        for link in links:
            require(link in files, f"Missing resource: {parent} -> {link}")
    buildings = {f for f in files if f.split("/")[0] in BUILDINGS and not f.endswith(".import")}
    reached = reachable(deps, set(deps) - buildings)
    require(not buildings - reached, f"Unreferenced building files: {sorted(buildings-reached)}")
    # Surface scenes and per-map tables are loaded by ID. Start from those slots,
    # never from every .gd, otherwise two unused helpers can keep each other alive.
    slots = {name for name in files if re.fullmatch(r"art/[a-o]/[^/]+\.tscn", name)}
    scripts = {name for name in files if name.startswith("art/") and name.endswith(".gd")}
    used = reachable(deps, slots | {name for name in deps if not name.startswith("art/") and name not in buildings})
    require(not scripts - used, f"Orphan art scripts: {sorted(scripts-used)}")
    # Map scenes are composition roots. Geometry itself must work without visual resources.
    physical = physical_files(deps)
    if isolated:
        isolated_load(root, physical)
    if bare:
        # Keep UI, title, scene roots and the gameplay side of each building.
        project = physical | {p for p in files if p.split("/")[0] not in (*BUILDINGS, "art")}
        require(not bare.resolve().is_relative_to(root), "Destination must be external")
        bare.mkdir(parents=True, exist_ok=False)
        copy_sources(root, bare, project)
        # Required slots must still be present. Put inert scenes ONLY in this
        # temporary project, without weakening map_root's missing-file checks.
        for key in files:
            if re.fullmatch(r"art/[a-o]/[^/]+\.tscn", key):
                (bare/key).parent.mkdir(parents=True, exist_ok=True)
                (bare/key).write_text('[gd_scene format=3]\n\n[node name="Probe" type="Node3D"]\n')
    return len(reached & buildings)


def pile_slots(root, files, key, source):
    """Every mound belongs to its map marker, including its non-interactive Skin."""
    rows = re.findall(r'"id"\s*:\s*"([^"]+)"[^{}]*?"kind"\s*:\s*"(leaf|snow)"', source)
    kind = "leaf" if key in "jkl" else "snow"
    expected = {f"art/{key}/{id_}.tscn" for id_, _ in rows}
    require(len(rows) == len(expected) == PILE_COUNTS.get(key, 0), f"Pile markers in {key}: {rows}")
    require(all(actual == kind for _, actual in rows), f"Wrong pile season in {key}: {rows}")
    missing = expected - files
    require(not missing, f"Missing pile slots: {sorted(missing)}")
    for path in files:
        if not path.startswith(f"art/{key}/") or not path.endswith(".tscn") or path.count("/") != 2:
            continue
        scene = (root / path).read_text()
        if path not in expected:
            require(f"res://{PILE}" not in scene and not re.fullmatch(r"[a-o]_(?:leaf|snow)\d+", Path(path).stem),
                    f"Unexpected pile slot: {path}")
            continue
        refs = re.findall(rf'path="res://{re.escape(PILE)}" id="([^"]+)"', scene)
        node = re.search(r'^\[node ([^\n]*)\]\n([^\[]*)', scene, re.M)
        require(len(refs) == 1 and node and 'type="Node3D"' in node[1]
                and f'script = ExtResource("{refs[0]}")' in node[2],
                f"Missing pile root script: {path}")
    return len(expected)


def gate_model(key, ref, scene):
    """The declared model must actually supply this gate, not just appear in the header."""
    ids = re.findall(rf'^\[ext_resource type="PackedScene" path="res://{re.escape(ref)}" id="([^"]+)"\]$', scene, re.M)
    require(len(ids) == 1, f"Wrong gate model in {key}: {ref}")
    assignment = f'ExtResource("{ids[0]}")'
    nodes = re.split(r"(?m)^\[node ", scene)[1:]
    require(nodes, f"Missing gate root: {key}")
    if key == "c":
        require(any(node.splitlines()[0] == f'name="Tower" parent="." instance={assignment}]'
                    for node in nodes[1:]), "Ilju instance missing")
    else:
        props = {line.strip() for line in nodes[0].splitlines()[1:]}
        require(f"model = {assignment}" in props and f'key = "{key}"' in props, f"Unbound gate model: {key}")


def audit(root, files, isolated=False, bare=None):
    files = set(files)

    def fields(pattern):
        return {key for key in FIELDS if pattern.replace("?", key) in files}

    # The title and stage router look up these files by name at runtime.
    required = {"project.godot", CAMP, PILE, "art/shared/shrubs/looks.json", "art/shared/shrubs/measure.json"} | WAYMARKS
    for key in FIELDS:
        required.update({f"maps/{key}.tscn", f"maps/{key}_data.gd", f"art/{key}/ground.tscn",
                         f"art/{key}/clearance.json", f"art/{key}/contact.res",
                         f"art/shared/groves/{key}.json", f"pieces/{key}/{key}_cave.tscn",
                         f"art/shared/edge/{key}.json", f"art/shared/shrubs/plant/{key}.json"})
        if key != "d":  # D uses its own site survey. field.gd references it explicitly.
            required.update({f"art/{key}/siting.json", f"art/{key}/wash.res"})
    require(not required - files, f"Missing map files: {sorted(required - files)}")
    sites = json.loads((root / "jeongja/sites.json").read_text())
    for pattern in ("art/?/annex.tscn", "pieces/?/annex.tscn"):
        require(fields(pattern) == set(sites), f"Sites and {pattern} disagree")
    require(set(sites) == set("bdeghijlm"), f"Unexpected pavilion locations: {sorted(sites)}")
    for key in sites:
        path = f"pieces/{key}/annex.tscn"
        require(f'key = "{key}"' in (root / path).read_text(), f"Wrong site: {path}")
    for texture in ("waymark/glyphs.png", "art/shared/inscriptions.png"):
        require(texture + ".import" in files, f"Missing glyph import: {texture}.import")
    # Two banks of mist behind the single-row gate, one low bank in front.
    mist = "art/c/BOSS.tscn"
    for path in (mist, "art/c/pass_mist.gd", "art/c/pass_mist.gdshader"):
        require(path in files, f"Missing C pass mist: {path}")
    require("res://art/c/pass_mist.gd" in (root / mist).read_text(), "C pass mist script missing")
    gates = fields("art/?/BOSS.tscn")
    require(gates == set("cfilo"), f"Gate skins: {sorted(gates)}")
    for key in gates:
        model = {"c": "ilju", "o": "summit"}.get(key, "gwan")
        ref = f"gwan/{model}.glb"
        require(ref in files, f"Missing gate model: {ref}")
        gate_model(key, ref, (root / f"art/{key}/BOSS.tscn").read_text())
    arches = {key for key in FIELDS if f"art/{key}/{key}_l1.tscn" in files
              and "res://hongye/bridge.gd" in (root / f"art/{key}/{key}_l1.tscn").read_text()}
    require(arches == set("abf"), f"Arch bridges: {sorted(arches)}")
    require("pieces/a/a_l1.tscn" in files, "Missing pieces/a/a_l1.tscn")
    suspension = {"k_l1": "gureum_west.glb", "k_l2": "gureum.glb"}
    for link, model in suspension.items():
        deck, skin = f"pieces/k/{link}.tscn", f"art/k/{link}.tscn"
        require(deck in files, f"Missing suspension deck: {deck}")
        require(skin in files, f"Missing suspension bridge: {skin}")
        require(f"res://hongye/{model}" in (root / skin).read_text(), f"Wrong suspension model: {skin}")
    gate_walls = {"c": "c_posts", "f": "f_gate", "i": "i_gate", "l": "l_gwan", "o": "o_gate"}
    for key, name in gate_walls.items():
        for group in ("art", "pieces"):
            path = f"{group}/{key}/{name}.tscn"
            require(path in files, f"Missing gate wall: {path}")
    forks = json.loads((root / "waymark/forks.json").read_text())
    require(set(forks) == set(FIELDS), "Waymark coverage differs from the map set")
    counts, camps_by_map, forks_by_map, piles_by_map = {}, {}, {}, {}
    for key in FIELDS:
        folder = f"art/{key}/"
        for suffix in ("cave", "plinth", "prayer"):
            path = f"{folder}{key}_{suffix}.tscn"
            require(path in files, f"Missing attachment: {path}")
        ground = (root / folder / "ground.tscn").read_text()
        require(ground.count("res://seonghwang/shrines.gd") == 1, f"Shrine mount: {key}")
        source = (root / f"maps/{key}_data.gd").read_text()
        piles_by_map[key] = pile_slots(root, files, key, source)
        ids = re.findall(r'"id"\s*:\s*"([^"]+)"[^{}]*?"kind"\s*:\s*"stone"', source)
        require(not re.search(r'"kind"\s*:\s*"fire"', source), f"Camp is an environmental asset: {key}")
        rows = forks[key]
        require(len({row["id"] for row in rows}) == len(rows), f"Duplicate waymark ID: {key}")
        require(all(("stone" in row) != ("m" in row) for row in rows), f"Ambiguous waymark role: {key}")
        shrines = [row["stone"] for row in rows if "stone" in row]
        require(sorted(shrines) == sorted(ids), f"Waymark shrine targets: {key}")
        distances = [row["m"] for row in rows if "m" in row]
        require(len(distances) == 2 and all(d > 0 for d in distances), f"Expected two route guides with distances: {key}")
        forks_by_map[key] = len(rows)
        camps = re.findall(r'^\[node name="Camp(\d*)" type="Node3D" parent="\."\]\n([^\[]*)', ground, re.M)
        expected = ["", "2"] if key == "a" else [] if key in "kl" else [""]
        require([name for name, _ in camps] == expected, f"Unexpected camp placements: {key}")
        camps_by_map[key] = len(camps)
        refs = re.findall(rf'path="res://{re.escape(CAMP)}" id="([^"]+)"', ground)
        require(len(refs) == int(bool(expected)), f"Camp resource count: {key}")
        for name, node in camps:
            require(f'script = ExtResource("{refs[0]}")' in node, f"Missing camp script: {key} Camp{name}")
            require(("starts_lit = false" in node) == (key == "i"), f"Wrong weather at {key} Camp{name}")
        skins = {Path(f).stem for f in files if f.startswith(folder + key + "_stone") and f.endswith(".tscn")}
        require(ids and len(ids) == len(skins) and set(ids) == skins, f"Stones in {key}: {ids} vs {skins}")
        counts[key] = len(ids)
    require("art/d/d_pine1.tscn" in files, "Missing art/d/d_pine1.tscn")
    for i in range(0, len(FIELDS), 3):
        require(sum(counts[k] for k in FIELDS[i:i+3]) == 4, f"Wrong stone count in stage {1+i//3}")
    return {"gates": sorted(gates), "mist": ["c"], "arches": sorted(arches), "suspension": sorted(suspension),
            "pavilions": sorted(sites), "stones": counts, "forks": forks_by_map, "camps": camps_by_map,
            "piles": piles_by_map, "building_files": graph(root, files, isolated, bare)}


def negative_cases(files, sites):
    for parent, visual in (("src/map_data.gd", "src/view/atlas.gd"),
                           ("src/geo/ground.gd", "art/shared/ground.gd"),
                           ("pieces/a/a_cave.tscn", "seokdeung/lantern.glb")):
        try:
            physical_files({parent: {"helper.gd"}, "helper.gd": {visual}})
        except ValueError as exc:
            if visual not in str(exc):
                raise
            print("rejected", parent, exc)
        else:
            raise AssertionError(f"Accepted indirect dependency from {parent} on {visual}")
    for key, model, field, invalid in (
        ("f", "gwan", "model = ", "old_model = "),
        ("o", "summit", "model = ", "; model = "),
        ("c", "ilju", '[node name="Tower"', '; [node name="Tower"'),
    ):
        unbound = (ROOT / f"art/{key}/BOSS.tscn").read_text().replace(field, invalid)
        try:
            gate_model(key, f"gwan/{model}.glb", unbound)
        except ValueError as exc:
            require(str(exc) == ("Ilju instance missing" if key == "c" else f"Unbound gate model: {key}"), str(exc))
            print("rejected", exc)
        else:
            raise AssertionError(f"Accepted unbound gate: {key}")
    for missing in ("src/journey.gd", "gwan/gwan.glb", "art/shared/ground_wash.gd", "src/map_data.gd", "maps/o.tscn", "art/g/contact.res", "art/shared/groves/a.json",
                    "src/view/surface.gd", "grotto/bank_rocks.tres", "grotto/mountainside.gd",
                    "pieces/a/a_l1.tscn", "art/a/a_l1.tscn", "pieces/l/l_gwan.tscn", "art/l/BOSS.tscn", "art/o/o_cave.tscn", "art/d/d_stone1.tscn",
                    "art/k/k_l1.tscn", "pieces/k/k_l1.tscn", "hongye/gureum_west.glb",
                    "art/k/k_l2.tscn", "pieces/k/k_l2.tscn", "hongye/gureum.glb",
                    *sorted(WAYMARKS), CAMP, PILE, "art/j/j_leaf1.tscn", "art/o/o_snow1.tscn", "art/o/ground.tscn",
                    "gwan/signboard.gd", "gwan/signboard.gdshaderinc", "art/shared/inscriptions.png",
                    "art/shared/inscriptions.png.import", "waymark/glyphs.png.import",
                    "pieces/c/c_posts.tscn", "art/c/c_posts.tscn", "gwan/ilju.glb", "gwan/posts.gd",
                    "pieces/o/o_gate.tscn", "art/o/o_gate.tscn", "art/o/BOSS.tscn", "gwan/summit.glb",
                    "art/c/BOSS.tscn", "art/c/pass_mist.gd", "art/c/pass_mist.gdshader",
                    "art/d/d_pine1.tscn", "pieces/e/e_cave.tscn", "art/shared/hydro/d_water.res",
                    f"pieces/{sites[0]}/annex.tscn", f"art/{sites[0]}/annex.tscn", "jeongja/paint.gd", "seokdeung/lantern.glb"):
        try:
            audit(ROOT, set(files) - {missing})
        except ValueError as exc:
            if missing not in str(exc) and not str(exc).startswith(("Sites and ", "Gate skins:", "Arch bridges:", "Stones in ")):
                raise AssertionError(f"Unrelated failure for {missing}") from exc
            print("rejected", missing, exc)
        else:
            raise AssertionError(f"Accepted missing {missing}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--negative", action="store_true", help="Also test incomplete inventories")
    parser.add_argument("--isolated", action="store_true", help="Load physics without any visuals in Godot")
    parser.add_argument("--bare", type=Path, help="Copy a physics test project with inert art slots to a new folder")
    args = parser.parse_args()
    files = inventory()
    report = audit(ROOT, files, args.isolated, args.bare)
    print(json.dumps(report, ensure_ascii=False))
    if args.negative:
        negative_cases(files, report["pavilions"])
