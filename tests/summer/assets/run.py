"""Non-headless, scene-isolated Godot QA. Adapted from tests/spring/qa-art. No source edits."""

import argparse, hashlib, os, sys, shutil, subprocess, re, json, time
from pathlib import Path

sys.dont_write_bytecode = True
from fixtures import RECORDER, SHELL, STRAY

QA = Path(__file__).resolve().parent


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def save(p, data):
    p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def mount(game, field, mode, base):
    if mode in ["plain", "restored"]:
        return
    art = game / "art"
    group = art / field
    group.mkdir(parents=True)
    (art / "record.gd").write_text(RECORDER)
    ids = set(base["selected"]) if mode == "swap" else set()
    if mode in ["swap", "ground", "both"]:
        ids.add("ground")
    if mode in ["swap", "water", "both"]:
        ids.add("Water")
    for name in sorted(ids):
        if not re.fullmatch(r"[a-zA-Z0-9_]+", name):
            raise ValueError(name)
        scene = SHELL
        if name in ["Water", "ground", base["feature"]]:
            scene += STRAY
        if name == "ground" and mode == "swap":
            scene += """
[node name="Water" type="MeshInstance3D" parent="."]
mesh = SubResource("Unit")
metadata/embedded = true
"""
        (group / (name + ".tscn")).write_text(scene)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--fields", default="ghi")
    args = parser.parse_args()
    root = args.out.resolve()
    if not re.fullmatch("[ghi]+", args.fields) or len(set(args.fields)) != len(args.fields):
        parser.error("Fields must be unique and belong to stage 3")
    if any(p == root or p in root.parents for p in (args.source.resolve(), QA.parents[2])):
        parser.error("Use a new output directory outside the project")
    if any((args.source / p).exists() for p in ("art", "pieces")):
        parser.error("Requires the clean greybox project without overrides")
    root.mkdir(parents=True)
    game = root / "game"
    game.mkdir()
    for name in ("src", "maps", "fonts", "project.godot", "main.tscn"):
        p = args.source / name
        if p.is_file():
            shutil.copyfile(p, game / name)
        else:
            shutil.copytree(p, game / name, ignore=shutil.ignore_patterns("*.uid", "*.import"))
    manifest = {str(p.relative_to(game)): sha(p) for p in sorted(game.rglob("*")) if p.is_file()}
    save(root / "sha256.json", manifest)
    summary = {
        "manifest": sha(root / "sha256.json"),
        "scripts": {p: sha(QA / p) for p in ("field.gd", "fixtures.py", "run.py")},
        "issues": [],
        "fields": {},
    }
    for field in args.fields:
        d = root / field
        d.mkdir()
        summary["fields"][field] = {}
        base = None
        for mode in ("plain", "water", "ground", "both", "swap", "restored"):
            mount(game, field, mode, base)
            home = d / mode
            home.mkdir()
            env = dict(
                os.environ,
                TMPDIR=str(home),
                HOME=str(home),
                XDG_CONFIG_HOME=str(home / "config"),
                XDG_CACHE_HOME=str(root / "cache"),
                XDG_DATA_HOME=str(home / "data"),
                XDG_STATE_HOME=str(home / "state"),
                LP_NUM_THREADS="1",
                OPENBLAS_NUM_THREADS="1",
                LIBGL_ALWAYS_SOFTWARE="1",
                STAGE="3",
                FIELD=field,
                PASS_NAME=mode,
                REPORT=str(d / (mode + ".json")),
                IMAGE=str(d / (mode + ".png")),
            )
            cmd = [
                "xvfb-run",
                "-a",
                "godot",
                "--fixed-fps",
                "60",
                "--path",
                str(game),
                "--audio-driver",
                "Dummy",
                "--rendering-method",
                "gl_compatibility",
                "--resolution",
                "960x540",
                "--disable-render-loop",
                "--script",
                str(QA / "field.gd"),
                "--",
                "--stage=3",
            ]
            started = time.monotonic()
            log = d / (mode + ".log")
            with log.open("w") as stream:
                code = subprocess.run(
                    cmd, cwd=home, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=240
                ).returncode
            if (game / "art").is_dir():
                (game / "art").rename(home / "fixture")
            if not (d / (mode + ".json")).exists():
                raise RuntimeError(f"No {mode} report, inspect {log}")
            data = json.loads((d / (mode + ".json")).read_text())
            if mode == "plain":
                base = data
            record = {
                k: data[k]
                for k in (
                    "ticks",
                    "sha256",
                    "pieces",
                    "water",
                    "trace",
                    "feature_state",
                    "stray_bodies",
                    "issues",
                )
            }
            record["seconds"] = round(time.monotonic() - started, 1)
            record["warnings"] = [
                l for l in log.read_text().splitlines() if l.startswith("WARNING:")
            ]
            record["exit"] = code
            if code or "ERROR:" in log.read_text():
                record["issues"].append("script/engine error")
            if (d / (mode + ".png")).exists():
                record["png_sha256"] = sha(d / (mode + ".png"))
            if mode == "restored" and record["png_sha256"] != sha(d / "plain.png"):
                record["image_comparison"] = "pixel verification needed"
            for k in (
                "sha256",
                "pieces",
                "ticks",
                "selected",
                "camera",
                "trace",
                "events",
                "cases",
                "feature_state",
            ):
                if base[k] != data[k]:
                    record["issues"].append(k + " changed")
            summary["fields"][field][mode] = record
            if record["issues"]:
                summary["issues"].append([field, mode, record["issues"]])
            save(root / "report.json", summary)
            print(
                field,
                mode,
                record["seconds"],
                data["water"],
                data["sha256"][:12],
                record["issues"],
                flush=True,
            )
    return 1 if summary["issues"] else 0


if __name__ == "__main__":
    sys.exit(main())
