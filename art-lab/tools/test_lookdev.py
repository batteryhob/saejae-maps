"""Regression tests for the original, trial-only and pinned shader paths."""

import hashlib
import json
from pathlib import Path
import re
import tempfile
import unittest

import lookdev
from lookdev import review
from compare_looks import recipe, check_images
from prepare import KIT, build_surface, relocate_text


def tree(out, study=True):
    # The same shader source and order that the two actual packages use.
    art = out / "art"
    (art / "shared").mkdir(parents=True)
    kit = KIT / "patch/art"
    for src in (kit / "d").rglob("*.gdshader*"):
        if src.suffix not in (".gdshader", ".gdshaderinc"):
            continue
        path = art / src.relative_to(kit)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(relocate_text(src.read_text()))
    build_surface(out, study)
    return art


def contents(folder):
    return {
        path.relative_to(folder): path.read_text()
        for path in folder.rglob("*.gdshader*")
        if path.is_file()
    }


class ArtTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_pinned_is_the_tested_material(self):
        for study in (False, True):
            with self.subTest(study=study):
                art = tree(self.root / f"pinned{study}", study)
                trial = tree(self.root / f"trial{study}", study)
                original = contents(art)
                lookdev.install(art, lookdev.PREVIOUS)
                self.assertEqual(original, contents(art))
                lookdev.install(art)
                lookdev.install(trial, trials=True)
                pinned, tests = contents(art), contents(trial)
                self.assertEqual(pinned.keys(), tests.keys())
                for path, code in tests.items():
                    for group, value in zip(lookdev.GROUPS, lookdev.SELECTED):
                        code = code.replace(
                            f"global uniform int look_{group};", f"const int look_{group} = {value};"
                        )
                    self.assertEqual(code, pinned[path], path)
                    if original.get(path) != code:
                        self.assertNotIn("SCREEN_UV", code)
                        self.assertNotIn("hint_screen_texture", code)
                        self.assertNotIn("global uniform", code)
                with self.assertRaises(ValueError):
                    lookdev.install(art)

    def test_supported_levels_and_guard(self):
        cases = recipe("d", "sweep")["variants"]
        self.assertEqual(len(set(x[1] for x in cases)), sum(lookdev.LEVELS) + 2)
        for tag, code in cases:
            art = tree(self.root / tag)
            lookdev.install(art, code)
            for i, key in enumerate(lookdev.GROUPS):
                found = {
                    int(v)
                    for text in contents(art).values()
                    for v in re.findall(r"const int look_" + key + r" = (\d);", text)
                }
                self.assertEqual(found, {int(code[i])} if code[i] != "0" else set())
        for bad in ("22", "432122", "200330", "XYZ123"):
            with self.assertRaises(ValueError):
                lookdev.install(self.root, bad)

    def test_trial_labels_and_movement_controls(self):
        plan = dict(recipe("d", "sweep")["variants"])
        self.assertEqual(tuple(g[0] for g in review.TRIALS), lookdev.GROUPS)
        self.assertEqual(tuple(len(g[4]) for g in review.TRIALS), lookdev.LEVELS)
        for col, group in enumerate(review.TRIALS):
            for level, (key, _, _) in enumerate(group[4], 1):
                expected = list(lookdev.PREVIOUS)
                expected[col] = str(level)
                self.assertEqual(plan[key], "".join(expected))
        for mode, frames in (("wind", 8), ("pan", 14)):
            probe = recipe("d", mode)
            self.assertEqual(probe["frames"], frames)
            self.assertEqual(
                [x[1] for x in probe["variants"]],
                [lookdev.PREVIOUS, lookdev.FIRST_PASS, lookdev.SELECTED, lookdev.PREVIOUS],
            )
            with self.assertRaises(ValueError):
                recipe("a", mode)

    def test_review_record(self):
        folder = KIT.parent / "review/lookdev"
        frames = json.loads((folder / "frames.json").read_text())
        self.assertEqual(frames["selection"], lookdev.SELECTED)
        self.assertEqual(len(frames["trials"]), sum(lookdev.LEVELS))
        self.assertEqual(set(frames["main"]), set(review.CAPTIONS))
        for v in frames["main"].values():
            self.assertEqual(v["ref"], v["same"])
            self.assertNotEqual(v["ref"], v["pick"])
        rows = review.movement_stats(folder / "motion.json", folder / "pan.json")
        self.assertEqual(len(rows), 6)

    def test_a_a_control_and_variant(self):
        plan = recipe("e", "pair")
        files = [self.root / ("e-road209-" + tag + ".png") for tag, _ in plan["variants"]]
        for path in files:
            path.write_bytes(b"same")
        with self.assertRaisesRegex(ValueError, "no visible effect"):
            check_images(self.root, "e", plan)
        files[1].write_bytes(b"pick")
        self.assertEqual(
            check_images(self.root, "e", plan)["road209"]["pick"], hashlib.sha256(b"pick").hexdigest()
        )
        files[2].write_bytes(b"stale")
        with self.assertRaisesRegex(ValueError, "drift"):
            check_images(self.root, "e", plan)


if __name__ == "__main__":
    unittest.main()
