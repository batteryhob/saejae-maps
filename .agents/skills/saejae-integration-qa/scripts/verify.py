#!/usr/bin/env python3
"""Run the repository's Godot probes in a clean, disposable project."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[4]
REVIEW = ".agents/skills/saejae-level-review/scripts"
SHEETS = ".agents/skills/saejae-integration-qa/references/"
sys.path.insert(0, str(ROOT / REVIEW))
from runtime_files import RUNTIME, game_files, player_file
from stage import fingerprint as runtime_digest
from experience import KNOWN

# The frozen test programs import the shared runtime rules and inspection helpers.
# They belong in the QA project only, never in the game archive.
SOURCES = (*RUNTIME, "tests", "tools", REVIEW, SHEETS, ".agents/skills/saejae-integration-qa/scripts")
MARKER = ".saejae-qa.json"
FIELDS = "".join("".join(stage) for stage in KNOWN.values())


def check(ok, message):
    if not ok:
        raise ValueError(message)


def output(*cmd):
    return subprocess.check_output(cmd, cwd=ROOT, text=True).strip()


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def fingerprint(project, copy=False, inventory=None):
    """Include new, non-ignored sources, even when HEAD has not changed."""
    paths = subprocess.check_output(
        ["git", "ls-files", "-co", "--exclude-standard", "-z", "--", *SOURCES], cwd=ROOT)
    digest = hashlib.sha256()
    for raw in sorted(set(paths.split(b"\0")) - {b""}):
        name = os.fsdecode(raw)
        src, dst = ROOT / name, project / name
        if not src.exists():  # unstaged deletion
            continue
        check(src.resolve() == src and src.is_file(), f"unexpected source: {name}")
        if copy:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, dst)
        content = hashlib.sha256(dst.read_bytes())
        digest.update(raw + b"\0" + content.digest())
        if inventory is not None and player_file(Path(name), ROOT):
            inventory[name] = content.hexdigest()
    return digest.hexdigest()


def imported_tree(project):
    """Include the imported game assets, but ignore changing editor and shader caches."""
    digest = hashlib.sha256()
    check(not project.is_symlink(), "linked project")
    for folder, dirs, names in os.walk(project):
        if Path(folder) == project / ".godot":
            dirs[:] = [d for d in dirs if d == "imported"]
            names = [s for s in names if s in ("uid_cache.bin", "global_script_class_cache.cfg")]
        dirs.sort()
        for name in dirs + sorted(names):
            file = Path(folder) / name
            check(not file.is_symlink(), f"linked copy: {file}")
            digest.update(os.fsencode(file.relative_to(project)) + b"\0")
            if file.is_file():
                digest.update(hashlib.sha256(file.read_bytes()).digest())
    return digest.hexdigest()


def engine():
    return output(os.environ.get("GODOT", "godot"), "--version")


def owner(run):
    check(not (run / MARKER).is_symlink(), "linked marker")
    meta = json.loads((run / MARKER).read_text(encoding="utf-8"))
    check(meta["root"] == str(ROOT) and meta["run"] == str(run), "different run or repo")
    check(all((run / d).resolve() == run / d for d in ("work", "evidence")), "linked run path")
    return meta


def doctor(run):
    meta = owner(run)
    project = run / "work/project"
    cache = project / ".godot/imported"
    check(meta["ready"] and cache.is_dir() and any(cache.iterdir()), "missing imports or cleaned run")
    check(meta["engine"] == engine(), "Godot version changed")
    check(meta["sha256"] == fingerprint(ROOT), "sources changed: launch a new run")
    check(meta["imported"] == imported_tree(project), "copy changed: launch a new run")
    print("READY", meta["engine"], meta["head"], meta["sha256"], flush=True)


def invoke(run, label, args, window=False, folder=None, log_copy=None, shots=None):
    if window:
        __import__("PIL.Image")  # Check the PNG reader before a long capture.
    out = Path(tempfile.mkdtemp(prefix=label + "-", dir=folder or run / "evidence"))
    if shots is not None:
        write(out / "requested.json", shots)
    profile = Path(tempfile.mkdtemp(dir=run / "work"))
    project = run / "work/project"
    env = os.environ.copy()
    if window and (Path.home() / ".Xauthority").is_file():
        env.setdefault("XAUTHORITY", str(Path.home() / ".Xauthority"))
    for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME",
                "USERPROFILE", "APPDATA", "LOCALAPPDATA"):
        path = profile / key
        path.mkdir()
        env[key] = str(path)
    cmd = [env.get("GODOT", "godot"), "--path", str(project)]
    if window:
        cmd.extend(["-w", "--resolution", "1280x720", "--rendering-method", "gl_compatibility",
                    "--audio-driver", "Dummy", "--disable-render-loop"])
    else:
        cmd.append("--headless")
    cmd.extend(["--fixed-fps", "60", *[str(arg).replace("{output}", str(out)) for arg in args]])
    info = {"command": cmd, "QA_MAP": env.get("QA_MAP"), "exit": None}
    write(out / "command.json", info)
    print("LOG", out, flush=True)
    log = out / "godot.log"
    with log.open("wb") as stream:
        try:
            result = subprocess.run(cmd, cwd=project, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                    timeout=int(env.get("SAEJAE_TIMEOUT", "600")))
        except (OSError, subprocess.TimeoutExpired) as exc:
            write(out / "command.json", dict(info, error=str(exc)))
            raise
        finally:
            if log_copy:
                shutil.copyfile(log, log_copy)
    info["exit"] = result.returncode
    write(out / "command.json", info)
    lines = log.read_text(encoding="utf-8", errors="replace")
    print("\n".join(lines.splitlines()[-8:]))
    plain = re.sub(r"\x1b\[[0-9;]*m", "", lines)
    errors = re.findall(r"^[ \t]*(?:(?:SCRIPT|SHADER|USER) )?ERROR:.*", plain, re.M)
    check(result.returncode == 0 and not errors, f"exit {result.returncode} {errors[:3]} see {log}")
    return out, lines


def launch(run):
    check(not any(run.iterdir()), "use a new empty directory outside the repository")
    meta = {"root": str(ROOT), "run": str(run), "ready": False, "engine": engine(),
            "head": output("git", "rev-parse", "HEAD"),
            "changes": output("git", "status", "--short", "--", *SOURCES).splitlines()}
    write(run / MARKER, meta)
    (run / "evidence").mkdir()
    inventory = {}
    meta["sha256"] = fingerprint(run / "work/project", copy=True, inventory=inventory)
    meta["runtime"] = runtime_digest(inventory)
    meta["files"] = len(inventory)
    write(run / "evidence/sources.json", meta)
    invoke(run, "import", ["--import"])
    project = run / "work/project"
    check(meta["sha256"] == fingerprint(project), "import modified a source file")
    meta["imported"] = imported_tree(project)
    _, log = invoke(run, "first", ["--script", "res://tests/first_launch.gd"])
    check("FIRST_LAUNCH PASS res://main.tscn -> ui_accept -> a/start" in log, "no A arrival")
    meta["ready"] = True
    write(run / MARKER, meta)
    doctor(run)
    write(run / "evidence/sources.json", meta)


def map_keys(keys):
    check(re.fullmatch("[a-z]+", keys) and len(set(keys)) == len(keys),
          "use one or more distinct lowercase map letters")


def shot_labels(cases, keys):
    check(isinstance(cases, dict), "expected a map of shot lists")
    map_keys(keys)
    labels = {}
    for key in keys:
        rows = cases.get(key)
        check(re.fullmatch("[a-z]", key) and isinstance(rows, list) and rows, f"no shots for {key}")
        for row in rows:
            check(isinstance(row, list) and len(row) in (5, 6)
                  and isinstance(row[0], str) and re.fullmatch(r"[\w.-]+", row[0])
                  and all(type(n) in (int, float) and math.isfinite(n) for n in row[1:5])
                  and (len(row) == 5 or (key in "fil" and row[5] in ("unlock", "return"))
                       or (key == "c" and row[5] == "unlock")
                       or (type(row[5]) in (int, float) and math.isfinite(row[5]))),
                  f"invalid shot in {key}: {row}")
        labels[key] = [key + "-" + row[0] for row in rows]
        check(len(set(labels[key])) == len(rows), f"duplicate label in {key}")
    return labels


def check_shot(sheet, shot, row):
    check(row["ok"] and row["on_floor"] and row["assets"] and all(row["assets"].values()), str(row))
    if sheet == "tests/vistas15/thresholds.json":
        key = row["tag"][0]
        front = shot[0] == "front"
        check(row.get("gate") == ("shut" if front and key != "o" else "open"),
              f"incorrect pass state: {row['tag']}")
        if key == "c":
            check(row["assets"].get("ilju") and "left" not in row
                  and row.get("mist") == (0 if front else 1), "wrong mist across the open frame")
        else:
            check(row["assets"].get("lantern_count") == 6 and row.get("left") == (0 if front else 88),
                  f"unexpected door or lanterns: {row['tag']}")
    if sheet == "tests/vistas15/endpoints.json":
        if row["tag"].startswith("c-"):
            check(row["assets"].get("ilju") and row["gate"] == "shut" and "left" not in row,
                  "missing single-row gate or unexpected doors")
        else:
            angle = 88 if shot[0] in ("entry", "door") else 0
            check(row["assets"].get("gate") and row["assets"].get("lantern_count") == 6
                  and row["gate"] == "open" and row.get("left") == angle, "summit approach or lamp mismatch")
    if shot[5:] == ["unlock"]:
        check(row.get("gate") == "open", f"gate still locked: {row['tag']}")
    # These itineraries place the player inside the swing trigger for entry views.
    # A custom unlock shot can be far outside it, with closed doors.
    if sheet in ("tests/vistas15/approaches.json", "tests/vistas15/gates.json", SHEETS + "gate-l.json"):
        expected = {"approach": 0, "near": 0, "b17": 0, "entry": 88, "open": 88,
                    "through": 88, "return": 88, "arch": 88}
        if shot[0] in expected:
            angle = expected[shot[0]]
            check(row.get("gate") == ("open" if angle else "shut") and row.get("left") == angle,
                  f"unexpected door state: {row['tag']} {row.get('gate')} {row.get('left')}")


def capture(run, target, keys):
    from seasonal_play import png
    sheet = target.as_posix()
    spec = run / "work/project" / target
    check(spec.resolve() == spec, "use a regular shot list")
    check(spec.is_file() and spec.suffix == ".json", f"missing shot list: {target}")
    cases = json.loads(spec.read_text(encoding="utf-8"))
    labels = shot_labels(cases, keys)
    for key in keys:
        check((run / f"work/project/maps/{key}.tscn").is_file(), f"missing map {key}")
    # Freeze the exact input read by Godot, including on a failed capture.
    out, _ = invoke(run, "camera", ["--script", "res://tests/vistas15/shots.gd", "--",
                                   "{output}/requested.json", "{output}", keys, "game"],
                    window=True, shots={k: cases[k] for k in keys})
    images = {}
    for key in keys:
        rows = json.loads((out / (key + ".json")).read_text(encoding="utf-8"))
        check([r["tag"] for r in rows] == labels[key], "camera list mismatch")
        for shot, row in zip(cases[key], rows):
            check_shot(sheet, shot, row)
            images[row["tag"]] = png(out / (row["tag"] + ".png"), (1280, 720))
    write(out / "frames.json", images)
    print("CAPTURE", len(images), out)


def walk(run, keys, name=None):
    from seasonal_play import walks
    map_keys(keys)
    for key in keys:
        check((run / f"work/project/maps/{key}.tscn").is_file(), f"missing map {key}")
    if name is None:
        out = Path(tempfile.mkdtemp(prefix="walk-", dir=run / "evidence"))
    else:
        check(re.fullmatch(r"[\w-]+", name), "use a fresh evidence folder name")
        out = run / "evidence" / name
        out.mkdir()
    print("WALK", out, flush=True)
    images = {}
    for pos in range(0, len(keys), 3):
        group = keys[pos:pos+3]
        if pos:
            doctor(run)
        invoke(run, "nine", ["--script", "res://tools/woodland/audit/nine.gd", "--", group, out],
               window=True, folder=out, log_copy=out / (group + ".log"))
        images.update(walks(out, (group,)))
    write(out / "frames.json", images)
    print("WALK PASS", keys, len(images), out)


def check_phase(folder, phase, report):
    """A clean exit alone cannot demonstrate that the requested inputs ran."""
    steps = phase["steps"]
    check(steps and report["step"] == len(steps) - 1 and report["ticks"] > 0,
          f"missing steps: {folder}")
    with (folder / "events.jsonl").open(encoding="utf-8") as stream:
        events = [json.loads(line) for line in stream]
    names = [e["event"] for e in events]
    check("arrival_ready" in names and names[-1] == "result" and "stop" not in names,
          f"missing arrival or completion: {folder}")
    if phase["start"] == "resume":
        check("resume_check" in names, f"no resume verification: {folder}")
    saved = [e["data"] for e in events if e["event"] == "saved"]
    disk = [e["data"]["prayer"] for e in events if e["event"] == "save_check"]
    check(saved == disk == report["saves"], f"incomplete save evidence: {folder}")
    actions = [(e["event"], e["step"]) for e in events if e["event"] in ("begin", "end")]
    check(actions == [(evt, i) for i in range(len(steps)) for evt in ("begin", "end")],
          f"missing input events: {folder}")
    ticks = 0
    with (folder / "frames.jsonl").open(encoding="utf-8") as stream:
        for ticks, line in enumerate(stream, 1):
            check(json.loads(line)["tick"] == ticks, f"frame gap at {ticks}: {folder}")
    check(ticks == report["ticks"], f"truncated frames: {folder}")


def replay(run, plan):
    """Keep the plan driver's action logs, but not its throwaway project or saves."""
    project = run / "work/project"
    temp = Path(tempfile.mkdtemp(dir=run / "work"))
    out = Path(tempfile.mkdtemp(prefix="replay-", dir=run / "evidence"))
    print("REPLAY", out, flush=True)
    check(output("godot", "--version") == engine(), "tests/play.py uses godot on PATH")
    try:
        with (out / "play.log").open("wb") as stream:
            subprocess.run([sys.executable, "-B", "tests/play.py", str(plan), "--source", str(project)],
                           cwd=project, env=dict(os.environ, TMPDIR=str(temp)),
                           stdout=stream, stderr=subprocess.STDOUT, check=True)
    finally:
        for folder in temp.glob("*-saejae"):
            shutil.copytree(folder, out / folder.name, ignore=shutil.ignore_patterns("project", "profile"))
    log = next(out.glob("*-saejae/results.json"), None)
    check(log, "missing results.json")
    reports = json.loads(log.read_text(encoding="utf-8"))
    phases = json.loads(plan.read_text(encoding="utf-8"))["runs"]
    check(phases and len(reports) == len(phases)
          and all(not (r["error"] or r["engine_exit"] or r["engine_error"]) for r in reports),
          f"incomplete playback: {log}")
    for index, (phase, report) in enumerate(zip(phases, reports)):
        check_phase(log.parent / f"{index:03d}-{phase['start']}", phase, report)
    print("REPLAY PASS", len(reports), log)


