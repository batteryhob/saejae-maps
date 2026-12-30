"""Verify Saejae's dedicated shrub resources independently of the tree totals."""
from collections import Counter
import hashlib
import math
import json
from pathlib import Path


def digest(path):
    return hashlib.sha256(path.read_bytes()).digest()


def check_rows(rows, field, looks, measures):
    info = looks["maps"][field]
    season = looks["seasons"][info["season"]]
    result = Counter()
    seen = set()
    for i, row in enumerate(rows):
        if len(row) != 7:
            raise ValueError(f"{field} shrub row {i}: expected seven fields")
        name, variant, x, z, scale, angle, group = row
        if name not in looks["kinds"] or not all(math.isfinite(x) for x in row[1:]) or scale <= 0:
            raise ValueError(f"{field} shrub row {i}: invalid species or pose")
        if (x, z) in seen:
            raise ValueError(f"{field}: duplicate shrub at {x},{z}")
        seen.add((x, z))
        style = dict(looks["kinds"][name])
        style.update(season.get(name, {}))
        style.update(info.get("kinds", {}).get(name, {}))
        key = f"{name}_{style.get('dress', 'leaf')}_{int(variant)}"
        if variant != int(variant) or key not in measures:
            raise ValueError(f"{field} shrub row {i}: missing {key}")
        result[name] += 1
    return dict(sorted(result.items()))


def catalog(art: Path, fields="abcdefghijklmno"):
    home = art/"shared/shrubs"
    looks = json.loads((home/"looks.json").read_bytes())
    measures = json.loads((home/"measure.json").read_bytes())
    known = set(looks["kinds"])
    originals = {digest(path) for path in (art/"shared/plants").glob("*.res")}
    originals.update(digest(path) for path in (art/"d/looks").glob("*.res"))
    if not originals or not known:
        raise ValueError("Missing source or shrub catalog")
    files, forms = set(), Counter()
    for model, record in measures.items():
        plant, dress, variant = model.rsplit("_", 2)
        if plant not in known or record["stems"] < 2:
            raise ValueError(f"{model}: expected a catalogued multi-stem form")
        tris = record["tris"]
        if len(tris) != 3 or not (tris[0] > tris[1] > tris[2] > 0):
            raise ValueError(f"{model}: incomplete distance models")
        for lod in range(3):
            path = home/"mesh"/f"{plant}_{dress}_{lod}_{variant}.res"
            if digest(path) in originals:
                raise ValueError(f"{path.name}: identical to an existing plant")
            files.add(path)
        forms[plant] += 1
    if set(forms) != known or files != set((home/"mesh").glob("*.res")):
        raise ValueError("Unmatched entries in the shrub catalog")
    maps = {}
    for field in fields:
        plan = json.loads((home/"plant"/f"{field}.json").read_bytes())
        maps[field] = check_rows(plan["rows"], field, looks, measures)
    return dict(models=len(files), forms=dict(sorted(forms.items())), maps=maps,
                shrubs=sum(sum(v.values()) for v in maps.values()))


if __name__ == "__main__":
    print(json.dumps(catalog(Path("art")), indent=2))
