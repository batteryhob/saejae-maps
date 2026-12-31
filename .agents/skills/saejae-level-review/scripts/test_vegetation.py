"""Small placement fixtures, independent of the current production layout."""
import json
from pathlib import Path
import tempfile
import unittest

from vegetation import audit, transferred, live_rows
from trail_density import profile
from shrub_assets import check_rows


class DensityTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.areas = {m: {"walk_after": 10000} for m in "ade"}
        self.sight = {"targets": [{"map": m, "first": {"foot": [0, 0, 0]}} for m in "aade"]}
        for m in "ade":
            self.put(f"{m}/clearance.json", {"trees": []})
            self.put(f"shared/groves/{m}.json", [])
            self.put(f"shared/edge/{m}.json", {"young": [], "herbs": []})
        self.put("shared/clearance.gd", "const YOUNG_STANDS := {}")
        self.put("a/siting.json", {"trees": [["pine", 0, 0], ["pine", 30, 0]]})
        self.put("shared/groves/a.json", [[0, 0, 31, 0, 0]])
        self.put("d/field.gd", 'const STONES = ["slab"]')
        self.put("d/fall/foot.gd", "const RIM=[]")
        self.put("d/site/ledger.json", {"0,0": [["oak", 2, 0], ["slab", 3, 0]]})
        self.put("e/siting.json", {"trees": []})
        self.put("shared/edge/e.json", {"young": [["oak", 1, 1]], "herbs": [["silver_0"]]})

    def put(self, rel, data):
        path = self.root / "art" / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf-8")

    def test_burn_and_height_review(self):
        data = {"heights": {"oak_0_2": 7.5}, "trees": [
            ["oak_0_2", 1, 2, 0.4], ["oak_0_2", 3, 5, 0.7]]}
        live, small = live_rows(data, "k", 5)
        self.assertEqual(len(live), 2)
        self.assertEqual(small, [["oak_0_2", 1, 2, 0.4, 3.0]])
        with self.assertRaisesRegex(ValueError, "live roots"):
            live_rows(data, "a", 5)

    def test_move_empty_site_and_shared_d_ledger(self):
        result = audit(self.root, self.areas, self.sight, ["ade"])
        stage = result["stages"]["ade"]
        self.assertEqual((stage["sites"], stage["adults"], stage["empty_30m"]), (3, 3, 1))
        self.assertEqual(result["maps"]["a"]["median_30m"], 1)
        self.assertEqual(stage["adults_per_walk_ha"], 1)
        self.assertEqual(stage["silver_in_extra_herbs"], 1)
        self.assertEqual(result["visual_review"], "unmeasured")

    def test_missing_site_is_not_an_empty_forest(self):
        self.sight["targets"].pop()
        with self.assertRaises(ValueError):
            audit(self.root, self.areas, self.sight, ["ade"])

    def test_find_the_two_separate_shrub_paths(self):
        self.put("d/fall/foot.gd", 'const BRUSH=[\n [1.,2.,"pine",1,.21,1.,.4],\n]\n')
        result = audit(self.root, self.areas, self.sight, ["ade"])
        self.assertEqual(result["old_shrub_sources"], {"e/edge/young": 1, "d/fall/foot.gd": 1})


    def test_independent_bush_does_not_count_as_tree(self):
        self.put("shared/edge/e.json", {"young": [], "herbs": [["azalea_0"]]})
        self.assertFalse(audit(self.root, self.areas, self.sight, ["ade"])["old_shrub_sources"])
        self.put("shared/edge/e.json", {"young": [], "herbs": [["maple_2_1"]]})
        self.assertIn("e/edge/herbs", audit(self.root, self.areas, self.sight, ["ade"])["old_shrub_sources"])

    def test_move_disguised_as_adult(self):
        old = [["oak", 1, 2, .4, .11, 0]]
        self.assertEqual(transferred([["oak_0_2", 1, 2, .4], ["oak", 1, 2, 1]], old), 1)

    def test_other_d_file_inline(self):
        self.put("d/fall/bank.gd", 'var plants: Array = [[0, 2, "zelkova", 1, .2, 0, .1]]')
        issues = audit(self.root, self.areas, self.sight, ["ade"])["old_shrub_sources"]
        self.assertEqual(issues["d/fall/bank.gd"], 1)

    def test_trail_gap_crosses_edge_and_resets_at_new_line(self):
        data = profile({"a": [[-40, 0], [0, 0], [50, 0]], "b": [[50, 0], [52, 0]]},
                       [(0, 0)], [(0, 0)])
        self.assertEqual(data["beyond_sight_m"], 32)
        self.assertEqual([r["length_m"] for r in data["gaps"]], [20, 10, 2])

    def test_shrub_catalog_must_match_each_season(self):
        looks = {"maps": {"m": {"season": "winter"}}, "kinds": {"ssari": {}},
                 "seasons": {"winter": {"ssari": {"dress": "snow"}}}}
        row = ["ssari", 1, 2., 4., 1., 0., 0]
        models = {"ssari_snow_1": {}}
        self.assertEqual(check_rows([row], "m", looks, models), {"ssari": 1})
        for rows in ([], [["oak", *row[1:]]], [row, row], [["ssari", 0, *row[2:]]]):
            with self.assertRaises(ValueError):
                check_rows(rows, "m", looks, models)

    def test_incomplete_or_repeated_stage(self):
        for groups in (["ad"], ["ade", "ade"], ["add"]):
            with self.assertRaises(ValueError):
                audit(self.root, self.areas, self.sight, groups)


if __name__ == "__main__":
    unittest.main()
