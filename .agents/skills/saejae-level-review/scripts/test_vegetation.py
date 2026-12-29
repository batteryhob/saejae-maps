"""Small placement fixtures, independent of the current production layout."""
import json
from pathlib import Path
import tempfile
import unittest

from vegetation import audit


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
        self.put("d/site/ledger.json", {"0,0": [["oak", 2, 0], ["slab", 3, 0]]})
        self.put("e/siting.json", {"trees": []})
        self.put("shared/edge/e.json", {"young": [["oak", 1, 1]], "herbs": [["silver_0"]]})

    def put(self, rel, data):
        path = self.root / "art" / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf-8")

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

    def test_incomplete_or_repeated_stage(self):
        for groups in (["ad"], ["ade", "ade"], ["add"]):
            with self.assertRaises(ValueError):
                audit(self.root, self.areas, self.sight, groups)


if __name__ == "__main__":
    unittest.main()