def drive_inputs(project, target, args):
    check(all(arg.strip() for arg in args), "empty driver argument")
    path = target.as_posix()
    if path in ("tests/vistas15/leave_d.gd", "tests/highpass/contract/title.gd", "tests/vistas15/pass_mist.gd"):
        check(not args, f"{path} takes no arguments")
    if path == "tools/woodland/audit/small_trees.gd":
        check(len(args) == 2 and Path(args[1]).is_absolute() and not Path(args[1]).exists(),
              "use small_trees.gd MAPS NEW_ABSOLUTE_DIRECTORY")
        map_keys(args[0])
        check(set(args[0]) <= set(FIELDS), "unknown tree survey map")
    if path == "tests/vistas15/collision_digest.gd":
        check(args in ([], ["--immediate"]), "use collision_digest.gd [--immediate]")
    if path in ("gwan/test_gate.gd", "jeongja/test_placement.gd", "seonghwang/test_journey.gd"):
        choices = {"gwan/test_gate.gd": "filo", "jeongja/test_placement.gd": FIELDS,
                   "seonghwang/test_journey.gd": "".join(map(str, KNOWN))}
        check(len(set(args)) == len(args) and all(k in set(choices[path]) for k in args),
              f"use separate, distinct arguments from {choices[path]} for {path}")
    if path in ("tests/schema_spec.gd", "tests/terrain_spec.gd", "tests/cap_spec.gd"):
        key = os.environ.get("QA_MAP", "")
        if key == "all" and path == "tests/schema_spec.gd":  # A, B and C only
            return
        check(re.fullmatch("[a-z]", key) and (project / f"maps/{key}_data.gd").is_file(),
              "set QA_MAP to an existing lowercase map letter, e.g. QA_MAP=a")
    if path == "tests/spike_spec.gd" and os.environ.get("QA_MAP"):
        map_keys(os.environ["QA_MAP"])
    if path == "tools/woodland/shrubs/plant.gd":
        check(len(args) == 2 and args[1] == "--check", "use plant.gd MAPS --check for verification")
    if args and path in ("tests/vistas15/bridge_walk.gd", "tests/waymarks/check.gd",
                         "tests/fire_sources.gd", "tests/campfire.gd", "hongye/test_bridges.gd",
                         "tools/woodland/shrubs/plant.gd", "grotto/test_prayer.gd"):
        keys = "".join(args) if path in ("tests/fire_sources.gd", "tests/campfire.gd") else args[0]
        if path == "hongye/test_bridges.gd":
            check(args[1:] in ([], ["--fine"]), "use test_bridges.gd MAPS [--fine], e.g. abfk --fine")
        if path in ("tests/vistas15/bridge_walk.gd", "tests/waymarks/check.gd", "grotto/test_prayer.gd"):
            check(len(args) == 1, "combine map letters in one argument")
        map_keys(keys)
        for key in keys:
            check((project / f"maps/{key}.tscn").is_file(), f"missing map {key}")
            if path == "tests/vistas15/bridge_walk.gd":
                check(key in "abf", f"no bridge walk for {key}")


