"""Self-contained package checks. Run with python3 -B art-lab/tools/test_verify.py."""
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

from prepare import MAPS, inventory
from verify import verify_inventories, verify_package


def write(path, content="fixture"):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


class PackageTests(unittest.TestCase):
    def setUp(self):
        area = tempfile.TemporaryDirectory()
        self.addCleanup(area.cleanup)
        self.root = Path(area.name)
        self.raw = self.root / "raw"
        self.art = self.root / "overlay"
        self.game = self.root / "project"
        write(self.raw / "project.godot")
        write(self.raw / "src/main.gd")
        write(self.raw / "fonts/sample.ttf")
        for name in MAPS:
            write(self.art / f"art/{name}/ground.tscn")
        write(self.art / "art/d/d_pine1.tscn")
        write(self.art / "art/shared/ink.gdshader")
        write(self.art / "art/shared/ink.gdshader.uid", "uid://abcd\n")
        write(self.art / "art/shared/paper.png")
        write(self.art / "art/shared/paper.png.import",
              '[remap]\n[deps]\nsource_file="res://art/shared/paper.png"\n[params]\nmipmaps/generate=true\n')
        shutil.copytree(self.raw, self.game)
        shutil.copytree(self.art, self.game, dirs_exist_ok=True)
        self.manifest = {"mode": "study", "seasons": MAPS.copy(),
                         "baseline": inventory(self.raw), "added": inventory(self.art)}
        self.save()

    def save(self):
        write(self.root / "manifest.json", json.dumps(self.manifest))

    def test_imported_copies(self):
        for tree in (self.game, self.raw):
            write(tree / ".godot/imported/cache.ctex")
            write(tree / "src/main.gd.uid", "uid://2a7b\n")
            write(tree / "fonts/sample.ttf.import",
                  '[remap]\n[deps]\nsource_file="res://fonts/sample.ttf"\n')
        self.assertEqual(verify_inventories(self.root), self.manifest)

    def test_rejects_unexpected_files_and_orphan_sidecars(self):
        for tree, rel in [(self.game, "art/d/extra.gd"), (self.raw, "src/extra.gd"),
                          (self.game, "art/.godot/extra.tscn"), (self.art, ".godot/cache"),
                          (self.art, "art/shared/paper.png.uid"), (self.raw, "missing.png.import"),
                          (self.game, "src/main.gd.uid"), (self.raw, "fonts/sample.ttf.import")]:
            with self.subTest(root=tree.name, rel=rel):
                path = tree / rel
                write(path)
                with self.assertRaisesRegex(ValueError, "Unexpected file"):
                    verify_inventories(self.root)
                path.unlink()

    def test_manifested_files_always_checked(self):
        for tree, rel in [(self.raw, "src/main.gd"), (self.game, "project.godot"),
                          (self.art, "art/a/ground.tscn"), (self.game, "art/shared/paper.png.import"),
                          (self.game, "art/shared/ink.gdshader.uid")]:
            with self.subTest(root=tree.name, rel=rel):
                path = tree / rel
                content = path.read_bytes()
                path.unlink()
                with self.assertRaisesRegex(ValueError, "Missing files"):
                    verify_inventories(self.root)
                path.write_bytes(content + b"\n")
                with self.assertRaisesRegex(ValueError, "Changed file"):
                    verify_inventories(self.root)
                path.write_bytes(content)

    def test_rejects_links_even_with_identical_contents(self):
        file = self.game / "src/main.gd"
        file.unlink()
        file.symlink_to(self.raw / "src/main.gd")
        with self.assertRaisesRegex(ValueError, "symlink"):
            verify_inventories(self.root)

    def test_season_boundary(self):
        with self.assertRaisesRegex(ValueError, "Expected painted"):
            verify_package(self.root, "painted")
        self.manifest["seasons"]["a"] = "spring"
        self.save()
        with self.assertRaisesRegex(ValueError, "seasons"):
            verify_inventories(self.root)

    def test_study_checks_six_maps_and_pine_fallback_then_lod(self):
        pine = self.game / "art/d/d_pine1.tscn"
        calls = []

        def fake_sample(project, home, name, mode):
            calls.append((name, mode, pine.exists()))
            return {"digest": name, "shapes": 1, "season": MAPS[name]}

        with patch("verify.sample", fake_sample), patch("verify.godot", return_value="LOD errors=0") as lod, \
                patch("builtins.print"):
            verify_package(self.root, "study")
            lod.assert_called_once()
        expected = [(name, mode, True) for name in MAPS for mode in ("raw", "study")]
        self.assertEqual(calls, expected + [("d", "study", False)])
        self.assertTrue(pine.is_file())

    def test_change_during_verification_does_not_get_a_report(self):
        def fake_sample(project, home, name, mode):
            if project == self.game:
                write(self.game / "src/main.gd", "unexpected change")
            return {"digest": name, "shapes": 1, "season": MAPS[name]}

        with patch("verify.sample", fake_sample), patch("verify.godot", return_value="LOD errors=0"), \
                patch("builtins.print"), self.assertRaisesRegex(ValueError, "Changed file"):
            verify_package(self.root, "study")
        self.assertFalse((self.root / "checks.json").exists())


if __name__ == "__main__":
    unittest.main()
