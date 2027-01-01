"""python3 -B tools/woodland/audit/test_census.py"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import census
import omit


class CensusTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.game = Path(folder.name)
        edge = self.game / "art/shared/edge"
        edge.mkdir(parents=True)
        herbs = [["grass_0", x, 1, 0, 1, 0] for x in (1, 2, 3, 4, 5, 11)]
        (edge / "a.json").write_text(json.dumps({"herbs": herbs}))
        self.meta = {"tiles": [[0, 0]], "edge_changes": {
            "1": {"reason": "burn"},
            "2": {"reason": "clearance"},
            "3": {"reason": "footprint", "owner": "Props/BOSS/Skin"},
            "4": {"reason": "moved", "target": [6, 1, 0]},
        }}

    def check_rows(self, *plants):
        names = np.array([name for name, *_ in plants])
        at = np.array([p for _, *p in plants])
        return census.planned(self.game, "a", self.meta, {"name": names, "at": at})

    def test_only_surveyed_rows_and_real_filter_results(self):
        count, gaps = self.check_rows(("grass", 1, 1, 0), ("grass", 6, 1, 0))
        self.assertEqual(count, dict(all=6, due=5, burn=1, clearance=1, footprint=1, moved=1,
                                     owners={"Props/BOSS/Skin": 1}, gone=0, unexpected=0))
        self.assertEqual(gaps, [])

    def test_wrong_height_species_old_position_and_blocked_plant(self):
        count, gaps = self.check_rows(("grass", 1, 2, 0), ("fern", 1, 1, 0),
                                      ("grass", 5, 1, 0), ("grass", 4, 1, 0))
        self.assertEqual((count["gone"], count["unexpected"]), (2, 1))
        self.assertEqual([row[2] for row in gaps], [1, 4, 6])

    def test_unknown_or_unsurveyed_filter_is_an_error(self):
        for index, reason in (("0", "other"), ("5", "burn")):
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.meta["edge_changes"] = {index: {"reason": reason}}
                self.check_rows(("grass", 1, 1, 0))

    def test_unclassified_shrine_mesh_still_fails(self):
        prop = {"class": "MultiMeshInstance3D", "tall": 0.27, "where": "Pieces/ground/Skin/Shrines/a",
                "shader": "res://art/d/stone/stone.gdshader"}
        maps = {"a": {"kinds": {k: {"count": 1} for k in census.PLAN},
                      "twice": dict(same=0, pops=0, unseen=0), "rows": dict(gone=0, unexpected=0),
                      "others": [dict(prop, shrine_pads=True), prop]}}
        self.assertEqual(len(census.doubts(maps)), 1)

    def test_companion_rejects_mismatched_runtime_results(self):
        self.assertEqual(omit.judge("지물 바닥", 0, True, False, True), ("지물 바닥", False))
        self.assertEqual(omit.judge("탄 자리", 1, True, False, False), ("탄 자리", False))
        self.assertTrue(omit.judge("지물 바닥", 0, True, True, True)[1])
        self.assertTrue(omit.judge("탄 자리", 0, True, False, True)[1])
        self.assertTrue(omit.judge("지물 바닥", 0, False, False, True)[1])


if __name__ == "__main__":
    unittest.main()
