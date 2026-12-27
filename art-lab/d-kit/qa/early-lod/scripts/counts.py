"""Reconstruct D's active tree batches and budget from inspected ArrayMeshes.

Aggregates every active MultiMesh before camera frustum/occlusion culling.
The surface count estimates submitted units only if every batch were drawn
once. It excludes shadows, depth passes, overdraw and postprocessing.
"""
import argparse
from collections import Counter, defaultdict
import csv
import hashlib
import json
from math import cos, dist, floor, hypot, sin
from pathlib import Path
from statistics import median

SEASONS = ("spring", "summer", "autumn", "winter")
FAMILIES = ("pine", "birch", "cherry", "oak", "maple", "gold")
RIM = {
    "spring": (("pine", 1), ("cherry", 1), ("cherry", 0)),
    "summer": (("pine", 2), ("oak", 2)),
    "autumn": (("pine", 1), ("maple", 1), ("gold", 2)),
    "winter": (("pine", 2), ("pine", 1), ("pine", 0)),
}


def dump(path, rows):
    with path.open("w", newline="", encoding="utf-8-sig") as file:
        out = csv.DictWriter(file, fieldnames=list(rows[0]))
        out.writeheader()
        out.writerows(rows)


def save(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def locate(name, lod, variant):
    if name == "rim":
        return "res://art/d/looks/maple_0_1.res"
    folder = "art/d/birch" if name == "birch" else "plants"
    return f"res://{folder}/{name}_{lod}_{variant}.res"


def season_species(row, season):
    species, x, z, _, _, variant = row
    tag = sin(.127*x + .067*z) + cos(.083*z - .038*x)
    if species == "deciduous":
        if season == "spring":
            return "cherry"
        if season == "summer":
            return "oak"
        if season == "winter":
            return "birch"
        return "maple" if tag < .48 else "gold"
    if species == "oak":
        if season == "winter":
            return "pine"
        if season == "autumn":
            if abs(x-37) < 4.5 and -341 < z < -337:
                return "oak"
            if tag > .37 or variant == 1:
                return "gold" if tag > .94 else "maple"
        if season == "spring" and tag > .78:
            return "cherry"
    return species


def assignments(ledger, season):
    return {
        tuple(map(int, key.split(","))): [
            (season_species(row, season), row[5]) for row in rows
            if row[0] in ("deciduous", "oak", "pine", "birch")]
        for key, rows in ledger.items()
    }


def active(catalog, season, actor):
    """Match field.gd, including separate rim and 5×5 distant batching."""
    px, pz = floor(actor[0]/10), floor(actor[2]/10)
    inventory = Counter()
    for (x, z), entries in catalog.items():
        if not entries:
            continue
        blockx, blockz = x // 5, z // 5
        parent = hypot(5*blockx + 2.5 - px, 5*blockz + 2.5 - pz)
        if parent <= 10.41:
            if abs(x-px) > 13 or abs(z-pz) > 13 or not (-24 <= x < 24 and -44 <= z < 30):
                continue
            d2 = (x-px)**2 + (z-pz)**2
            lod = 0 if d2 <= 2 else (1 if d2 <= 9 else 2)
            cell = ("local", x, z)
        elif parent < 39 and -5 <= blockx < 5 and -9 <= blockz < 6:
            lod = 2
            cell = ("distant", blockx, blockz)
        else:
            continue
        for species, variant in entries:
            inventory[(cell, species, lod, variant)] += 1
    if dist(actor, (4., 122., -150.)) < 86.:
        for name, variant in RIM[season]:
            inventory[(("rim",), "rim" if name == "maple" else name, 0, variant)] += 1
    return inventory


def read_logs(source):
    data = []
    for season in SEASONS:
        path = source/(season + ".log")
        lines = path.read_text().splitlines()
        views = [json.loads(line[5:]) for line in lines if line.startswith("VIEW ")]
        counts = [json.loads(line[7:]) for line in lines if line.startswith("CENSUS ")]
        assert views and len(views) == len(counts), path
        for view, count in zip(views, counts):
            assert view["row"][0] == count["id"], (view, count)
            player = list(map(float, view["player"][1:-1].split(",")))
            data.append({
                "season": season, "view": count["id"], "player": player,
                "active": {k: count["active"].get(k, 0) for k in FAMILIES},
            })
    return data


def aggregate(samples, ledger, meshes):
    by_scene = []
    details = []
    mismatch = []
    catalog = {season: assignments(ledger, season) for season in SEASONS}
    for sample in samples:
        season, view = sample["season"], sample["view"]
        instances = active(catalog[season], season, sample["player"])
        totals = Counter()
        variants = defaultdict(Counter)
        families = Counter()
        for (group, species, lod, variant), count in instances.items():
            shape = meshes[locate(species, lod, variant)]
            families["maple" if species == "rim" else species] += count
            row = variants[(species, lod)]
            row["instances"] += count
            row["v"+str(variant)] += count
            row["batches"] += 1
            row["surfaces"] += shape["surfaces"]
            row["triangles"] += count * shape["triangles"]
            row["wood_tris"] += count * shape["triangles0"]
            row["leaf_tris"] += count * shape["triangles1"]
            row["vertices"] += count * shape["vertices"]
            totals[f"count_{lod}"] += count
            totals[f"tris_{lod}"] += count * shape["triangles"]
        for family in FAMILIES:
            if families[family] != sample["active"][family]:
                mismatch.append([season, view, family, families[family], sample["active"][family]])
        for (species, lod), counts in sorted(variants.items()):
            totals.update(counts)
            keys = ("instances", "v0", "v1", "v2", "batches", "surfaces", "triangles",
                    "wood_tris", "leaf_tris", "vertices")
            details.append(dict(season=season, view=view, family=species, lod=lod,
                                **{k: counts[k] for k in keys}))
        keys = ("instances","batches","surfaces","triangles","vertices","wood_tris","leaf_tris",
                "count_0","tris_0","count_1","tris_1","count_2","tris_2")
        by_scene.append(dict(season=season,view=view,**{k:totals[k] for k in keys}))
    return by_scene, details, mismatch


def summarise(records, keys):
    result = {}
    for key in keys:
        values = [r[key] for r in records]
        result[key] = {"min":min(values),"median":median(values),"max":max(values)}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--logs", type=Path, help="directory with CENSUS and VIEW logs")
    parser.add_argument("--patch", type=Path, help="verify the separate patch against the assembled copy")
    args = parser.parse_args()
    base, out = args.project, args.out
    if args.logs:
        save(out/"samples.json", read_logs(args.logs))
    samples = json.loads((out/"samples.json").read_text())
    meshes = json.loads((out/"frames/frames.json").read_text())["inventory"]
    assert len(meshes) == 55
    field = base / "art/d/field.gd"
    ledger = base / "art/d/site/ledger.json"
    files = {path[6:]: model["sha256"] for path, model in meshes.items()}
    for path in ["art/d/field.gd", "art/d/site/ledger.json", "art/d/forest/crown.gdshaderinc",
                 "art/d/birch/birch.gdshader","art/d/birch/birch_bark.gdshader",
                 "art/d/snow/leaves.gdshader","art/d/snow/wood.gdshader",
                 "art/d/looks/light/leaves.gdshader","art/d/looks/light/wood.gdshader"]:
        files[path] = digest(base/path)
    for path, check in files.items():
        assert check == digest(base/path), path
        if args.patch:
            assert check == digest(args.patch/path), path
    save(out/"inputs.json",files)
    for model in ("range(-13,14)", "range(-5,5)", "range(-9,6)", "delta.length()>10.41",
                  "delta.length()<39.0", "dist<=2", "dist<=9", "TILE = 10"):
        assert model in field.read_text(), "Update assignment rules for " + model
    facts=[]
    for name in (*FAMILIES,"rim"):
        for lod in range(1 if name=="rim" else 3):
            for variant in ([1] if name=="rim" else range(3)):
                r=meshes[locate(name,lod,variant)]
                facts.append(dict(family=name,lod=lod,variant=variant,triangles=r["triangles"],
                                  wood_tris=r["triangles0"],leaf_tris=r["triangles1"],
                                  vertices=r["vertices"],surfaces=r["surfaces"]))
    dump(out/"models.csv", facts)
    scene, detail, mismatch=aggregate(samples, json.loads(ledger.read_text()), meshes)
    dump(out/"budget.csv", scene)
    dump(out/"batches.csv", detail)
    summary={"samples":len(scene),"count_mismatches":mismatch}
    for season in (*SEASONS,"all"):
        records=[r for r in scene if season=="all" or r["season"]==season]
        result=summarise(records,["instances","batches","surfaces","triangles","vertices",
                                  "count_0","tris_0","count_1","tris_1","count_2","tris_2"])
        result["peak"]=max(records,key=lambda r:r["triangles"])
        total=sum(r["triangles"] for r in records)
        result["far_fraction"]=round(sum(r["tris_2"] for r in records)/total,4)
        result["family_fraction"]={name:round(sum(r["triangles"] for r in detail
            if (season=="all" or season==r["season"]) and r["family"]==name)/total,4)
            for name in (*FAMILIES,"rim")}
        summary[season]=result
        print(season,len(records),result["triangles"],"far",result["far_fraction"])
    save(out/"budget.json",summary)
    assert not mismatch, mismatch[:4]


if __name__=="__main__":
    main()
