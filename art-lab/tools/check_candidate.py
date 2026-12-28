"""Match the candidate's game and art files to the copies used during review."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

import art_regression
from prepare import ASSETS, TOOLS
from verify import verify_inventories


def verify_git_files(repository, revision, baseline, added):
    # art-check compares commits. Also catch uncommitted inputs that were
    # copied from the designer's worktree into the reviewed game.
    git = ["git", "--no-replace-objects"]
    listing = subprocess.check_output(
        [*git, "ls-tree", "-rz", "--full-tree", revision, "--", *ASSETS, "art"], cwd=repository)
    blobs = {}
    for row in listing.split(b"\0"):
        if not row:
            continue
        meta, path = row.split(b"\t", 1)
        mode, kind, oid = meta.split()
        name = path.decode("utf-8")
        if kind != b"blob" or mode not in (b"100644", b"100755"):
            raise ValueError(f"Expected a regular file in the candidate: {name}")
        blobs[name] = oid
    expected = {**baseline, **added}
    if blobs.keys() != expected.keys():
        raise ValueError(f"Different game or art files in the candidate: {sorted(blobs.keys() ^ expected.keys())}")

    # Request object IDs, so filenames are never interpreted as batch commands.
    request = b"".join(oid + b"\n" for oid in blobs.values())
    stream = subprocess.check_output([*git, "cat-file", "--batch"], input=request, cwd=repository)
    offset = 0
    for name, oid in blobs.items():
        end = stream.index(b"\n", offset)
        actual, kind, size = stream[offset:end].split()
        start = end + 1
        finish = start + int(size)
        if (actual != oid or kind != b"blob" or stream[finish:finish+1] != b"\n" or
                hashlib.sha256(stream[start:finish]).hexdigest() != expected[name]):
            raise ValueError(f"{name} does not match the reviewed package")
        offset = finish + 1
    if offset != len(stream):
        raise ValueError("Unexpected trailing Git objects")


def verify_candidate(build, repository, base, candidate):
    manifest = verify_inventories(build)
    art_regression.validate(build)
    command = ["node", str(TOOLS / "art-check.cjs"), base, candidate]
    data = json.loads(subprocess.check_output(command, cwd=repository))
    if any(field["rebuild"] for field in data["maps"]):
        raise ValueError("Revalidate the map changes before accepting an overlay")
    added = manifest["added"]
    if set(added) != set(data["added"]):
        raise ValueError("Different file set in the candidate")
    verify_git_files(repository, data["art"], manifest["baseline"], added)
    print("MATCH", len(manifest["baseline"]), "game files and", len(added), "new art files, all SHA-256 values match")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("repository", type=Path)
    cli.add_argument("base")
    cli.add_argument("candidate")
    args = cli.parse_args()
    verify_candidate(args.prepared.resolve(strict=True), args.repository.resolve(strict=True),
                     args.base, args.candidate)
