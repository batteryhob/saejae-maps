import json
from pathlib import Path
import tempfile
import unittest

from shrub_assets import observed
from sight_pairs import recheck, load, regressed
from view_pairs import check


class SeasonalViews(unittest.TestCase):
    def test_new_turn_even_if_total_is_constant(self):
        same_total = dict(count={"clear": 1, "turn": 1},
                          changes={"g_b1-g_f1": ["clear", "turn"], "n_a": ["turn", "clear"]})
        self.assertTrue(regressed(same_total))
        self.assertFalse(regressed(dict(same_total, changes={"n_a": ["turn", "clear"]})))
        self.assertFalse(regressed(dict(same_total, changes={})))
        self.assertTrue(regressed(dict(count={"blocked": 1}, changes={})))

    def test_partial_occlusion(self):
        for share, needed in ((0.51, True), (0.599, True), (0.6, False)):
            self.assertEqual(recheck({"window": "crop"},
                {"verdict": "clear", "first": {"keep": share}}), needed)
        self.assertTrue(recheck({"window": "full"}, {"verdict": "clear"}))

    def test_truncated_log(self):
        with tempfile.TemporaryDirectory() as name:
            path = Path(name)
            (path/"l").mkdir()
            (path/"l.log").write_text("THICKET l ...")
            (path/"l/l-glsight.json").write_text(json.dumps(
                dict(map="l", frame=[128, 128], pairs=[])))
            with self.assertRaisesRegex(ValueError, "incomplete"):
                load(path, "l", [128, 128])

    def test_rotated(self):
        plan = dict(id="d-clue", x=1, z=2, pitch_deg=-8, yaw_deg=-4)
        shot = dict(plan, field="d", on_floor=True, drift_m=0.01,
                    requested=[1, 0, 2], targets=[], yaw_deg=356)
        check("d", plan, shot)
        with self.assertRaisesRegex(ValueError, "angle"):
            check("d", plan, dict(shot, yaw_deg=350))

    def test_ash_replaces_shrubs_only_in_burn(self):
        with tempfile.TemporaryDirectory() as name:
            path = Path(name)
            for group in ("abc", "def", "ghi", "jkl", "mno"):
                (path/(group+".log")).touch()
            line = 'THICKET l 1 shrubs {"tan":1} startup_ms=52'
            (path/"jkl.log").write_text(line)
            self.assertEqual(observed({"l": {"ssari": 1}}, path)["l"]["tan"], 1)
            (path/"abc.log").write_text(line.replace("l ", "a "))
            with self.assertRaisesRegex(ValueError, "unexpected"):
                observed({"l": {"ssari": 1}, "a": {"ssari": 1}}, path)


if __name__ == "__main__":
    unittest.main()