def check_coverage(models, count, actual):
    """Match the exact set scanned by Godot against the independently collected player paths."""
    paths = sorted(f.as_posix() for f in game_files(ROOT)
                   if (f.suffix == ".glb" if models else f.parts[0] == "art" and f.suffix != ".import"))
    expected = hashlib.sha256("\n".join(paths).encode()).hexdigest()
    check(count == len(paths) > 0 and expected == actual, "incomplete asset coverage")


def check_drive(path, args, lines):
    """Some probes can finish without ever visiting the selected map."""
    if path == "jeongja/test_paint.gd":
        rows = re.findall(r"^\[paint\] PASS GLB=(\d+) surfaces=[1-9]\d* paths=([0-9a-f]{64})$", lines, re.M)
        check(len(rows) == 1, "no painted model coverage")
        check_coverage(True, int(rows[0][0]), rows[0][1])
    elif path == "tests/vistas15/art_resources.gd":
        rows = re.findall(r"^ART_RESOURCES (.+) paths=([0-9a-f]{64}) failures=0$", lines, re.M)
        check(len(rows) == 1, "missing art resource inspection")
        totals = json.loads(rows[0][0])
        check(isinstance(totals, dict) and all(type(n) is int and n > 0 for n in totals.values()),
              "invalid resource totals")
        check_coverage(False, sum(totals.values()), rows[0][1])
    elif path == "tests/highpass/contract/title.gd":
        check(re.search(r"^HIGHPASS checks=[1-9]\d* failures=0$", lines, re.M), "no title checks")
    elif path == "tests/vistas15/pass_mist.gd":
        check(lines.splitlines().count("[pass_mist] shut, climb, revisit: true boss_reached=1") == 1,
              "incomplete C pass or duplicate boss signal")
    elif path == "tools/woodland/audit/small_trees.gd":
        visits = re.findall(r"^TREES ([a-z]) count=\d+ crest=\d+ fixed=\d+$", lines, re.M)
        finished = re.findall(r"^TREES ([a-z]) ms=\d+$", lines, re.M)
        check(visits == finished == list(args[0]), "incomplete tree survey")
    elif path == "tests/vistas15/leave_d.gd":
        rows = re.findall(r"^D_EXIT ticks=(\d+) planted=(\d+) freed=true originals=([1-9]\d*)$", lines, re.M)
        check(lines.splitlines().count("D_EXIT detached=true children=0") == 1
              and [t for t, _, _ in rows] == ["0", "1", "4"] and int(rows[-1][1]) > 0
              and len({n for _, _, n in rows}) == 1, "incomplete D exit or shared material evidence")
    elif path == "tests/vistas15/collision_digest.gd":
        rows = [line for line in lines.splitlines() if line.startswith("SCENE ")]
        check(len(rows) == len(FIELDS) and all(
            re.fullmatch(rf"SCENE {key} [1-9]\d* [a-f0-9]{{64}} [1-9]\d* [a-f0-9]{{64}}", row)
            for key, row in zip(FIELDS, rows)), "missing or repeated collision snapshots")
        return rows
    elif path == "tests/vistas15/gate_walk.gd":
        rows = [json.loads(row[10:]) for row in lines.splitlines() if row.startswith("GATE_WALK ")]
        check([r["key"] for r in rows] == list("colfi")
              and all(r["ok"] and r["signals"] == 1 and r["air"] == r["wall"] == 0 for r in rows),
              "incomplete gate walk or blocked approach")
    elif path == "gwan/test_gate.gd":
        visits = re.findall(r"^\[gwan\] PASS ([a-z]), BOSS .*, (.+), boss_reached x1$", lines, re.M)
        expected = [(k, "open on approach" if k == "o" else "shut -> open") for k in args or list("fil")]
        check(visits == expected, "incomplete gate transitions")
    elif path == "jeongja/test_placement.gd":
        visits = re.findall(r"^\[jeongja\] ([a-z]) installed=(?:true|false) failures=0$", lines, re.M)
        check(visits == (args or list(FIELDS)), "incomplete pavilion checks")
    elif path == "seonghwang/test_journey.gd":
        stages = args or list(map(str, KNOWN))
        expected = [k for n in stages for k in KNOWN[int(n)]]
        visits = re.findall(r"^\[seonghwang\] ([a-z]) homes=.* stacked=(\d+) outgoing=.*$", lines, re.M)
        check([k for k, _ in visits] == expected and all(count == "4" for _, count in visits[2::3])
              and f"[seonghwang] stages={json.dumps(stages)} failures=0" in lines.splitlines(),
              "incomplete stone journey")
    elif path == "tests/vistas15/bridge_walk.gd":
        keys = args[0] if args else "abf"
        visits = re.findall(r"^\[bridgehead\] ([a-z]) .* ticks=[1-9]\d* .* brushed=0 airborne=0$", lines, re.M)
        check(visits == [key for key in keys for _ in range(2)]
              and f"[bridgehead] maps={keys} failures=0" in lines.splitlines(),
              "missing outward or return bridge walk")
    elif path == "hongye/test_bridges.gd":
        keys = args[0] if args else FIELDS
        check(re.search(r"^\[hongye\] links=\[.+\] failures=0$", lines, re.M), "no bridges checked")
        for key in set(keys) & set("abf"):
            check(f"[hongye] {key}_l1 deck samples=205 " in lines, f"missing deck on {key}")
            if "--fine" in args and key in "bf":
                check(f"[hongye] {key}_l1 kerb samples=" in lines, f"missing kerb on {key}")
        if "k" in keys:
            for link, floor, sag in (("k_l1", "k_fw", "4.75"), ("k_l2", "k_fe", "5.60")):
                check(f"[hongye] {link} suspension sag_m={sag}" in lines.splitlines()
                      and f"[hongye] {link} deck samples=205 " in lines
                      and f"[hongye] {floor} min_clearance=" in lines
                      and lines.count(f"[hongye] {floor} pass steps=") == 2, f"incomplete K crossing: {link}")
                if "--fine" in args:
                    check(f"[hongye] {link} thresholds buried=0 missing=0 " in lines
                          and f"[hongye] {link} corners=4 " in lines, f"incomplete suspension sill checks: {link}")
            check(re.search(r"^\[hongye\] k_fw min_clearance=\S+ width_m=15(?:\.0+)? samples=[1-9]\d*$", lines, re.M),
                  "missing full-width west gully clearance")
    elif path == "grotto/test_prayer.gd":
        keys = args[0] if args else FIELDS
        visits = re.findall(r"^\[prayer\] ([a-z]) 걸은 틱=[1-9]\d* ", lines, re.M)
        check(sorted(visits) == sorted(keys) and f"[prayer] maps={keys} failures=0" in lines.splitlines(),
              f"incomplete prayer walks for {keys}")
    elif path == "tests/waymarks/check.gd":
        keys = args[0] if args else FIELDS
        counts = re.findall(r"^\[waymarks\] ([a-z]) guardians=(\d+) guides=2 failures=0$", lines, re.M)
        expected = [(k, "2" if k in "bfilo" else "1") for k in keys]
        check(counts == expected, f"incomplete shrine and exit signs for {keys}")
    elif path in ("tests/fire_sources.gd", "tests/campfire.gd"):
        keys = "".join(args) or ("af" if path == "tests/fire_sources.gd" else FIELDS)
        if path == "tests/campfire.gd":
            counts = re.findall(r"^\[campfire\] ([a-z]) fires=(\d+) failures=0$", lines, re.M)
            expected = [(k, "0" if k in "kl" else "2" if k == "a" else "1") for k in keys]
            check(counts == expected, f"incomplete campfire placement checks for {keys}")
        visits = re.findall(r"^\[fire_sources\] ([a-z]) sources=[1-9]\d* failures=0$", lines, re.M)
        check(visits == list(keys), f"incomplete fire checks for {keys}")
    elif path == "tests/spike_spec.gd":
        visits = re.findall(r"^SPIKE_MAP ([a-z]) lowered=\d+ ", lines, re.M)
        check(visits == list(os.environ.get("QA_MAP", "")) and "SPIKE_UNIT failures=0" in lines.splitlines(),
              "incomplete spike survey")
    elif path == "tools/woodland/shrubs/plant.gd":
        visits = re.findall(r"^CHECK ([a-z]) [1-9]\d* shrubs, 0 refused$", lines, re.M)
        check(visits == list(args[0]), "incomplete shrub ledger check")


