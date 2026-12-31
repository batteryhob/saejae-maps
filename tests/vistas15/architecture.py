"""Audit asset ownership and literal building references before editor import."""
import argparse
import json
from pathlib import Path
import re
from inventory import BUILDINGS, inventory, require

ROOT = Path(__file__).resolve().parents[2]
FIELDS = "abcdefghijklmno"
TEXT = (".gd", ".tscn", ".tres", ".gdshader")
REF = re.compile(r"""["']((?:res://)?[\w./-]+\.(?:gd|tscn|tres|gdshader|glb|png|json))["']""")


def graph(root, files):
    buildings = {f for f in files if f.split("/")[0] in BUILDINGS and not f.endswith(".import")}
    pending = [f for f in files if f not in buildings and f.endswith(TEXT)]
    reached = set()
    while pending:
        parent = pending.pop()
        if not parent.endswith(TEXT):
            continue
        for line in (root / parent).read_text().splitlines():
            if line.lstrip().startswith(("#", ";")):
                continue
            for ref in REF.findall(line):
                link = ref.removeprefix("res://") if ref.startswith("res://") else str(Path(parent).parent / ref)
                if link.split("/")[0] not in BUILDINGS:
                    continue
                require(link in buildings, f"Missing building reference: {parent} -> {link}")
                if link not in reached:
                    pending.append(link)
                    reached.add(link)
    require(not buildings - reached, f"Unreferenced building files: {sorted(buildings-reached)}")
    return len(reached)


def audit(root, files):
    def fields(pattern):
        return {key for key in FIELDS if pattern.replace("?", key) in files}

    sites = json.loads((root / "jeongja/sites.json").read_text())
    for pattern in ("art/?/annex.tscn", "pieces/?/annex.tscn"):
        require(fields(pattern) == set(sites), f"Sites and {pattern} disagree")
    require(set(sites) == set("bdefghijklm"), f"Unexpected pavilion locations: {sorted(sites)}")
    for key in sites:
        path = f"pieces/{key}/annex.tscn"
        require(f'key = "{key}"' in (root / path).read_text(), f"Wrong site: {path}")
    gates = fields("art/?/BOSS.tscn")
    require(gates == set("fil"), f"Gate skins: {sorted(gates)}")
    arches = {key for key in FIELDS if f"art/{key}/{key}_l1.tscn" in files}
    require(arches == set("abf"), f"Arch bridges: {sorted(arches)}")
    require("pieces/a/a_l1.tscn" in files, "Missing A arch collision")
    gate_walls = {"f": "f_gate", "i": "i_gate", "l": "l_gwan"}
    for key, name in gate_walls.items():
        for group in ("art", "pieces"):
            path = f"{group}/{key}/{name}.tscn"
            require(path in files, f"Missing gate wall: {path}")
    counts = {}
    for key in FIELDS:
        folder = f"art/{key}/"
        for suffix in ("cave", "plinth", "prayer"):
            path = f"{folder}{key}_{suffix}.tscn"
            require(path in files, f"Missing attachment: {path}")
        ground = (root / folder / "ground.tscn").read_text()
        require(ground.count("res://seonghwang/shrines.gd") == 1, f"Shrine mount: {key}")
        source = (root / f"maps/{key}_data.gd").read_text()
        ids = re.findall(r'"id"\s*:\s*"([^"]+)"[^{}]*?"kind"\s*:\s*"stone"', source)
        skins = {Path(f).stem for f in files if f.startswith(folder + key + "_stone") and f.endswith(".tscn")}
        require(ids and len(ids) == len(skins) and set(ids) == skins, f"Stones in {key}: {ids} vs {skins}")
        counts[key] = len(ids)
    for i in range(0, len(FIELDS), 3):
        require(sum(counts[k] for k in FIELDS[i:i+3]) == 4, f"Wrong stone count in stage {1+i//3}")
    return {"gates": sorted(gates), "arches": sorted(arches), "pavilions": sorted(sites), "stones": counts,
            "building_files": graph(root, files)}


def negative_cases(files, sites):
    for missing in ("pieces/a/a_l1.tscn", "art/a/a_l1.tscn", "pieces/l/l_gwan.tscn", "art/l/BOSS.tscn", "art/o/o_cave.tscn", "art/d/d_stone1.tscn",
                    f"pieces/{sites[0]}/annex.tscn", f"art/{sites[0]}/annex.tscn", "jeongja/paint.gd", "seokdeung/lantern.glb"):
        try:
            audit(ROOT, set(files) - {missing})
        except ValueError as exc:
            print("rejected", missing, exc)
        else:
            raise AssertionError(f"Accepted missing {missing}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--negative", action="store_true", help="Also test incomplete inventories")
    args = parser.parse_args()
    files = inventory()
    report = audit(ROOT, files)
    print(json.dumps(report, ensure_ascii=False))
    if args.negative:
        negative_cases(files, report["pavilions"])
