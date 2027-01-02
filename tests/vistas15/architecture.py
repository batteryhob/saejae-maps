"""Check scene slots, static dependencies and asset ownership before Godot import."""
import argparse
import json
from pathlib import Path
import posixpath
import re
import shutil
import subprocess
import tempfile
from unittest import mock
from inventory import BUILDINGS, RUNTIME, inventory, require

ROOT = Path(__file__).resolve().parents[2]
FIELDS = "abcdefghijklmno"
WAYMARKS = {f"waymark/{name}" for name in ("guide.glb", "jangseung.glb", "glyphs.png", "forks.json", "timber.gd", "forks.gd")}
CAMP = "art/shared/campfire/campfire.gd"
PILE = "art/shared/piles/pile.gd"
PILE_COUNTS = {"j": 4, "k": 5, "l": 4, "m": 5, "n": 6, "o": 6}
GROVE, FIELD, TURN = "art/shared/season/grove.gd", "art/d/field.gd", "art/shared/season/turn.gd"
TEXT = ("project.godot", ".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc")
REF = re.compile(r"""["'](?:\*(?=res://))?((?:res://)?[\w./-]+\.(?:gd|res|tscn|tres|gdshader|gdshaderinc|glb|ttf|jpg|png|json))["']""")


def code(path):
    """A text resource without its comment lines."""
    return "\n".join(line for line in path.read_text().splitlines()
                     if not line.lstrip().startswith(("#", ";")) or line.lstrip().startswith("#include"))


def resource(path):
    """A project path as Godot reads it, with .. resolved."""
    return posixpath.normpath("/" + path)[1:]


def references(name, text):
    """Literal resource paths only. Map slots and names joined at run time are checked separately."""
    for line in text.splitlines():
        for ref in REF.findall(line):
            if ref.startswith("res://"):
                yield resource(ref.removeprefix("res://"))
            # A node name holds no dot, so a quoted ../ path with an extension is a file and never a NodePath.
            elif (name.endswith((".tscn", ".tres")) or "load(" in line or ref.startswith("../")
                  or line.lstrip().startswith(("extends ", "#include"))):
                yield resource(f"{Path(name).parent}/{ref}")


def words(texts, name, constant):
    """The strings of one constant array in a script."""
    found = re.search(rf"^const {constant}\b[^=\n]*=\s*\[([^\]]*)\]", texts[name], re.M)
    require(found, f"Cannot read {constant} in {name}")
    return re.findall(r'"([^"]+)"', found[1])


def mesh(texts, script, key):
    """Where resource() in field.gd or _mesh() in grove.gd looks for a mesh. Only D's knows reeds, stream stones and tors."""
    kind = key.split("_")[0]
    stones = words(texts, script, "STONES" if script == FIELD else "STONE")
    folders = ("birch", "reed") if script == FIELD else ("birch",)
    home = "d/stone" if kind in stones else f"d/{kind}" if kind in folders else "shared/plants"
    return f"art/{home}/{key}.res"


def planted(root, texts):
    """(script, mesh) for every plant and stone that the planting tables name."""
    def table(name):
        return json.loads((root / name).read_text())

    found = set()
    looks = table("art/shared/shrubs/looks.json")
    for key in FIELDS:
        script = FIELD if key == "d" else GROVE
        if key == "d":  # "deciduous" blooms as cherry, and silhouettes.json can give a tree another form
            stones = words(texts, FIELD, "STONES")
            forms = {(x, z): form for x, z, form, *_ in table("art/d/site/silhouettes.json")}
            rows = [row for cell in table("art/d/site/ledger.json").values() for row in cell]
            meshes = {f"{kind}_{int(form)}" for kind, *_, form in rows if kind in stones}
            trees = {("cherry" if kind == "deciduous" else kind, int(forms.get((x, z), form)))
                     for kind, x, z, *_, form in rows if kind not in stones}
        else:
            siting = table(f"art/{key}/siting.json")
            stamp = siting.get("version"), siting.get("map")
            require(stamp == (2, key), f"grove.gd plants nothing from art/{key}/siting.json: {stamp}")
            meshes = {row[0] for row in siting["stones"]} - {"berry"}  # preloaded
            trees = {tuple(row[0].split("_")[::2]) for row in siting["trees"]}
        # A tree streams in three tiers, whichever one its row names.
        meshes |= {f"{kind}_{tier}_{form}" for kind, form in trees for tier in range(3)}
        meshes |= {row[0] for row in table(f"art/shared/edge/{key}.json")["herbs"]}
        found |= {(script, mesh(texts, script, name)) for name in meshes}

        here = looks["maps"][key]
        season = looks["seasons"][here["season"]]
        burnt = {"tan"} & season.keys()  # fire can put this look on any shrub
        for kind, form in {(row[0], int(row[1])) for row in table(f"art/shared/shrubs/plant/{key}.json")["rows"]}:
            for name in {kind} | burnt:
                look = {**looks["kinds"][name], **season.get(name, {}), **here.get("kinds", {}).get(name, {})}
                found |= {("art/shared/shrubs/thicket.gd",
                           f"art/shared/shrubs/mesh/{name}_{look.get('dress', 'leaf')}_{tier}_{form}.res")
                          for tier in range(3)}
    return found


