"""Small synthetic scenes for the same C++17 fitter used by prepare.py."""
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import placement


def numbers(*items):
    return struct.pack("<" + "I"*len(items), *items)


def points(*items):
    return struct.pack("<" + "f"*len(items), *items)


def label(text):
    return numbers(len(text)) + text.encode()


def mesh(triangle, shader=None):
    raw = numbers(int(not shader), 1) + label(shader or "") + numbers(3)
    raw += points(*triangle) + numbers(3, 0, 1, 2)
    if shader:
        raw += points(*([1.] * 12))
    return raw


def instance(key, asset, flags, x, z):
    return label(key) + numbers(asset, flags) + points(x, 0, z, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)


class Fitter(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.work = Path(tmp.name)
        cls.binary = placement.compile_fitter(cls.work)

    def scene(self, wood, peak=0., stone_y=-2., shader="wood.gdshader", lock=0, far=False):
        # The nearest shard is harmless. A large slab two spatial bins away
        # can reach the same trunk. None of its three vertices touch the trunk.
        raw = numbers(3) + mesh(wood, shader)
        raw += mesh((0,0,0, .1,0,0, 0,0,.1))
        raw += mesh((-18,stone_y,-2, 1,stone_y,-2, -18,stone_y,3))
        heights = [0.]*49
        heights[3*7+4] = peak
        raw += points(-3,-3,1) + numbers(7,7) + points(*heights)
        raw += numbers(4 if far else 3)
        raw += instance("test_0_1",0,lock,0,0)
        if far:
            raw += instance("test_2_1",0,lock,0,0)
        raw += instance("shard",1,1,-.5,-.5) + instance("wide",2,1,16,0)

        def fake_engine(*args):
            args[-1].write_bytes(raw)
            return "CLEARANCE new_map 3 3"

        return placement.survey(None, self.work, self.binary, fake_engine, "new_map")

    def test_all_neighbours_and_lod_deduplication(self):
        wood = (-.2,-.2,0, .1,-.2,0, .1,1.3,0)
        counts, rows = self.scene(wood, stone_y=.35, far=True)
        self.assertEqual((counts["roots"], counts["models"]), (1, 2))
        self.assertEqual([r[0] for r in rows], ["TREE", "STONE"])
        self.assertEqual(rows[1][3], "wide")
        self.assertEqual(self.scene(wood, stone_y=-.1)[1], [])

    def test_branch_interior_and_no_safe_pose(self):
        # The triangle's corners are clear but its middle passes through a ridge.
        branch = (.05,1,0, 2,1,0, 2,1.12,.1)
        _, rows = self.scene(branch, peak=1.5)
        self.assertTrue(int(rows[0][4]) & 1)
        result = {}
        placement.refine(rows, result, {})
        self.assertIn((0, 0), result)
        _, locked = self.scene(branch, peak=1.5, lock=4)
        with self.assertRaisesRegex(ValueError, "No safe placement"):
            placement.refine(locked, {}, {})

    def test_collar_is_not_an_excuse_for_a_buried_crown(self):
        base = (.9,.1,0, 1,.15,0, 1,.2,.1)
        self.assertFalse(self.scene(base, peak=.25)[1])
        _, rows = self.scene(base, peak=.25, shader="leaves.gdshader")
        self.assertTrue(int(rows[0][4]) & 8)

    def test_reload_and_survivor_counts(self):
        inventory = dict(roots=4, models=8, stones=2, fixedMeshes=1)
        first = [["TREE","2","3","pine","4","1","1","0","0","0"],
                 ["STONE","2","3","slab",".78"], ["STONE","2","3","slab",".55"]]
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            (folder/"art/new_map").mkdir(parents=True)
            with patch("placement.survey", side_effect=[(inventory, first),
                                                         (dict(inventory, roots=3), [])]):
                with self.assertRaisesRegex(ValueError, "coverage changed"):
                    placement.fit(folder, folder, None, None, None, "new_map")
            with patch("placement.survey", side_effect=[(inventory, first), (inventory, [])]):
                report = placement.fit(folder, folder, None, None, None, "new_map")
            self.assertEqual(report["flaggedByPass"], [1, 0])
            self.assertEqual(report["resized"], 1)
            self.assertIn("0.55", (folder/"art/new_map/clearance.json").read_text())


if __name__ == "__main__":
    unittest.main()
