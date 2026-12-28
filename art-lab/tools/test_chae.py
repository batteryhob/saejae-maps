"""Surface study checks, independent of a GPU and optional image review tools."""

import re
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import lookdev
from compare_looks import chae_recipe, run
from lookdev import chae
from prepare import RUNTIME
from test_lookdev import tree


def fixture(root, study):
    art = tree(root, study)
    shutil.copyfile(RUNTIME / "field.gd", art / "d/field.gd")
    lookdev.install(art)
    return art


def sources(art):
    return {f.relative_to(art): f.read_text() for f in art.rglob("*")
            if f.suffix in (".gdshader", ".gdshaderinc", ".gd")}


class ChaeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_pinned_study_matches_trial_and_only_active_hosts_bind(self):
        for study in (False, True):
            with self.subTest(study=study):
                art = fixture(self.root / f"pin{study}", study)
                trial = fixture(self.root / f"trial{study}", study)
                initial = sources(art)
                chae.install(art)
                chae.install(trial, trials=True)
                pinned, tests = sources(art), sources(trial)
                self.assertEqual(pinned.keys(), tests.keys())
                bindings = set()
                for path, code in tests.items():
                    for group, value in zip(chae.GROUPS, chae.SELECTED):
                        code = code.replace(
                            f"global uniform int wash_{group};", f"const int wash_{group} = {value};"
                        )
                    self.assertEqual(pinned[path], code, path)
                    if "contact.res" in code:
                        bindings.add(str(path))
                        self.assertEqual(code.count('set_shader_parameter("root_mask"'), 1)
                    if initial.get(path) != code and path.suffix != ".gd":
                        for token in ("global uniform", "SCREEN_UV", "hint_screen_texture"):
                            self.assertNotIn(token, code, path)
                expected = {"d/field.gd"}
                if study:
                    expected.add("shared/season/grove.gd")
                self.assertEqual(bindings, expected)
                for group, value in zip(chae.GROUPS, chae.SELECTED):
                    line = f"const int wash_{group} = {value};"
                    self.assertEqual(sum(text.count(line) for text in pinned.values()), 1)
                with self.assertRaisesRegex(ValueError, "Already installed"):
                    chae.install(art)

    def test_capture_and_negative_controls(self):
        for series in ("sweep", "pair", "pan", "drift", "wind"):
            plan = chae_recipe("d", series)
            self.assertEqual(plan["palette"], "chae")
            cases = dict(plan["variants"])
            self.assertEqual(cases.pop("same"), cases["ref"])
            self.assertEqual(cases["pick"], chae.SELECTED)
            self.assertEqual(len(set(cases.values())), len(cases))
            self.assertEqual(cases["ref"], "00000")
        for code in ("111", "112121", "90000", "000x0"):
            with self.assertRaises(ValueError):
                chae.install(self.root, code)

    def test_classic_crown_is_unchanged_with_switch_off(self):
        # Changes outside the three new branches would invalidate the control.
        classic = (RUNTIME / "lookdev/crown.gdshaderinc").read_text()
        study = (chae.SOURCE / "crown.gdshaderinc").read_text()
        base, updates = re.subn(r"^    if\(wash_crown>0\)\{.*?^    \}\n", "", study, flags=re.MULTILINE | re.DOTALL)
        self.assertEqual(updates, 3)
        self.assertEqual(base, classic)
        with self.assertRaisesRegex(ValueError, "classic materials"):
            chae.install(tree(self.root))

    def test_drift_and_turn_are_different_camera_inputs(self):
        drift = chae_recipe("d", "drift")
        turn = chae_recipe("d", "pan")
        self.assertLess(0.2, drift["pan"])
        self.assertLess(drift["pan"], turn["pan"])
        self.assertEqual(drift["sites"], turn["sites"])

    def test_invalid_probes_stop_before_building(self):
        for names, series, palette in [(["d", "d"], "pair", "chae"), (["a"], "pan", "chae"),
                                       (["d"], "drift", "classic")]:
            with self.assertRaises(ValueError):
                run(self.root / "source", self.root / "output", names, series, palette)
            self.assertFalse((self.root / "output").exists())

    def test_contact_bake_checks_result_and_refuses_stale_masks(self):
        art = self.root / "art"
        (art / "d").mkdir(parents=True)
        args = self.root, art, self.root, ["d"]
        with patch("builtins.print"):
            with self.assertRaisesRegex(ValueError, "missing contact"):
                chae.masks(*args, lambda *a: "CONTACT d test")

            def bake(*call):
                self.assertEqual(call[-3], "d")
                call[-1].write_bytes(b"mask")
                return "CONTACT d test"

            chae.masks(*args, bake)
            with self.assertRaisesRegex(ValueError, "fresh contact"):
                chae.masks(*args, bake)


if __name__ == "__main__":
    unittest.main()
