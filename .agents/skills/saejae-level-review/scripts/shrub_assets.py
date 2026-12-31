"""Verify Saejae's dedicated shrub resources independently of the tree totals."""
from collections import Counter
import argparse
import re
import hashlib
import math
import json
from pathlib import Path


def digest(path):
    return hashlib.sha256(path.read_bytes()).digest()


def check_rows(rows, field, looks, measures):
    if not rows:
        raise ValueError(f"{field}: empty shrub ledger")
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


def observed(maps, logs):
    """Check actual planted totals, counting runtime fire replacements under tan."""
    seen = {}
    for group in ("abc", "def", "ghi", "jkl", "mno"):
        for line in (logs/(group+".log")).read_text().splitlines():
            if not line.startswith("THICKET "):
                continue
            match = re.fullmatch(r"THICKET (.) (\d+) shrubs (\{.*\}) startup_ms=\d+", line)
            if not match or match[1] not in group:
                raise ValueError(f"unexpected thicket record {line}")
            field, count, value = match.groups()
            current = Counter(json.loads(value))
            initial = Counter(maps[field])
            if int(count) != sum(current.values()) or int(count) != sum(initial.values()):
                raise ValueError(f"wrong live shrub count {field}")
            extra = (current-initial).keys()
            if extra and (field not in "kl" or set(extra) != {"tan"}):
                raise ValueError(f"unexpected shrub replacement {field}")
            if field in seen and seen[field] != current:
                raise ValueError(f"inconsistent live shrubs {field}")
            seen[field] = current
    if seen.keys() != maps.keys():
        raise ValueError("incomplete shrub logs")
    return seen


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--logs", type=Path, help="directory with real nine.gd group logs")
    args = parser.parse_args()
    result = catalog(Path("art"))
    if args.logs:
        result["runtime"] = observed(result["maps"], args.logs)
    print(json.dumps(result, indent=2))
