"""Build disposable Godot projects and a review-only art/ delta. Never write into a source map."""
import argparse
import ast
import re
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

import art_regression
import lookdev
import meadow_lod
import placement
import siting
from lookdev import chae

TOOLS = Path(__file__).resolve().parent
LAB = TOOLS.parent
KIT = LAB / "d-kit"
RUNTIME = LAB / "runtime"
MAPS = {"a": "thaw", "b": "thaw", "c": "thaw", "d": "spring", "e": "spring", "f": "spring"}
SURVEYS = {"foundation": (), "painted": ("d",), "study": tuple(MAPS)}
ASSETS = ("project.godot", "main.tscn", "maps", "src", "fonts", "pieces")
# Only the adapter calls private Blockout methods. Review the contract when this changes.
LOADER_HASH = "1c44a818ae273c75773ab54bb6710becb3d91994009ab98ea961cf1250afa355"
SHARED = {"plants/": "art/shared/plants/"}
for item in (KIT / "patch" / "src").glob("*.gdshader*"):
    SHARED["src/" + item.name] = "art/shared/shaders/" + item.name
for item in (KIT / "patch" / "art").iterdir():
    if item.is_file():
        SHARED["art/" + item.name] = "art/shared/" + item.name


def files(folder):
    return sorted(p for p in folder.rglob("*") if p.is_file())


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inventory(root):
    return {f.relative_to(root).as_posix(): digest(f) for f in files(root)}


def verify(root, manifest):
    for line in manifest.read_text(encoding="utf-8").splitlines():
        sha, name = line.split("  ", 1)
        if not (root / name).is_file() or digest(root / name) != sha:
            raise ValueError(f"{name} has changed. Recheck the layout before use.")


def game_copy(source, dest):
    dest.mkdir()
    for name in ASSETS:
        entry = source / name
        if entry.is_dir():
            shutil.copytree(entry, dest / name, ignore=shutil.ignore_patterns(".godot", "__pycache__", ".git"))
        elif entry.is_file():
            shutil.copyfile(entry, dest / name)
        elif name != "pieces":
            raise ValueError(f"Missing game asset {name}")


def review_env(home, **extra):
    """Keep the same spring layout and lighting in every probe, including headless checks."""
    return dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / "data"),
                XDG_CACHE_HOME=str(home / "cache"), XDG_CONFIG_HOME=str(home / "config"),
                D_STYLE="light", D_SEASON="spring", D_BRUSH="raw", D_MUK="all",
                D_ECO="on", D_RANGES="on", D_SHELTER="on", **extra)


def godot(project, home, *args):
    cmd = ["godot", "--headless", "--path", str(project), *map(str, args)]
    run = subprocess.run(cmd, env=review_env(home), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, check=False, timeout=600)
    if run.returncode or "ERROR:" in run.stdout:
        raise RuntimeError(run.stdout[-5000:])
    return run.stdout


def shared_path(path):
    for before, after in SHARED.items():
        if path == before or (before.endswith("/") and path.startswith(before)):
            return after + path[len(before):]
    return path


def relocate_text(text):
    for before, after in SHARED.items():
        text = text.replace("res://" + before, "res://" + after)
    return text


def build_d(source, delta, work):
    # Load the old materials and their relocated copies side by side only in a scratch project.
    old = work / "legacy"
    game_copy(source, old)
    shutil.copytree(KIT / "patch", old, dirs_exist_ok=True)
    jobs = []
    for path in files(KIT / "patch"):
        key = path.relative_to(KIT / "patch").as_posix()
        # Leave player, HUD and interactive pieces under game ownership.
        if path.suffix == ".tscn" and key != "art/d/d_pine1.tscn":
            continue
        if key.startswith("art/d/passer/") or key in {
            "art/d/site/early.json", "art/d/site/early_habitat.res", "art/d/site/early_wash.res",
            "art/d/trail/old_tree.gd", "art/d/fall/cascade.gd",
            "art/d/view/map.gdshader", "art/d/trail/wayside.gd",
            "art/d/trail/markers.gd", "art/d/trail/tumbler.gd"
        }:
            continue
        new_key = shared_path(key)
        dest = delta / new_key
        dest.parent.mkdir(parents=True, exist_ok=True)
        if key == "art/d/field.gd":
            shutil.copyfile(RUNTIME / "field.gd", dest)
        elif path.suffix in {".gd", ".gdshader", ".gdshaderinc", ".tres", ".import"}:
            text = relocate_text(path.read_text(encoding="utf-8"))
            if key.endswith(".import"):
                # Godot derives import cache names from the full res:// path.
                def cache_name(k):
                    return hashlib.md5(("res://" + k[:-7]).encode(), usedforsecurity=False).hexdigest()
                text = text.replace(cache_name(key), cache_name(new_key))
            dest.write_text(text, encoding="utf-8")
        elif path.suffix == ".tscn":
            # The pine slot now owns only its original three tree meshes.
            text = relocate_text(path.read_text(encoding="utf-8")).replace("load_steps=3", "load_steps=2")
            lines = [line for line in text.splitlines() if "2_script" not in line]
            dest.write_text("\n".join(lines)+"\n", encoding="utf-8")
        else:
            shutil.copyfile(path, dest)
            if path.suffix == ".res":
                jobs.append((key, new_key))

    temp_shared = old / "art/shared"
    shutil.copytree(delta / "art/shared", temp_shared)
    # Avoid duplicate texture IDs while importing both versions. Final assets keep import options.
    for sidecar in [*temp_shared.rglob("*.import"), *temp_shared.rglob("*.uid")]:
        sidecar.unlink()
    job_file = work / "jobs.tsv"
    job_file.write_text("".join(a+"\t"+b+"\n" for a,b in jobs), encoding="utf-8")
    godot(old, work, "--import")
    result = godot(old, work, "--script", TOOLS / "remap_meshes.gd", "--", job_file)
    if "REBOUND " not in result or "REBOUND 0\n" in result:
        raise RuntimeError(result)
    for key, new_key in jobs:
        shutil.copyfile(old / new_key, delta / new_key)


