"""Verify the assembled directory in independent Godot processes. Run outside the source tree."""
import argparse
import json
import re
import tempfile
from pathlib import Path

import art_regression
import sight
from placement import require_flora
from prepare import MAPS, SURVEYS, TOOLS, digest, godot


def _generated_sidecar(path, rel, expected):
    """Only unlisted sidecars paired with an inventoried source can be generated."""
    source = rel.rsplit(".", 1)[0]
    if source not in expected:
        return False
    if path.suffix == ".uid" and source.endswith((".gd", ".gdshader", ".gdshaderinc")):
        return re.fullmatch(rb"uid://[a-z0-9]+\r?\n?", path.read_bytes()) is not None
    if path.suffix == ".import" and source.endswith((".ttf", ".otf", ".png", ".jpg", ".jpeg", ".webp")):
        lines = path.read_text(encoding="utf-8").splitlines()
        return lines[:1] == ["[remap]"] and f'source_file="res://{source}"' in lines
    return False


def _check_tree(root, expected, imported):
    if root.is_symlink() or not root.is_dir():
        raise ValueError(f"Expected a real directory at {root}")
    missing = set(expected)
    pending = [root]
    while pending:
        for path in pending.pop().iterdir():
            rel = path.relative_to(root).as_posix()
            if path.is_symlink():
                raise ValueError(f"Unexpected symlink in {root.name}: {rel}")
            if path.is_dir():
                # Only a Godot project's top-level editor cache is disposable.
                if not (imported and rel == ".godot"):
                    pending.append(path)
            elif not path.is_file():
                raise ValueError(f"Unexpected special file in {root.name}: {rel}")
            elif rel in expected:
                if digest(path) != expected[rel]:
                    raise ValueError(f"Changed file in {root.name}: {rel}")
                missing.remove(rel)
            elif not (imported and _generated_sidecar(path, rel, expected)):
                raise ValueError(f"Unexpected file in {root.name}: {rel}")
    if missing:
        raise ValueError(f"Missing files in {root.name}: {sorted(missing)}")


def _check_fit(name, plan, report):
    """Match the actual edit lists to the three final game reloads."""
    grass, flora = report["meadow"], report["flora"]
    for layer, section in (("trees", report), ("meadow", grass), ("flora", flora)):
        passes = section["flaggedByPass"]
        if not passes or passes[-1] != 0:
            raise ValueError(f"{name}/{layer}: unresolved placement")
    removed = sum(row[2] == 0 for row in plan["stones"])
    if (len(plan["trees"]) != report["reoriented"] or removed != report["excluded"] or
            len(plan["stones"]) != removed + report["resized"] or
            report["after"] != dict(report["before"], stones=report["before"]["stones"] - removed)):
        raise ValueError(f"{name}: tree or stone counts disagree with clearance.json")

    def check_low(label, section, rows):
        excluded = sum(len(row) == 3 for row in rows)
        if (excluded != section["excluded"] or
                len(rows) != excluded + section["relocated"] + section.get("seated", 0) or
                len(rows) != sum(section["contacts"].values()) or
                section["flaggedByPass"] != [len(rows), 0]):
            raise ValueError(f"{name}/{label}: placement counts disagree with clearance.json")

    check_low("meadow", grass, plan["meadow"])
    if (grass["before"]["tiles"] != grass["after"]["tiles"] or
            grass["before"]["tufts"] - grass["after"]["tufts"] != grass["excluded"]):
        raise ValueError(f"{name}: grass inventory changed")
    require_flora(name, flora["before"])
    require_flora(name, flora["after"])
    groups = plan["flora"]
    check_low("flora", flora, [row for edits in groups.values() for row in edits])
    if (groups.keys() | flora["after"].keys()) - flora["before"].keys():
        raise ValueError(f"{name}: unknown plant in clearance or reload")
    for kind, counts in flora["before"].items():
        removed = sum(len(row) == 3 for row in groups.get(kind, []))
        if counts["roots"] - removed != flora["after"].get(kind, {}).get("roots", 0):
            raise ValueError(f"{name}/{kind}: unexpected plant count")


def verify_placement(out, manifest):
    expected = set(SURVEYS[manifest["mode"]])
    plans = {p for p in manifest["added"] if p.endswith("/clearance.json")}
    if plans != {f"art/{name}/clearance.json" for name in expected}:
        raise ValueError("Wrong set of clearance plans for this mode")
    contacts = {p for p in manifest["added"] if p.endswith("/contact.res")}
    has_chae = "art/shared/season/ridge.gdshaderinc" in manifest["added"]
    required = {f"art/{name}/contact.res" for name in expected} if has_chae else set()
    if contacts != required or (has_chae and not expected):
        raise ValueError("Wrong set of contact masks for this mode and palette")
    masks = {p for p in manifest["added"] if p.endswith("/wash.res")}
    if has_chae:
        layouts = {"art/d/site/wash.res"} | {f"art/{name}/wash.res" for name in expected - {"d"}}
        if masks != layouts or len({manifest["added"][p] for p in masks}) != len(layouts):
            raise ValueError("Missing or repeated terrain exposure masks")
        if len({manifest["added"][p] for p in contacts}) != len(contacts):
            raise ValueError("Repeated terrain contact masks")
    path = out / "placement.json"
    if not expected:
        if path.exists() or path.is_symlink() or "placementSha256" in manifest:
            raise ValueError("Unexpected placement report in foundation")
        return
    if path.is_symlink() or not path.is_file() or digest(path) != manifest.get("placementSha256"):
        raise ValueError("Missing or changed placement.json. Rebuild the review copy with prepare.py")
    report = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(report, dict) or report.keys() != expected:
        raise ValueError("Wrong set of maps in placement.json")
    for name in sorted(expected):
        plan = out / "overlay" / "art" / name / "clearance.json"
        try:
            _check_fit(name, json.loads(plan.read_text(encoding="utf-8")), report[name])
        except (KeyError, TypeError, IndexError, AttributeError) as error:
            raise ValueError(f"{name}: malformed placement record") from error


