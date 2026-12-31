"""Build or verify a Godot source ZIP against an independently recorded runtime.

Run at the project root. Only the exact previously measured inventory is packaged.
A GitHub source ZIP may wrap those same files in a single directory.
"""
import argparse
from hashlib import sha256
import json
from pathlib import Path, PurePosixPath
from stat import S_ISLNK
from zipfile import BadZipFile, ZipFile, ZipInfo, ZIP_DEFLATED

from stage import RUNTIME, files, fingerprint, require


def check_snapshot(qa, source):
    """Compare player files before import. QA scripts, editor files and test scenes are excluded."""
    snapshot = json.loads(qa.read_text(encoding="utf-8"))
    require(snapshot.get("ready") is True and snapshot.get("runtime") == fingerprint(source)
            and snapshot.get("files") == len(source), "Runtime differs from completed QA launch.")


def measured(survey, qa=None):
    source = files(RUNTIME)
    record = json.loads(survey.read_text(encoding="utf-8"))
    require("partial" not in record, "An interim --maps record cannot back a handoff. Measure every map.")
    require(source == record["inputs"] and fingerprint(source) == record["runtime"],
            "Runtime differs from survey. Measure and inspect the new inventory first.")
    if qa is not None:
        check_snapshot(qa, source)
    for key in ("project.godot", "main.tscn", "src/map_root.gd"):
        require(key in source, "Missing " + key)
    if "fonts/NanumGothic-Bold.ttf" in source:
        require("fonts/OFL.txt" in source, "Missing font license")
    for name in source:
        path = Path(name)
        require(not any(p.is_symlink() for p in (path, *path.parents)), "Linked source: " + name)
        require(not any(part.startswith(".") and part != ".gdignore" for part in path.parts)
                and path.suffix.lower() not in {".log", ".bak", ".tmp", ".zip", ".old"},
                "Review unexpected runtime file: " + name)
    return source


def write_package(dest, source):
    require(not dest.resolve().is_relative_to(Path.cwd()), "Choose an output outside the project")
    require(dest.suffix.lower() == ".zip", "Expected .zip")
    with ZipFile(dest, "x") as archive:
        for name, digest in sorted(source.items()):
            data = Path(name).read_bytes()
            require(sha256(data).hexdigest() == digest, "Changed during packaging: " + name)
            entry = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)


def verify_package(dest, source):
    with ZipFile(dest) as archive:
        entries = archive.infolist()
        roots = [e.filename for e in entries if PurePosixPath(e.filename).name == "project.godot"]
        require(len(roots) == 1, "Missing or duplicate project root")
        prefix = roots[0].removesuffix("project.godot")
        require(prefix.count("/") <= 1, "Unexpected project nesting")
        seen = set()
        for item in entries:
            name = item.filename
            full = PurePosixPath(name)
            require(not full.is_absolute() and ".." not in full.parts and "\\" not in name
                    and not S_ISLNK(item.external_attr >> 16) and name.startswith(prefix),
                    "Unsafe ZIP path: " + name)
            if item.is_dir():
                require(any((prefix + key).startswith(name) for key in source), "Extra folder: " + name)
                continue
            key = name[len(prefix):]
            require(key in source and key not in seen, "Unexpected or duplicate entry: " + name)
            require(item.file_size == Path(key).stat().st_size
                    and sha256(archive.read(item)).hexdigest() == source[key], "File mismatch: " + name)
            seen.add(key)
        require(seen == set(source), "Missing files: " + str(sorted(set(source) - seen)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("survey", type=Path, help="Space measurement with inputs and runtime")
    parser.add_argument("--qa", type=Path, help="Compare to the frozen QA evidence/sources.json before handoff")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--out", type=Path, help="New ZIP path outside project")
    mode.add_argument("--check", type=Path, help="Downloaded ZIP")
    args = parser.parse_args()
    source = measured(args.survey, args.qa)
    dest = args.out or args.check
    if args.out:
        write_package(dest, source)
    verify_package(dest, source)
    print(json.dumps({"runtime": fingerprint(source), "files": len(source), "qa_matched": args.qa is not None,
                      "zip_bytes": dest.stat().st_size, "zip_sha256": sha256(dest.read_bytes()).hexdigest()}))


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, BadZipFile) as exc:
        raise SystemExit("STOP: " + str(exc))