def build_surface(delta, study):
    """Reuse the kit's colour math without the old camera shader or duplicate uniforms."""
    shared = delta / "art/shared/season"
    shared.mkdir()
    shutil.copytree(RUNTIME / "hydro", shared.parent / "hydro")
    for script in ("clearance.gd", "root_fit.gd", "stream_grid.gd", "siting.gd"):
        shutil.copyfile(RUNTIME / script, shared.parent / script)
    # Keep pendulous tips clear of the root plane. Only the free ends
    # shorten. The branch sockets and all other tree families are untouched.
    grove = delta / "art/d/mountain/grove.gdshader"
    text = grove.read_text(encoding="utf-8")
    mark = "tree_envelope(VERTEX,INSTANCE_CUSTOM.a);"
    if text.count(mark) != 1:
        raise ValueError("Recheck willow tip heights")
    grove.write_text(text.replace(mark, mark +
        "\n    if(family==2)VERTEX.y+=.90*(1.-smoothstep(0.,2.4,VERTEX.y));"), encoding="utf-8")
    shutil.copyfile(RUNTIME / "mineral.gdshaderinc", shared / "mineral.gdshaderinc")
    if study:
        shutil.copytree(RUNTIME / "season", shared, dirs_exist_ok=True)
    view = delta / "art/d/view"
    dye = (view / "chroma.gdshaderinc").read_text(encoding="utf-8")
    # jun.gdshaderinc supplies the shared muk and sumuk controls.
    (shared / "dye.gdshaderinc").write_text(
        "\n".join(line for line in dye.splitlines() if not line.startswith("uniform "))+"\n",
        encoding="utf-8")
    light = delta / "art/d/looks/light"
    shutil.copyfile(RUNTIME / "meadow.gdshaderinc", light / "meadow.gdshaderinc")
    meadow_lod.install(delta / "art")
    file = light / "pigment.gdshader"
    text = file.read_text(encoding="utf-8")
    at = '    col=yeoul_wet('
    if text.count(at) != 1 or text.count('void fragment()') != 1:
        raise ValueError("Recheck D pigment layer order")
    text = text.replace("void fragment()", '#include "res://art/shared/season/mineral.gdshaderinc"\nvoid fragment()')
    text = text.replace(at,
        '    col=mineral_wash(col,wash,stroke,tooth,1.-lawn,max(wet,track),d);\n' + at)
    file.write_text(text, encoding="utf-8")


def ground_scene(season, painted, study=False):
    scene = """[gd_scene format=3]

[ext_resource type="Script" path="res://art/shared/ground.gd" id="1_base"]
"""
    if painted:
        scene += '[ext_resource type="Script" path="res://art/d/field.gd" id="2_d"]\n'
    elif study:
        scene += '[ext_resource type="Script" path="res://art/shared/season/grove.gd" id="3_season"]\n'
    scene += f"""
[node name="GroundArt" type="Node3D"]
script = ExtResource("1_base")
metadata/saejae_season = "{season}"
"""
    if painted:
        scene += """
[node name="Dressing" type="Node3D" parent="."]
script = ExtResource("2_d")
"""
    elif study:
        scene += """
[node name="SeasonStudy" type="Node3D" parent="."]
script = ExtResource("3_season")
"""
    return scene


def check_nature(art):
    """Catch the optional archive decorations even when hidden from the camera."""
    forbidden = {
        "d/trail/old_tree.gd", "d/trail/wayside.gd", "d/trail/tumbler.gd", "d/trail/markers.gd",
        "d/fall/cascade.gd", "d/site/early.json", "d/site/early_wash.res", "d/site/early_habitat.res",
    }
    for path in files(art):
        rel = path.relative_to(art).as_posix()
        if rel in forbidden or rel.startswith("d/passer/"):
            raise ValueError(f"Unwanted archive file in nature overlay: {rel}")
        if path.suffix not in (".gd", ".gdshader", ".gdshaderinc", ".tscn"):
            continue
        text = path.read_text(encoding="utf-8")
        for marker in ("Sanang", "old_tree.gd", "training_ground(", "func rope(", "func medallion(",
                       "# Dry stack", "D_CORD"):
            if marker in text:
                raise ValueError(f"Unwanted decoration {marker} in {rel}")