def compare_collisions(run, out, rows, immediate):
    """Keep both observations, even when a fast exit changes a single shape."""
    write(out / "scenes.json", rows)
    baseline = run / "work/normal-scenes.json"
    if not baseline.exists():
        check(not immediate, "run collision_digest.gd without --immediate first")
        write(baseline, rows)
        return
    expected = json.loads(baseline.read_text(encoding="utf-8"))
    changed = [key for key, a, b in zip(FIELDS, expected, rows, strict=True) if a != b]
    check(not changed, f"collision or trigger changed on {','.join(changed)}: {out}")
    print("MATCH", len(rows), "collision and trigger snapshots")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("launch", "doctor", "drive", "capture", "walk", "replay", "cleanup"))
    parser.add_argument("directory", type=Path)
    parser.add_argument("args", nargs=argparse.REMAINDER)
    options = parser.parse_args()
    action, path, args = options.action, options.directory, options.args
    if action in ("launch", "doctor", "cleanup") and args:
        parser.error(f"{action} takes only the run directory")
    run = path.resolve(strict=True)
    check(not path.is_symlink() and run != ROOT and ROOT not in run.parents and run not in ROOT.parents,
          "use mktemp -d outside the repository")
    if action == "launch":
        launch(run)
    elif action == "cleanup":
        meta = owner(run)
        if not meta.get("cleaned"):
            if (run / "work").exists():
                shutil.rmtree(run / "work")
            write(run / MARKER, dict(meta, cleaned=True, ready=False))
        print("PRESERVED", run / "evidence")
    else:
        doctor(run)
        if action == "doctor":
            return
        if action == "walk":
            check(len(args) in (1, 2), "walk RUN letters [new-folder-name]")
            walk(run, *args)
            return
        check(args, "drive needs a .gd script, replay/capture need JSON input")
        target = Path(args.pop(0))
        check(not target.is_absolute() and ".." not in target.parts, "use a repo-relative path")
        if action == "capture":
            check(len(args) == 1, "capture RUN cases.json ab")
            capture(run, target, args[0])
            return
        file = run / "work/project" / target
        check(file.is_file(), f"missing in project: {target}")
        if action == "drive":
            check(target.suffix == ".gd", "drive needs a .gd script")
            drive_inputs(run / "work/project", target, args)
            out, lines = invoke(run, target.stem, ["--script", "res://" + target.as_posix(), "--", *args])
            rows = check_drive(target.as_posix(), args, lines)
            if rows is not None:
                compare_collisions(run, out, rows, "--immediate" in args)
        elif action == "replay":
            check(target.suffix == ".json" and not args, "replay RUN plan.json")
            replay(run, file)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, ImportError, KeyError, subprocess.SubprocessError) as exc:
        sys.exit(f"QA failed: {exc}")