def verify_inventories(out):
    """Check all three copies before loading any project code in Godot."""
    path = out / "manifest.json"
    if path.is_symlink() or not path.is_file():
        raise ValueError("Expected a regular manifest.json")
    manifest = json.loads(path.read_text(encoding="utf-8"))
    if manifest.get("mode") not in SURVEYS or manifest.get("seasons") != MAPS:
        raise ValueError("Unexpected mode or map seasons")
    baseline, added = manifest.get("baseline"), manifest.get("added")
    if not all(isinstance(files, dict) and files for files in (baseline, added)):
        raise ValueError("Missing or invalid package inventories")
    if any(p.startswith("art/") for p in baseline) or any(not p.startswith("art/") for p in added):
        raise ValueError("Only the overlay may supply art/ files")
    if "project.godot" not in baseline or any(f"art/{name}/ground.tscn" not in added for name in MAPS):
        raise ValueError("Missing game or seasonal ground entry")
    _check_tree(out / "overlay", added, False)
    _check_tree(out / "raw", baseline, True)
    _check_tree(out / "project", {**baseline, **added}, True)
    verify_placement(out, manifest)
    return manifest


def sample(project, home, name, mode):
    output = godot(project, home, "--audio-driver", "Dummy", "--resolution", "1280x720",
                   "--fixed-fps", "60", "--disable-render-loop", "--script",
                   TOOLS / "check_maps.gd", "--", name, mode)
    rows = [json.loads(line[len("ART_CHECK "):]) for line in output.splitlines()
            if line.startswith("ART_CHECK ")]
    if len(rows) != 1 or not rows[0]["ok"] or not rows[0]["digest"]:
        raise RuntimeError(output[-1500:])
    return rows[0]


def check_streaming(project, home):
    """Keep D materials alive across all five meadows and check real tile reuse."""
    log = godot(project, home, "--audio-driver", "Dummy", "--resolution", "1280x720",
                "--fixed-fps", "60", "--disable-render-loop", "--script",
                TOOLS / "check_season_cache.gd")
    results = [json.loads(line.removeprefix("CACHE_CHECK ")) for line in log.splitlines()
               if line.startswith("CACHE_CHECK ")]
    maps = [row["map"] for row in results]
    if (sorted(maps) != sorted(MAPS.keys() - {"d"}) or
            any(not row["stable_window"] or row["inherited_d_site"] or not row["herb_materials"]
                for row in results)):
        raise ValueError(f"Incomplete or unstable seasonal window: {results}")
    print("MATCH stable tiles and local materials", *maps, flush=True)


def verify_package(out, expected_mode=None):
    checks = out / "checks.json"
    # A failed rerun must not leave the previous successful run on display.
    if all((out / item).is_dir() for item in ("raw", "overlay", "project")) and (out / "manifest.json").is_file():
        checks.unlink(missing_ok=True)
    manifest = verify_inventories(out)
    mode = manifest["mode"]
    if expected_mode and expected_mode != mode:
        raise ValueError(f"Expected {expected_mode} package, got {mode}")
    if SURVEYS[mode]:
        art_regression.validate(out)
    raw = out / "raw"
    project = out / "project"

    accounts = {}
    with tempfile.TemporaryDirectory(dir=out) as location:
        work = Path(location)
        for name in MAPS:
            base = sample(raw, work / ("raw-" + name), name, "raw")
            art = sample(project, work / ("art-" + name), name, mode)
            if base["digest"] != art["digest"]:
                raise RuntimeError(f"Different map geometry, exits or camera in {name}")
            accounts[name] = {"before": base, "after": art}
            if name in SURVEYS[mode]:
                accounts[name]["sight"] = sight.check(project, work / ("sight-" + name), godot, name)
            print("MATCH", name, art["digest"], art["shapes"], art["season"], flush=True)
        if SURVEYS[mode]:
            # The pine slot can disappear without taking the entire D scene with it.
            pine = project / "art/d/d_pine1.tscn"
            unused = work / pine.name
            pine.rename(unused)
            try:
                without_pine = sample(project, work / "no-pine", "d", mode)
                if without_pine["digest"] != accounts["d"]["before"]["digest"]:
                    raise RuntimeError("D changed when the pine Skin was removed")
                print("MATCH d without pine Skin", flush=True)
            finally:
                unused.rename(pine)
            water = godot(project, work / "water", "--disable-render-loop", "--fixed-fps", "60",
                          "--script", TOOLS / "water_regression.gd")
            if "WATER REGRESSION OK" not in water:
                raise RuntimeError(water[-1500:])
            print("MATCH D pool eddies, spray, wakes and ford crossing", flush=True)
            trial = godot(project, work / "lod", "--script", TOOLS / "lod/check.gd")
            if "LOD errors=0" not in trial:
                raise RuntimeError(trial[-1500:])
            for row in trial.splitlines():
                if "flips=" in row or "LOD errors=" in row:
                    print(row)
        if mode == "study":
            check_streaming(project, work / "seasons")
    if verify_inventories(out) != manifest:
        raise ValueError("Package changed during the Godot checks")
    checks.write_text(json.dumps(list(accounts.values()), indent=2)+"\n", encoding="utf-8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("--mode", choices=SURVEYS, help="Require a specific prepared mode")
    args = cli.parse_args()
    verify_package(args.prepared.resolve(strict=True), args.mode)
