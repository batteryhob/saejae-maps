"""Add camera shortcuts to an isolated copy without touching any game files."""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / ".agents/skills/saejae-level-review/scripts"))
from runtime_files import copy_game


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
        copy_game(source, game)
        (game / "review").mkdir()
        for name in ("override.cfg", "review/review.gd", "review/route.json", "사용법.md"):
            shutil.copyfile(HERE / name, game / name)
        game.rename(output)
    print("Created Godot review:", output)


if __name__ == "__main__":
    main()