def joined(root, texts, deps):
    """(script, file) for names put together at run time, read from the tables, constants and folders the game uses."""
    # A map without its plan opens as dry land, with no error. D shows the mesh baked from its plan.
    # M's brooks are frozen floor and have none.
    wet = {key for key in FIELDS if re.search(r'"kind"\s*:\s*"stream"', texts[f"maps/{key}_data.gd"])}
    wet -= set(words(texts, GROVE, "WINTER"))
    painted = {"d", *words(texts, GROVE, "RIVERS")}
    require(wet == painted, f"Streams in {sorted(wet)}, rivers painted in {sorted(painted)}")
    found = {("src/geo/water.gd", f"maps/{key}_water.gd") for key in wet}
    # A map without its baked ground still opens, but works it out again and takes seconds longer.
    found |= {("src/geo/baked.gd", f"maps/{key}_ground.res") for key in FIELDS}

    # Each season copies the day shaders and writes #include "%sNAME" into them for its own folder.
    seasons = [name for name in deps if name.endswith(".gd") and TURN in deps[name]]
    shared, *own = (re.findall(r'#include "%s([\w.]+)"', texts[name]) for name in (TURN, *seasons))
    require(seasons and shared, f"Cannot read the season includes of {TURN}")
    for name, parts in zip(seasons, own):
        home = Path(name).parent.as_posix()
        require(f'"res://{home}/"' in texts[name], f"Season folder is not its own: {name}")
        found |= {(name, f"{home}/{part}") for part in shared + parts}
    # Under snow, grass and pines change to the shader of the same name in art/d/snow.
    found |= {(GROVE, "art/d/snow/" + Path(link).name) for paint in ("blade", "pine")
              for link in deps.get(f"art/shared/plants/{paint}.tres", ()) if link.endswith(".gdshader")}
    found |= {(FIELD, f"art/{paint}.tres") for paint in words(texts, FIELD, "SPRING") + words(texts, FIELD, "PAINTS")}
    found.add((GROVE, "art/shared/plants/ginkgo.tres"))  # named only inside the compressed gold_* meshes

    # Meadows name their plants in code: tier 0 by the walker, 1 around, 2 far off in D except reeds and creepers.
    near = {"reed", *words(texts, FIELD, "CREEPERS")}
    for script, folder, tiers in ((GROVE, "art/shared/season/", 2), (FIELD, "art/d/", 3)):
        text = "".join(texts[name] for name in texts if name.startswith(folder) and name.endswith(".gd"))
        for kind in words(texts, "art/shared/footprint.gd", "FLOOR_PLANTS"):
            if f'"{kind}"' in text and kind != "berry":  # preloaded
                found |= {(script, mesh(texts, script, f"{kind}_{tier}_{form}")) for form in range(3)
                          for tier in range(2 if kind in near else tiers)}
    return found | planted(root, texts)


def heads(text):
    """The fixed start of every path finished at run time: "res://maps/%s.tscn" gives maps/."""
    for path in re.findall(r"""["']res://([^"'\n]*)["']""", text):
        if not REF.fullmatch(f'"{path}"'):
            yield re.split("[%{]", resource(path))[0]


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


def physical_reach(physical, files, texts):
    """A joined name can reach every file under its fixed start, and /root finds an autoload by name."""
    allowed = physical | {f"maps/{key}.tscn" for key in FIELDS}  # travel opens these composition roots by ID
    autoloads = dict(re.findall(r'^(\w+)="\*?res://([^"]+)"', texts["project.godot"], re.M))
    for name in sorted(physical & texts.keys()):
        named = [autoloads[key] for key in re.findall(r"/root/(\w+)", texts[name]) if key in autoloads]
        for start in (*heads(texts[name]), *named):
            stray = [f for f in files if f.startswith(start) and f not in allowed]
            require(not stray, f"Physics can reach visuals: {name} -> res://{start} ({len(stray)} files)")


def graph(root, files, isolated, bare):
    texts = {name: code(root / name) for name in files if name.endswith(TEXT)}
    deps = {name: set(references(name, text)) for name, text in texts.items()}
    for parent, links in deps.items():
        for link in links:
            require(link in files, f"Missing resource: {parent} -> {link}")
        for start in heads(texts[parent]):
            require(not start or start.split("/")[0] in RUNTIME, f"Outside the game: {parent} -> res://{start}")
    for parent, link in joined(root, texts, deps):
        require(link in files, f"Missing resource: {parent} -> {link}")
        deps[parent].add(link)
    for name in texts:
        if name.startswith("pieces/") and name.endswith(".tscn"):
            piece_settings(name, texts)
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
    physical_reach(physical, files, texts)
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


