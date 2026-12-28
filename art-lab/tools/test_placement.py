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

    def meadow(self, x=.5, stone=(-.13, .13), top=.3, *, u=.4, special=0,
               kind="grass", wall=False, wind=0., lane=None, downhill=False):
        # A horizontal slab enclosing a tuft, or an open sheet. The model
        # origin intentionally lies elsewhere to rule out centre-distance tests.
        lo, hi = (x+d for d in stone)
        verts = (lo, -1, -1, hi, -1, -1, hi, -1, 1, lo, -1, 1,
                 lo, top, -1, hi, top, -1, hi, top, 1, lo, top, 1)
        idx = [4, 5, 6, 4, 6, 7]
        if not wall:
            idx += [0, 2, 1, 0, 3, 2, 0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7]
        trunk = mesh((0, 0, 0, .1, 0, 0, .1, 1, 0), 'wood.gdshader')
        rock = numbers(1, 1)+label("")+numbers(8)+points(*verts)+numbers(len(idx), *idx)
        heights = [(x-col)*.7 if downhill else 0. for _ in range(7) for col in range(-3, 4)]
        ground = points(-3, -3, 1) + numbers(7, 7) + points(*heights)
        scene = numbers(2)+trunk+rock+ground+numbers(2)
        scene += instance("pine", 0, 0, -1, -1)+instance("wall" if wall else "slab", 1, 5, 0, 0)
        (self.work/"test.bin").write_bytes(scene)
        roots = [x] if lane is None else [x, 1.81]
        n = len(roots)
        tuft = numbers(n, 0, special, n)
        for start in roots:
            tuft += points(start, -.03, .5, 1, 0, 0, 0, 1, 0, 0, 0, 1)
        tuft += numbers(1) + label(kind + "_1_1") + numbers(1, 0, 0) + points(wind)
        blade = (.19, -.06, 0, .25, .5, 0, .255, .5, .08) if downhill else (0, 0, 0, .25, .5, 0, .255, .5, .08)
        tuft += numbers(3) + points(*blade) + numbers(0)
        tuft += points(0, u, 0, u, 0, u) + points(*([1.] * 12)) + numbers(10, 1) + points(0, 0)
        tuft += numbers(n, 1, 0)  # first RGBA8 mask pixel is unrestricted
        if lane is not None:
            tuft += numbers(lane << 24)

        def fake_engine(*args):
            args[-1].write_bytes(tuft)
            return f"MEADOW test {n} 1"

        return placement.survey_meadow(None, self.work, self.binary, fake_engine, "test")[1]

    def test_entirely_buried_tuft_and_shared_diagonal(self):
        # No blade touches a surface, and the upward ray lands on an edge.
        row, = self.meadow(stone=(-2, 2), top=3)
        self.assertEqual((row[0], len(row)), ("root", 6))
        self.assertFalse(self.meadow(top=-.1))
        self.assertFalse(self.meadow(top=3, wall=True))

    def test_replant_inside_same_tile_and_keep_tips(self):
        row, = self.meadow(x=.01)
        self.assertEqual((row[0], len(row)), ("root", 9))
        x, y, z = map(float, row[6:])
        self.assertTrue(.14 < x < 1 and 0 <= z < 1 and y < 0)
        row, = self.meadow(stone=(.12, .28))
        self.assertEqual(row[0], "body")
        self.assertFalse(self.meadow(stone=(.12, .28), u=.85))
        row, = self.meadow(stone=(.12, .28), u=.85, kind="silver")
        self.assertEqual(row[:2], ["body", "silver"])
        self.assertFalse(self.meadow(wall=True))
        self.assertEqual(self.meadow(stone=(.12, .28), wall=True)[0][0], "wall")

    def test_wind_reaches_an_edge_and_stops_before_next_stone(self):
        # A still blade ends at x=.755. Only its gust envelope can reach x=.91.
        self.assertFalse(self.meadow(stone=(.41, .45), top=.52))
        self.assertEqual(self.meadow(stone=(.41, .45), top=.52, wind=1.)[0][0], "body")
        self.assertFalse(self.meadow(stone=(.65, .70), top=.52, wind=1.))

    def test_downhill_blade_below_its_origin(self):
        # The slab top is below the clump, but the ground drops away faster.
        row, = self.meadow(stone=(.12, .28), top=-.07, downhill=True)
        self.assertEqual(row[0], "body")

    def test_only_short_grass_in_a_dry_lane(self):
        # The slab covers the first cell. A short tuft in the second cell
        # does not mean that it is also safe to put a plume there.
        def fit(lane):
            row, = self.meadow(x=.94, stone=(-1, .10), lane=lane, kind="silver")
            return row

        self.assertGreater(float(fit(0)[6]), 1.)
        self.assertEqual(len(fit(140)), 6)

    def test_meadow_survivors_and_reload_guard(self):
        inv = dict(tufts=12, silver=3, special=1, tiles=1)
        changes = [["root", "silver", "0", "0", "0", "0"],
                   ["wall", "grass", "0", "1", "2", "3", "1.2", "2", "3"]]
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            path = folder / "art/test/clearance.json"
            path.parent.mkdir(parents=True)
            path.write_text('{"trees":[[1]],"stones":[]}')

            def run(after, remaining):
                with patch("placement.survey_meadow", side_effect=[(inv, changes), (after, remaining)]):
                    return placement.fit_meadow(folder, folder, None, None, None, "test")
            expected = dict(inv, tufts=11, silver=2)
            result = run(expected, [])
            self.assertEqual((result["relocated"], result["excluded"]), (1, 1))
            self.assertIn('"trees":[[1]]', path.read_text())
            with self.assertRaisesRegex(ValueError, "unexpected meadow"):
                run(inv, [])
            with self.assertRaisesRegex(ValueError, "unexpected meadow"):
                run(expected, changes)


if __name__ == "__main__":
    unittest.main()
