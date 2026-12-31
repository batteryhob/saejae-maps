"""Portable Saejae art-handoff ledger. Run from a Godot repository root."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from experience import KNOWN, ready, text

HERE = Path(__file__).resolve().parent
FIELD = ("sources", "relief", "wayfinding", "traversal", "encounters", "discovery", "art",
         "space", "exploration", "pacing")
SHARED = ("return", "optional", "persistence", "replacement", "clean_import",
          "progression", "first_play")
BUILDINGS = ("grotto", "gwan", "hongye", "jeongja", "seokdeung", "seonghwang")
RUNTIME = ("project.godot", "main.tscn", "maps", "src", "fonts", "pieces", "art", *BUILDINGS)
# Kick prop, gate conditions and the loot that satisfies them. Written apart from src/schema.gd on purpose:
# a stage whose schema and maps drift together must still disagree with this table.
RULES = {
    1: {"kick": "fire", "requires": ["climb", "fire"], "quest": {}},
    2: {"kick": "kickrock", "requires": ["skirt"], "quest": {"f_skirt": "skirt"}},
    3: {"kick": "splash", "requires": ["trace_g", "trace_h", "trace_i"],
        "quest": {"g_trace": "trace_g", "h_trace": "trace_h", "i_trace": "trace_i"}},
    4: {"kick": "leaf", "requires": ["help", "story"], "quest": {"j_story": "story", "l_help": "help"}},
    5: {"kick": "snow", "requires": [], "quest": {}},
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def file(name, *, marker=False):
    p = Path(name)
    require(not p.is_absolute() and p.resolve().is_relative_to(Path.cwd()), f"Outside project: {p}")
    require(p.is_file() and (p.stat().st_size or (marker and p.name == ".gdignore")), f"Missing or empty: {p}")
    return p


def files(names):
    result = {}
    if names == RUNTIME and (Path("art/a/a_cave.tscn").is_file() or any(Path(k).exists() for k in BUILDINGS)):
        for name in ("pieces", *BUILDINGS):
            require(Path(name).is_dir(), f"Missing runtime directory: {name}")
    for folder in map(Path, names):
        for p in ([folder] if folder.is_file() else sorted(folder.rglob("*"))):
            if folder.name in BUILDINGS:
                model, _, material = p.stem.partition("_")
                if p.name in {".gitignore", "README.md"} or (
                        p.suffix == ".jpg" and material in ("Giwa", "Granite", "Pine", "Maru", "Celadon")
                        and p.with_name(model + ".glb").is_file()):
                    continue
            if p.is_file() and "__pycache__" not in p.parts and (
                    p.suffix not in {".uid", ".import", ".pyc"} or p.as_posix() == "jeongja/stroke.png.import"):
                result[p.as_posix()] = sha(file(p, marker=True))
    return result


def fingerprint(obj):
    return hashlib.sha256(json.dumps(obj, sort_keys=True, ensure_ascii=False).encode()).hexdigest()


def save(path, data):
    path.parent.mkdir(exist_ok=True, parents=True)
    with path.open("x", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def blank(keys):
    return {k: {"verdict": "open", "observation": "", "evidence": []} for k in keys}


def new(stage, ids):
    require(stage in range(1, 6), "Set --stage 1..5")
    require(ids and len(ids) == 3 and len(set(ids)) == 3 and all(re.fullmatch("[a-z][a-z0-9]*", n) for n in ids),
            "Use three distinct field IDs without underscores in traversal order")
    require(stage not in KNOWN or list(ids) == KNOWN[stage], "Wrong fields or traversal order for registered stage")
    return {"stage": stage, "reviewer": "", "boundary": "greybox-to-art", "runtime": "",
            "fields": [{"id": n, "path": f"maps/{n}_data.gd", "gates": blank(FIELD)} for n in ids],
            "common": blank(SHARED), "unverified": [], "playtest": "unmeasured",
            "survey": "", "scale_record": "", "playtest_record": ""}


def inspect(spec, bind=False):
    ids = [row["id"] for row in spec["fields"]]
    require(len(ids) == 3 and spec["boundary"] == "greybox-to-art", "Invalid scope")
    new(spec["stage"], ids)
    paths = [file(row["path"]).as_posix() for row in spec["fields"]]
    require(all(p.startswith("maps/") and p.endswith(".gd") for p in paths), "Expected maps/*.gd")
    if bind:
        for n in ids:
            file("maps/"+n+".tscn")
        file("src/map_root.gd")
    with tempfile.TemporaryDirectory() as name:
        tmp = Path(name)
        for k in RUNTIME:
            path = Path(k)
            if path.is_file():
                shutil.copyfile(path, tmp / k)
            elif path.is_dir():
                shutil.copytree(path, tmp / k)
        env = dict(os.environ, HOME=name, XDG_CONFIG_HOME=name+"/config",
                   XDG_DATA_HOME=name+"/data", XDG_CACHE_HOME=name+"/cache")
        cmd = ["godot", "--headless", "--path", name, "--script", str(HERE/"inspect.gd"), "--", *paths]
        if bind:
            cmd.insert(-len(paths), "--bind")
        r = subprocess.run(cmd, env=env, text=True, capture_output=True, timeout=90)
        lines = [s for s in r.stdout.splitlines() if s.startswith("STAGE_DATA ")]
        require(not r.returncode and len(lines) == 1 and "ERROR:" not in r.stderr+r.stdout,
                "Godot inspection failed: " + r.stderr[:800])
        info = json.loads(lines[0].removeprefix("STAGE_DATA "))
    validate(ids, info)
    return info


def validate(ids, info):
    require([m["id"] for m in info] == ids, "Field mismatch")
    combinations, stones, doors, used = [], set(), set(), set()
    for i, m in enumerate(info):
        n = ids[i]
        require(all(m[t] > 0 for t in ("walls", "arenas", "routes", "beats")), n+" incomplete")
        require(all(len(m[t]) == 1 for t in ("prayers", "plinths", "foxes")), n+" facilities")
        require(len(m["targets"]) == 2 and len({t[0] for t in m["targets"]}) == 2, n+" fox")
        owned = m["owned"] + m["special"]
        require(all(p.startswith(n+"_") for p in m["owned"]), n+" ownership mismatch")
        require(len(owned) == len(set(owned)) and not used.intersection(owned), n+" duplicate prop")
        used.update(owned)
        require(set(m["foxes"]+m["prayers"]+m["plinths"]+m["stones"]) <= set(m["owned"]),
                n+" missing local prop")
        for role in ("artisan", "midboss"):
            expected = sorted(k for k, kind in m["targets"] if kind == role)
            actual = sorted(k for k, kind in m["npcs"].items() if kind == role)
            require(actual == expected and set(actual) <= set(m["owned"]), n+" NPC mismatch")
        local = [k for k, kind in m["targets"] if kind == "stone"]
        require(sorted(local) == sorted(m["stones"]) and not (set(local) & stones), n+" stones")
        stones.update(local)
        combinations.append(tuple(sorted(kind for _, kind in m["targets"])))
        peers = [ids[j] for j in range(3) if abs(j-i) == 1]
        require(sorted(m["portals"].values()) == sorted(peers), n+" neighbours")
        for door, dest in m["portals"].items():
            require(info[ids.index(dest)]["portals"].get(door) == n, n+" door "+door)
            doors.add(door)
    require(not doors.intersection(used), "Portal and prop share ID")
    require(len(doors) == 2 and len(stones) == 4 and sorted(combinations) ==
            [("artisan","stone"), ("midboss","stone"), ("stone","stone")], "Stage distribution")
    for stage, known in KNOWN.items():
        if ids == known:
            gimmicks(ids, info, RULES[stage])


def gimmicks(ids, info, rule):
    """One kick prop per arena, a single gate at the last field, and every required item where it belongs."""
    quest = {}
    for n, m in zip(ids, info):
        require(all(kind == rule["kick"] for _, kind, _ in m["kicks"]), f"{n} kick kind, expected {rule['kick']}")
        require(len(m["grounds"]) == m["arenas"] and sorted(a for *_, a in m["kicks"]) == sorted(m["grounds"]),
                n+" needs one kick prop in each arena")
        require({k for k, *_ in m["kicks"]} | set(m["items"]) <= set(m["owned"]), n+" missing local kick or loot")
        quest.update({k: item for k, item in m["items"].items()
                      if k in rule["quest"] or item in rule["quest"].values()})
        gates = {k: sorted(v) for k, v in m["gates"].items()}
        require(gates == ({"BOSS": rule["requires"]} if n == ids[-1] else {}),
                f"{n} gate conditions, expected {rule['requires']} at {ids[-1]} only")
    require(quest == rule["quest"], f"Required quest items {quest}, expected {rule['quest']}")


def evidence(spec, excluded=()):
    proofs = {}
    ignored = {Path(p).resolve() for p in excluded}

    def add(ref):
        actual = file(ref).resolve()
        name = actual.relative_to(Path.cwd()).as_posix()
        proofs[name] = sha(actual)
        return actual not in ignored

    observations = set()

    def check(owner, gates, names):
        require(set(gates) == set(names), owner+" gate list")
        for name, row in gates.items():
            label = owner+"."+name
            require(row["verdict"] == "pass" and text(row["observation"]), label+" pending")
            note = row["observation"].strip()
            require(note not in observations, label+" repeats another verdict")
            observations.add(note)
            refs = row["evidence"]
            require(isinstance(refs, list) and refs, label+" lacks evidence")
            require(any([add(ref) for ref in refs]), label+" needs separate results")
    for field in spec["fields"]:
        check(field["id"], field["gates"], FIELD)
    check("stage", spec["common"], SHARED)
    require(text(spec["reviewer"]), "Reviewer missing")
    require(len(proofs) > 1, "One file cannot cover the full review")
    ready(spec, add)
    return proofs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["init", "scan", "status", "seal", "verify"])
    parser.add_argument("ledger", type=Path)
    parser.add_argument("--stage", type=int)
    parser.add_argument("--maps", nargs=3)
    args = parser.parse_args()
    p = args.ledger
    if args.action == "init":
        save(p, new(args.stage, args.maps))
        print("Created an unapproved worksheet", p)
        return
    spec = json.loads(p.read_text(encoding="utf-8"))
    for name in RUNTIME[:2]:
        file(name)
    source = files(RUNTIME)
    runtime = fingerprint(source)
    print("runtime", runtime)
    info = inspect(spec, bind=args.action != "scan")
    if args.action == "status":
        reasons = []
        for field in spec["fields"] + [{"id": "shared", "gates": spec["common"]}]:
            gates = field["gates"]
            names = SHARED if field["id"] == "shared" else FIELD
            pending = [k for k in names if gates.get(k, {}).get("verdict") != "pass"]
            if pending:
                reasons.append(field["id"]+" "+", ".join(pending))
        if spec.get("playtest") != "measured":
            reasons.append("Human first play unmeasured")
        if spec["runtime"] != runtime:
            reasons.append("Stale runtime")
        for gap in spec["unverified"]:
            reasons.append(str(gap))
        if reasons:
            print("ART HOLD", *reasons, sep="\n")
            sys.exit(2)
    else:
        print(json.dumps(info, ensure_ascii=False, indent=2))
    if args.action == "scan":
        print("Layout inventory only. No playtest or approval.")
        return
    require(spec["runtime"] == runtime, "Wrong build. Review the changed sources first.")
    tests = files(["tests"])
    require(any(k.endswith((".gd", ".py")) for k in tests), "No QA scripts")
    lock = p.with_suffix(".lock.json")
    refs = evidence(spec, [*source, *tests, p, lock, *HERE.glob("*.py"), *HERE.glob("*.gd")])
    # The integrated build ships an independent Godot measurement. Recompute it before sealing.
    survey_tool = Path("tests/reaudit/space/run.py")
    if survey_tool.is_file() and spec["stage"] in KNOWN:
        subprocess.run([sys.executable, "-B", str(survey_tool), "--check", spec["survey"]],
                       check=True, timeout=1500)
    record = {"review": sha(p), "runtime": source, "inventory": info,
              "tests": tests, "evidence": refs, "review_tool": {
                  t.name: sha(t) for t in HERE.iterdir() if t.suffix in (".gd", ".py", ".json")
              }}
    if args.action == "seal":
        save(lock, record)
        print("Sealed review evidence", lock)
    else:
        require(lock.is_file(), "ART HOLD: no verified seal")
        expected = json.loads(lock.read_text(encoding="utf-8"))
        dirty = [k for k in record if record[k] != expected.get(k)]
        require(not dirty, "Changed since review: "+", ".join(dirty))
        print("Matched sealed evidence for stage", spec["stage"], "playtest", spec["playtest"])


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, TypeError, subprocess.SubprocessError) as err:
        sys.exit("STOP: "+str(err))