def piece_settings(name, texts):
    """map_root opens pieces/<map>/<id>.tscn by name, so a piece must build from that map and, if it hangs, that link."""
    path, scene = Path(name), texts[name]
    resources = dict(re.findall(r'path="res://([^"]+)" id="([^"]+)"', scene))
    source = resources.get(f"maps/{path.parent.name}_data.gd")
    exports = "".join(texts[ref] for ref in resources if ref.endswith(".gd"))
    for field, value in (("map_source", f'ExtResource("{source}")'), ("link_id", f'"{path.stem}"')):
        require(f"@export var {field}" not in exports or f"\n{field} = {value}" in scene, f"Wrong {field}: {name}")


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
    # Without its settings Godot imports a picture afresh, and paper, leaves and letters lose their mipmaps.
    for texture in files:
        if texture.endswith((".png", ".jpg")):
            require(texture + ".import" in files, f"Missing texture settings: {texture}.import")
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
    # The current game with one text altered, or one line added where there is nothing to replace. No reason means valid.
    read_text = Path.read_text
    for name, old, new, reason in (
        ("src/geo/ground.gd", "", 'load("res://art/%s/ground.tscn" % map)', "Physics can reach visuals: src/geo/ground.gd"),
        ("src/geo/ground.gd", "", 'load("res://src/geo/../view/%s.gd" % panel)', "Physics can reach visuals: src/geo/ground.gd"),
        ("src/geo/ground.gd", "", 'preload("../view/atlas.gd")', "Physics depends on visuals: ['src/view/atlas.gd']"),
        ("src/geo/ground.gd", "", 'preload("../props/prop.gd")  # unlike ../view/atlas.gd', None),
        ("src/geo/ground.gd", "", 'get_node(^"../Skin")', None),
        ("src/journey.gd", "", 'load("res://src/" + screen)', "Physics can reach visuals: src/journey.gd"),
        ("jeongja/body.gd", "", 'load("res://" + path)', "Physics can reach visuals: jeongja/body.gd"),
        ("src/props/prop.gd", "", 'get_node(^"/root/Veil")', "Physics can reach visuals: src/props/prop.gd"),
        ("art/shared/edge/a.json", '"grass_1_2"', '"reed_1_2"', "art/shared/plants/reed_1_2.res"),
        ("art/a/siting.json", '"slab_0"', '"tor_0"', "art/shared/plants/tor_0.res"),
        ("art/i/siting.json", '"version":2', '"version":1', "art/i/siting.json"),
        ("art/i/siting.json", '"map":"i"', '"map":"h"', "art/i/siting.json"),
        ("pieces/g/g_cave.tscn", "maps/g_data.gd", "maps/h_data.gd", "Wrong map_source: pieces/g/g_cave.tscn"),
        ("pieces/k/k_l1.tscn", '"k_l1"', '"k_l2"', "Wrong link_id: pieces/k/k_l1.tscn"),
    ):
        def altered(path):
            text = read_text(path)
            if path != ROOT / name:
                return text
            require(old in text, f"Nothing to alter in {name}: {old}")
            return text.replace(old, new) if old else f"{text}\n{new}\n"

        with mock.patch.object(Path, "read_text", altered):
            try:
                audit(ROOT, files)
            except ValueError as exc:
                if not reason or reason not in str(exc):
                    raise AssertionError(f"Unrelated failure for {new} in {name}") from exc
                print("rejected", name, exc)
            else:
                if reason:
                    raise AssertionError(f"Accepted {new} in {name}")
                print("accepted", name, new)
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
                    f"pieces/{sites[0]}/annex.tscn", f"art/{sites[0]}/annex.tscn", "jeongja/paint.gd", "seokdeung/lantern.glb",
                    # Names joined at run time
                    *(f"maps/{key}_water.gd" for key in "adfghij"),
                    *(f"maps/{key}_ground.res" for key in FIELDS),
                    *(f"art/shared/season/{part}.gdshaderinc" for part in (
                        "bloom/light", "dusk/swap", "firstlight/light", "frost/storm", "monsoon/swap")),
                    "art/d/snow/herbs.gdshader", "art/d/snow/leaves.gdshader", "art/shared/hanji.png.import",
                    "art/d/birch/birch_bark.tres", "art/shared/plants/blade.tres", "art/shared/plants/ginkgo.tres",
                    "art/shared/plants/pine_0_3.res", "art/shared/plants/zelkova_2_4.res",
                    "art/shared/plants/azalea_0_1.res", "art/shared/plants/fern_2_0.res",
                    "art/d/birch/birch_1_2.res", "art/d/reed/reed_1_0.res",
                    "art/d/stone/gravel_1.res", "art/d/stone/tor_2.res",
                    "art/shared/shrubs/mesh/ssari_snow_2_0.res", "art/shared/shrubs/mesh/tan_leaf_0_1.res"):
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
