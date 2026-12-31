#!/usr/bin/env python3
"""Run the repository's Godot probes in a clean, disposable project."""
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

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / ".agents/skills/saejae-level-review/scripts"))
from stage import RUNTIME

SOURCES = (*RUNTIME, "tests", "tools")
MARKER = ".saejae-qa.json"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def output(*cmd):
    return subprocess.check_output(cmd, cwd=ROOT, text=True).strip()


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def fingerprint(project, copy=False):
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
        digest.update(raw + b"\0" + hashlib.sha256(dst.read_bytes()).digest())
    return digest.hexdigest()


def imported_tree(project):
    """Include extra files in the sandbox, even if they are ignored in Git."""
    digest = hashlib.sha256()
    for folder, dirs, names in os.walk(project):
        if Path(folder) == project and ".godot" in dirs:
            dirs.remove(".godot")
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
    meta = json.loads((run / MARKER).read_text(encoding="utf-8"))
    check(meta["root"] == str(ROOT) and meta["run"] == str(run), "different run or repo")
    check(all((run / d).resolve() == run / d for d in ("work", "evidence")), "linked run path")
    return meta


def doctor(run):
    meta = owner(run)
    project = run / "work/project"
    check(meta["ready"] and (project / ".godot/imported").is_dir(), "launch incomplete or cleaned")
    check(meta["engine"] == engine(), "Godot version changed")
    check(meta["sha256"] == fingerprint(ROOT), "sources changed: launch a new run")
    check(meta["imported"] == imported_tree(project), "copy changed: launch a new run")
    print("READY", meta["engine"], meta["head"], meta["sha256"], flush=True)


def invoke(run, label, args, window=False):
    out = Path(tempfile.mkdtemp(prefix=label + "-", dir=run / "evidence"))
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
        result = subprocess.run(cmd, cwd=project, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                timeout=int(env.get("SAEJAE_TIMEOUT", "600")))
    info["exit"] = result.returncode
    write(out / "command.json", info)
    lines = log.read_text(encoding="utf-8", errors="replace")
    print("\n".join(lines.splitlines()[-8:]))
    errors = re.findall(r"^(?:(?:SCRIPT|SHADER|USER) )?ERROR:.*", lines, re.M)
    check(result.returncode == 0 and not errors, f"exit {result.returncode} {errors[:3]} see {log}")
    return out, lines


def launch(run):
    check(not any(run.iterdir()), "use a new empty directory outside the repository")
    meta = {"root": str(ROOT), "run": str(run), "ready": False, "engine": engine(),
            "head": output("git", "rev-parse", "HEAD"),
            "changes": output("git", "status", "--short", "--", *SOURCES).splitlines()}
    write(run / MARKER, meta)
    (run / "evidence").mkdir()
    meta["sha256"] = fingerprint(run / "work/project", copy=True)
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


def capture(run, spec, keys):
    from seasonal_play import png
    cases = json.loads(spec.read_text(encoding="utf-8"))
    check(keys and len(set(keys)) == len(keys), "one or more unique map letters required")
    labels = {}
    for key in keys:
        rows = cases.get(key)
        check(re.fullmatch("[a-z]", key) and rows, f"no shots for {key}")
        labels[key] = [key + "-" + row[0] for row in rows]
        check(len(set(labels[key])) == len(rows) and
              all(re.fullmatch(r"[\w.-]+", tag) for tag in labels[key]), "duplicate/unsafe label")
    out, _ = invoke(run, "camera", ["--script", "res://tests/vistas15/shots.gd", "--",
                                   spec, "{output}", keys, "game"], window=True)
    images = {}
    for key in keys:
        rows = json.loads((out / (key + ".json")).read_text(encoding="utf-8"))
        check([r["tag"] for r in rows] == labels[key], "camera list mismatch")
        for row in rows:
            check(row["ok"] and row["on_floor"] and all(row["assets"].values()), str(row))
            images[row["tag"]] = png(out / (row["tag"] + ".png"), (1280, 720))
    write(out / "frames.json", images)
    print("CAPTURE", len(images), out)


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
    check(len(reports) == len(json.loads(plan.read_text(encoding="utf-8"))["runs"])
          and all(not (r["error"] or r["engine_exit"] or r["engine_error"]) for r in reports),
          f"incomplete playback: {log}")
    print("REPLAY PASS", len(reports), log)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("launch", "doctor", "drive", "capture", "replay", "cleanup"))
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
        owner(run)
        if (run / "work").exists():
            shutil.rmtree(run / "work")
        print("PRESERVED", run / "evidence")
    else:
        doctor(run)
        if action == "doctor":
            return
        check(args, "drive needs a .gd script, replay/capture need JSON input")
        target = Path(args.pop(0))
        check(not target.is_absolute() and ".." not in target.parts, "use a repo-relative path")
        file = run / "work/project" / target
        check(file.is_file(), f"missing in project: {target}")
        if action == "drive":
            check(target.suffix == ".gd", "drive needs a .gd script")
            invoke(run, target.stem, ["--script", "res://" + target.as_posix(), "--", *args])
        elif action == "replay":
            check(target.suffix == ".json" and not args, "replay RUN plan.json")
            replay(run, file)
        else:
            check(target.suffix == ".json" and len(args) == 1, "capture RUN cases.json ab")
            capture(run, file, args[0])


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, ImportError, KeyError, subprocess.SubprocessError) as exc:
        sys.exit(f"QA failed: {exc}")
