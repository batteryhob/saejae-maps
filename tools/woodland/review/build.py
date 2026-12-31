"""Recreate the optional Godot review in an independent directory."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, default=Path("."))
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    source = args.game.resolve(strict=True)
    output = args.out.resolve()
    if output.exists() or output.is_relative_to(source):
        parser.error("--out must be a new directory outside the game")
    if not (source / "project.godot").is_file() or (source / "review").exists():
        parser.error("--game must be the production Godot project")

    locations = json.loads((HERE / "review/route.json").read_text())
    ids = {row[0] for row in locations}
    if len(locations) != 14 or len(ids) != 14 or {key[0] for key in ids} != set("abcdef"):
        parser.error("Expected 14 distinct locations across A–F")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        game = Path(temp) / "game"
        game.mkdir()
        for name in ("art", "fonts", "maps", "src"):
            shutil.copytree(source / name, game / name, ignore=shutil.ignore_patterns(
                ".godot", "__pycache__", "*.uid", "*.import"))
        for name in ("project.godot", "main.tscn"):
            shutil.copyfile(source / name, game / name)
        # Keep patching independent of Git worktrees. Context indentation is
        # normalized in the patch, so preserve existing shader indentation.
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env["GIT_CEILING_DIRECTORIES"] = temp
        subprocess.run(["git", "apply", "--ignore-space-change", HERE / "lighting.patch"],
                       cwd=game, check=True, env=env)
        shutil.copytree(HERE / "review", game / "review")
        shutil.copyfile(HERE / "사용법.md", game / "사용법.md")
        game.rename(output)
    print("Created Godot review:", output)


if __name__ == "__main__":
    main()
