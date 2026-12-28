"""Exercise the candidate byte comparison on small, uncommitted Git trees."""
import hashlib
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from check_candidate import verify_git_files


def digest(content):
    return hashlib.sha256(content).hexdigest()


class CandidateTests(unittest.TestCase):
    def setUp(self):
        area = tempfile.TemporaryDirectory()
        self.addCleanup(area.cleanup)
        self.repo = Path(area.name)
        # A caller's Git index must never be used by the fixture.
        isolated = patch.dict(os.environ, {k: v for k, v in os.environ.items()
                                          if not k.startswith("GIT_")}, clear=True)
        isolated.start()
        self.addCleanup(isolated.stop)
        self.git("init", "-q")
        self.base = {"main.tscn": self.add("main.tscn", b"scene"),
                     "src/main.gd": self.add("src/main.gd", b"source\n")}
        art = "art/shared/봄 재료.res"
        self.art = {art: self.add(art, b"\x00\nmesh\xff")}
        self.add("art-lab/README.md", b"not part of the game")

    def git(self, *args, data=None):
        return subprocess.check_output(["git", *args], cwd=self.repo, input=data).decode().strip()

    def add(self, name, content, mode="100644"):
        oid = self.git("hash-object", "-w", "--stdin", data=content)
        self.git("update-index", "--add", "--cacheinfo", mode, oid, name)
        return digest(content)

    def check(self):
        verify_git_files(self.repo, self.git("write-tree"), self.base, self.art)

    def test_reads_the_git_tree_not_the_worktree(self):
        (self.repo / "main.tscn").write_bytes(b"local edit")
        self.check()
        self.base["main.tscn"] = digest(b"local edit")
        with self.assertRaisesRegex(ValueError, "main.tscn"):
            self.check()

    def test_missing_and_extra_game_files(self):
        self.base["src/untracked.gd"] = digest(b"extra")
        with self.assertRaisesRegex(ValueError, "src/untracked.gd"):
            self.check()
        del self.base["src/untracked.gd"]
        self.add("pieces/e/shape.tscn", b"new collision")
        with self.assertRaisesRegex(ValueError, "pieces/e/shape.tscn"):
            self.check()

    def test_still_checks_art_bytes(self):
        self.add("art/shared/봄 재료.res", b"changed")
        with self.assertRaisesRegex(ValueError, "봄 재료.res"):
            self.check()

    def test_rejects_link_even_with_matching_bytes(self):
        self.add("main.tscn", b"scene", mode="120000")
        with self.assertRaisesRegex(ValueError, "regular file"):
            self.check()


if __name__ == "__main__":
    unittest.main()
