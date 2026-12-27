"""Check the staged tree's actual bytes and destinations against the approved overlay."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from prepare import TOOLS
from verify import verify_inventories


def verify_candidate(build, repository, base, candidate):
    manifest = verify_inventories(build)
    command = ["node", str(TOOLS / "art-check.cjs"), base, candidate]
    data = json.loads(subprocess.check_output(command, cwd=repository))
    if any(field["rebuild"] for field in data["maps"]):
        raise ValueError("Revalidate the map changes before accepting an overlay")
    added = manifest["added"]
    if set(added) != set(data["added"]):
        raise ValueError("Different file set in the candidate")
    # --batch reads committed blobs without the checkout's filters or untracked files.
    if any(re.search(r"[\r\n\x00]", path) for path in added):
        raise ValueError("Invalid candidate path")
    sha = data["art"]
    request = "".join(f"{sha}:{path}\n" for path in added)
    stream = subprocess.check_output(["git", "--no-replace-objects", "cat-file", "--batch"],
                                     input=request.encode(), cwd=repository)
    offset = 0
    for name, expected in added.items():
        end = stream.index(b"\n", offset)
        _, kind, size = stream[offset:end].split()
        start = end + 1
        finish = start + int(size)
        if (kind != b"blob" or stream[finish:finish+1] != b"\n" or
                hashlib.sha256(stream[start:finish]).hexdigest() != expected):
            raise ValueError(f"{name} does not match the reviewed art")
        offset = finish + 1
    if offset != len(stream):
        raise ValueError("Unexpected trailing Git objects")
    print("MATCH", len(added), "new regular files, all SHA-256 values match")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("prepared", type=Path)
    cli.add_argument("repository", type=Path)
    cli.add_argument("base")
    cli.add_argument("candidate")
    args = cli.parse_args()
    verify_candidate(args.prepared.resolve(strict=True), args.repository.resolve(strict=True),
                     args.base, args.candidate)