def check_registry(source):
    """Reject an unregistered handoff even if all old hashes still match."""
    text = (source / "src/journey.gd").read_text(encoding="utf-8")
    match = re.search(r"^const STAGES\s*:?=\s*(\{[^}]*\})", text, re.MULTILINE)
    if not match:
        raise ValueError("Review Journey.STAGES format before building")
    stages = ast.literal_eval(match.group(1))
    journey = [m for maps in stages.values() for m in maps]
    scenes = {p.stem for p in (source / "maps").glob("*.tscn")}
    data = {p.name.removesuffix("_data.gd") for p in (source / "maps").glob("*_data.gd")}
    for label, maps in stages.items():
        seasons = {MAPS.get(name) for name in maps}
        if label in (1, 2) and seasons != {1: {"thaw"}, 2: {"spring"}}[label]:
            raise ValueError(f"Unregistered map or unexpected seasons for stage {label}")
    if journey != list(MAPS) or data != scenes or data != set(MAPS) or tuple(journey) != SURVEYS["study"]:
        raise ValueError(f"Unregistered map or changed order. Review seasons and coverage: {stages}, {scenes}, {data}")
    if set(placement.EXPECTED_FLORA) != data:
        raise ValueError("Incomplete map coverage for undergrowth")


def build(source, out, mode, look="selected"):
    if out.exists() or out.is_relative_to(source) or out.is_relative_to(LAB.parent):
        raise ValueError("Choose a new output directory outside both projects")
    if (source / "art").exists():
        raise ValueError("Use a clean base without prior art")
    for item in ASSETS:
        root = source / item
        if root.is_symlink() or any(p.is_symlink() for p in root.rglob("*")):
            raise ValueError(f"Symlink under {root}")
    if digest(source / "src/view/blockout.gd") != LOADER_HASH:
        raise ValueError("Review updated Blockout loader before installing ground Skin")
    check_registry(source)
    for m in MAPS:
        if f"res://maps/{m}_data.gd" not in (source / f"maps/{m}.tscn").read_text(encoding="utf-8"):
            raise ValueError(f"Review map connection {m}")
    surveys = SURVEYS[mode]
    if surveys:
        verify(KIT / "patch", KIT / "patch.sha256")
        # The 49 handoff files include the public Land API, water and all six maps.
        verify(source, RUNTIME / "study.sha256")
        if (source / "pieces").exists():
            raise ValueError("Recheck placements before using custom collision")
    out.mkdir(parents=True)
    delta = out / "overlay"
    (delta / "art/shared").mkdir(parents=True)
    shutil.copyfile(RUNTIME / "ground.gd", delta / "art/shared/ground.gd")
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        if surveys:
            build_d(source, delta, Path(tmp))
            build_surface(delta, mode == "study")
            if look in ("classic", "selected"):
                lookdev.install(delta / "art")
        for m, season in MAPS.items():
            dest = delta / "art" / m / "ground.tscn"
            dest.parent.mkdir(exist_ok=True)
            scene = ground_scene(season, painted=m in surveys and m == "d", study=m in surveys and m != "d")
            dest.write_text(scene, encoding="utf-8")
        for m in surveys:
            (delta / "art" / m / "clearance.json").write_text(placement.EMPTY)
        raw, project = out / "raw", out / "project"
        game_copy(source, raw)
        shutil.copytree(raw, project)
        shutil.copytree(delta / "art", project / "art")
        godot(project, Path(tmp), "--import")
        if surveys:
            import d_update
            d_update.bake(project, delta, Path(tmp), godot)
            check_nature(delta / "art")
            for name in surveys:
                if name != "d":
                    siting.bake(project, delta, Path(tmp), godot, name)
            report = placement.bake(project, delta, Path(tmp), godot, surveys)
            for m in surveys:
                art_regression.save(m, Path(tmp) / (m + ".bin"), out / "tree-audit" / (m + ".json"))
            (out / "placement.json").write_text(json.dumps(report, indent=2)+"\n")
            if look == "selected":
                chae.masks(project, delta / "art", Path(tmp), surveys, godot)
                chae.install(delta / "art")
                shutil.copytree(delta / "art", project / "art", dirs_exist_ok=True)
    info = {"mode": mode, "seasons": MAPS, "baseline": inventory(raw), "added": inventory(delta)}
    if surveys:
        info["treeAuditSha256"] = {m: digest(out / "tree-audit" / (m + ".json")) for m in surveys}
        info["placementSha256"] = digest(out / "placement.json")
    (out / "manifest.json").write_text(json.dumps(info, indent=2)+"\n", encoding="utf-8")
    if surveys:
        art_regression.validate(out)
    print(f"{mode}: {len(info['added'])} files in {delta}, playable copy in {project}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("base", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--mode", choices=SURVEYS, default="foundation")
    cli.add_argument("--look", choices=["selected", "classic", "previous"], default="selected",
                     help="Shader selection for painted and study copies only")
    args = cli.parse_args()
    build(args.base.resolve(strict=True), args.output.resolve(), args.mode, args.look)
