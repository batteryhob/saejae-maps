"""List or copy the player-facing files from an unmodified Git checkout before Godot import."""

from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path
import json
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".agents/skills/saejae-level-review/scripts"))
from runtime_files import RUNTIME, BUILDINGS, extracted_texture, player_file
from stage import fingerprint, require
from runtime_zip import check_snapshot, verify_package
from seasonal_play import sources


def inventory():
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()

    require(not git("status", "--porcelain", "--untracked-files=all", "--", *RUNTIME), "Commit game files first")
    result = {}
    for name in git("ls-files", "--", *RUNTIME).splitlines():
        p = Path(name)
        if not player_file(p, ROOT):
            continue
        file = ROOT / p
        require(file.is_file() and not file.is_symlink(), name)
        result[name] = sha256(file.read_bytes()).hexdigest()
    for key in ["project.godot", "main.tscn", "fonts/OFL.txt", "jeongja/stroke.png.import", "jeongja/sites.json"]:
        require(key in result, "Missing " + key)
    for key in (*BUILDINGS, "pieces"):
        require(any(name.startswith(key + "/") for name in result), "No files in " + key)
    return result


def check_tree(folder, files):
    # Compare every original byte, including import settings in the source distribution.
    for name, digest in files.items():
        path = folder / name
        require(path.is_file() and not path.is_symlink() and sha256(path.read_bytes()).hexdigest() == digest,
                f"Changed or missing source: {name}")
    for part in RUNTIME:
        for path in (folder / part).rglob("*"):
            key = path.relative_to(folder).as_posix()
            if key in files or not path.is_file() or path.suffix == ".uid":
                continue
            if path.suffix == ".import":
                source = path.with_suffix("")
                if source.is_file() and (source.suffix in {".glb", ".ttf"} or extracted_texture(source)):
                    continue
            if part in BUILDINGS and extracted_texture(path):
                continue
            raise ValueError(f"Unexpected runtime file: {key}")


def main():
    parser = ArgumentParser()
    parser.add_argument("--copy", type=Path, help="empty destination outside the repository")
    parser.add_argument("--zip", type=Path, help="downloaded runtime archive to verify")
    parser.add_argument("--qa", type=Path, help="frozen QA evidence/sources.json to match before delivery")
    parser.add_argument("--check-tree", type=Path, help="recheck the player copy after importing or testing")
    args = parser.parse_args()
    files = inventory()
    if args.qa:
        check_snapshot(args.qa, files)
        print("QA MATCH", args.qa, file=sys.stderr)
    if args.copy:
        require(not args.copy.resolve().is_relative_to(ROOT), "Destination must be external")
        args.copy.mkdir(parents=True, exist_ok=False)
        for key, digest in files.items():
            dest = args.copy / key
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / key, dest)
            require(sha256(dest.read_bytes()).hexdigest() == digest, key)
        print("runtime", sources(args.copy), file=sys.stderr)
    if args.check_tree:
        check_tree(args.check_tree, files)
    print("inventory", len(files), fingerprint(files), file=sys.stderr)
    if args.zip:
        verify_package(args.zip, files)
    print(json.dumps(files, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
