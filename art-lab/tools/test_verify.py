"""Self-contained package checks. Run with python3 -B art-lab/tools/test_verify.py."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from placement import EXPECTED_FLORA
from prepare import MAPS, check_registry, digest, inventory
from verify import check_streaming, verify_inventories, verify_package


def write(path, content="fixture"):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def stream_result(name, stable=True):
    entry = {"map": name, "stable_window": stable, "inherited_d_site": False, "herb_materials": 1}
    return "CACHE_CHECK " + json.dumps(entry)


STREAM_LOG = "\n".join(stream_result(name) for name in "efcba")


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
        self.reports = {}
        for name, species in EXPECTED_FLORA.items():
            write(self.art / f"art/{name}/clearance.json",
                  json.dumps({"trees": [], "stones": [], "meadow": [], "flora": {}}))
            groups = {k: {"roots": 2, "mid": int(k != "berry"), "special": int(name in "abd")} for k in species}
            meadow = {"tufts": 10, "silver": 0, "special": 0, "tiles": 1}
            wood = {"roots": 1, "models": 1, "stones": 1, "fixedMeshes": 1}
            empty = {"flaggedByPass": [0, 0], "contacts": {"root": 0, "body": 0, "wall": 0},
                     "excluded": 0, "relocated": 0}
            self.reports[name] = {
                "before": wood, "after": wood, "flaggedByPass": [0],
                "reoriented": 0, "resized": 0, "excluded": 0,
                "meadow": dict(**empty, before=meadow, after=meadow, seated=0),
                "flora": dict(**empty, before=groups, after=groups),
            }
        shutil.copytree(self.raw, self.game)
        shutil.copytree(self.art, self.game, dirs_exist_ok=True)
        self.manifest = {"mode": "study", "seasons": MAPS.copy(),
                         "baseline": inventory(self.raw), "added": inventory(self.art)}
        self.save_report()

    def save_report(self):
        report = self.root / "placement.json"
        write(report, json.dumps(self.reports))
        self.manifest["placementSha256"] = digest(report)
        self.save()

    def save(self):
        write(self.root / "manifest.json", json.dumps(self.manifest))

    def test_future_and_unlisted_maps_block_release(self):
        for name in MAPS:
            write(self.raw / f"maps/{name}.tscn")
            write(self.raw / f"maps/{name}_data.gd")
        stages = self.raw / "src/journey.gd"
        write(stages, 'const STAGES := {1: ["a", "b", "c"], 2: ["d", "e", "f"]} # note')
        check_registry(self.raw)
        with patch.dict(MAPS, {"c": "spring"}):
            with self.assertRaisesRegex(ValueError, "unexpected seasons"):
                check_registry(self.raw)
        write(self.raw / "maps/g.tscn")
        with self.assertRaisesRegex(ValueError, "Unregistered map"):
            check_registry(self.raw)
        write(self.raw / "maps/g_data.gd")
        write(stages, stages.read_text().replace("}", ', 3: ["g"]}'))
        with self.assertRaisesRegex(ValueError, "Unregistered map"):
            check_registry(self.raw)

    def test_requires_both_file_inventories(self):
        for side in ("baseline", "added"):
            for bad in (None, {}, []):
                with self.subTest(side=side, bad=bad), patch.dict(self.manifest, {side: bad}):
                    self.save()
                    with self.assertRaisesRegex(ValueError, "package inventories"):
                        verify_inventories(self.root)

    def test_changed_or_missing_placement_report(self):
        path = self.root / "placement.json"
        for changed in (False, True):
            path.unlink()
            if changed:
                write(path, "{}")
            with self.assertRaisesRegex(ValueError, "placement.json"):
                verify_inventories(self.root)
            self.save_report()
        del self.reports["f"]
        self.save_report()
        with self.assertRaisesRegex(ValueError, "maps"):
            verify_inventories(self.root)

    def test_rejects_residuals_and_counts_even_with_matching_hash(self):
        record = self.reports["d"]
        for layer in (record, record["meadow"], record["flora"]):
            layer["flaggedByPass"][-1] = 1
            self.save_report()
            with self.assertRaisesRegex(ValueError, "unresolved"):
                verify_inventories(self.root)
            layer["flaggedByPass"][-1] = 0
        record["flora"]["relocated"] = 1
        self.save_report()
        with self.assertRaisesRegex(ValueError, "counts disagree"):
            verify_inventories(self.root)

    def test_only_the_expected_placements_for_each_mode(self):
        for mode, keep in (("painted", {"d"}), ("foundation", set())):
            self.manifest["mode"] = mode
            self.save()
            with self.assertRaisesRegex(ValueError, "clearance plans"):
                verify_inventories(self.root)
            for name in set(self.reports) - keep:
                del self.reports[name]
                for folder in (self.game, self.art):
                    (folder / f"art/{name}/clearance.json").unlink()
            self.manifest["added"] = inventory(self.art)
            if keep:
                self.save_report()
            else:
                (self.root / "placement.json").unlink()
                del self.manifest["placementSha256"]
                self.save()
            verify_inventories(self.root)

    def test_study_checks_contact_coverage_even_with_matching_hashes(self):
        for name in MAPS:
            for folder in (self.game, self.art):
                write(folder / f"art/{name}/contact.res", "contact-"+name)
        self.manifest["added"] = inventory(self.art)
        self.save()
        with self.assertRaisesRegex(ValueError, "contact masks"):
            verify_inventories(self.root)
        for folder in (self.game, self.art):
            write(folder / "art/shared/season/ridge.gdshaderinc")
        for missing in (True, False):
            for folder in (self.game, self.art):
                for name in MAPS:
                    if missing and name == "f":
                        continue
                    subdir = "d/site" if name == "d" else name
                    write(folder / f"art/{subdir}/wash.res", "wash-"+("e" if name == "f" else name))
            self.manifest["added"] = inventory(self.art)
            self.save()
            with self.assertRaisesRegex(ValueError, "exposure masks"):
                verify_inventories(self.root)
        for folder in (self.game, self.art):
            write(folder / "art/f/wash.res", "wash-f")
        self.manifest["added"] = inventory(self.art)
        self.save()
        verify_inventories(self.root)
        for folder in (self.game, self.art):
            (folder / "art/d/contact.res").unlink()
        self.manifest["added"] = inventory(self.art)
        self.save()
        with self.assertRaisesRegex(ValueError, "contact masks"):
            verify_inventories(self.root)

    def test_failure_does_not_leave_old_success(self):
        write(self.root / "checks.json", "old success")
        write(self.root / "placement.json", "changed")
        with self.assertRaisesRegex(ValueError, "placement.json"):
            verify_package(self.root)
        self.assertFalse((self.root / "checks.json").exists())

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

    def test_streaming_requires_every_neighbor_once(self):
        for log in ("", STREAM_LOG + "\n" + stream_result("b"), STREAM_LOG.replace("true", "false")):
            with patch("verify.godot", return_value=log), self.assertRaisesRegex(ValueError, "unstable"):
                check_streaming(self.game, self.root)

    def test_study_checks_six_maps_and_pine_fallback_then_lod(self):
        pine = self.game / "art/d/d_pine1.tscn"
        calls = []

        def fake_sample(project, home, name, mode):
            calls.append((name, mode, pine.exists()))
            return {"digest": name, "shapes": 1, "season": MAPS[name]}

        with patch("art_regression.validate"), patch("sight.check", return_value={}) as camera, \
                patch("verify.sample", fake_sample), patch("verify.godot", side_effect=["WATER REGRESSION OK", "LOD errors=0", STREAM_LOG]) as probes, \
                patch("builtins.print"):
            verify_package(self.root, "study")
            self.assertEqual([call.args[-1].name for call in probes.call_args_list], ["water_regression.gd", "check.gd", "check_season_cache.gd"])
            self.assertEqual([call.args[-1] for call in camera.call_args_list], list(MAPS))
        expected = [(name, mode, True) for name in MAPS for mode in ("raw", "study")]
        self.assertEqual(calls, expected + [("d", "study", False)])
        self.assertTrue(pine.is_file())

    def test_change_during_verification_does_not_get_a_report(self):
        def fake_sample(project, home, name, mode):
            if project == self.game:
                write(self.game / "src/main.gd", "unexpected change")
            return {"digest": name, "shapes": 1, "season": MAPS[name]}

        with patch("art_regression.validate"), patch("sight.check", return_value={}) as camera, \
                patch("verify.sample", fake_sample), patch("verify.godot", side_effect=["WATER REGRESSION OK", "LOD errors=0", STREAM_LOG]), \
                patch("builtins.print"), self.assertRaisesRegex(ValueError, "Changed file"):
            verify_package(self.root, "study")
        self.assertFalse((self.root / "checks.json").exists())


if __name__ == "__main__":
    unittest.main()
