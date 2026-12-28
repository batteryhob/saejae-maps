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
        inventory = {"roots": 4, "models": 8, "stones": 2, "fixedMeshes": 1}
        first = [["TREE","2","3","pine","4","1","1","0","0","0"],
                 ["STONE","2","3","slab",".78"], ["STONE","2","3","slab",".55"]]
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            (folder/"art/new_map").mkdir(parents=True)
            lost = [(inventory, first), (dict(inventory, roots=3), [])]
            with patch("placement.survey", side_effect=lost), self.assertRaisesRegex(ValueError, "coverage changed"):
                placement.fit(folder, folder, None, None, None, "new_map")
            with patch("placement.survey", side_effect=[(inventory, first), (inventory, [])]):
                report = placement.fit(folder, folder, None, None, None, "new_map")
            self.assertEqual(report["flaggedByPass"], [1, 0])
            self.assertEqual(report["resized"], 1)
            self.assertIn("0.55", (folder/"art/new_map/clearance.json").read_text())

    def meadow(self, x=.5, stone=(-.13, .13), top=.3, *, u=.4, special=0,
               kind="grass", wall=False, wind=0., lane=None, downhill=False, detached=None):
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
        uv = (0, u, 0, u, 0, u)
        if detached:
            extra, coords = detached
            blade += extra
            uv += coords
        vertices = len(blade) // 3
        tuft += numbers(vertices) + points(*blade) + numbers(0)
        tuft += points(*uv) + points(*([1.] * (4 * vertices))) + numbers(10, 1) + points(0, 0)
        tuft += numbers(n, 1, 0)  # first RGBA8 mask pixel is unrestricted
        if lane is not None:
            tuft += numbers(lane << 24)

        def fake_engine(*args):
            args[-1].write_bytes(tuft)
            return f"MEADOW_SHARED test {n}\nMEADOW test {n} 1"

        return placement.survey_meadow(None, self.work, self.binary, fake_engine, "test")[1]

    def test_missing_meadow_prefix_is_not_a_complete_survey(self):
        for prefix in ("", "MEADOW_SHARED test 0", "MEADOW_SHARED test 3"):
            with self.assertRaisesRegex(ValueError, "shared grass prefix"):
                placement.survey_meadow(None, self.work, self.binary,
                                        lambda *args: f"{prefix}\nMEADOW test 2 1", "test")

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

    def test_detached_blade_inside_stone(self):
        # The main blade ends at x=.755, before the slab at .81..95.
        # The second blade grows wholly inside. Only its tip is above soil
        # at the original vertices, so check the 75% cut as well.
        blade = (.32, 0, 0, .35, 0, 0, .42, .35, .02)
        uv = (0, .065, 1, .065, .5, .935)

        def scan(kind="grass", coords=uv, shape=blade, **kw):
            return self.meadow(stone=(.31, .45), top=.6, kind=kind, detached=(shape, coords), **kw)

        self.assertEqual(scan()[0][:2], ["body", "grass"])
        tip = (0, .85, 1, .85, .5, .935)
        self.assertFalse(scan(coords=tip))
        self.assertEqual(scan("silver", tip)[0][:2], ["body", "silver"])
        self.assertFalse(scan(wall=True))
        self.assertFalse(scan(shape=(.32, 0, 0, .35, 0, 0, .42, .045, .02)))

    def test_gust_exposes_a_blade_over_lower_soil_inside_the_slab(self):
        # The detached blade stays inside the rock, but moves downhill.
        # Its tip is below the soil tolerance until the gust arrives.
        def scan(height, wind):
            blade = (-.31, 0, 0, -.29, 0, .01, -.245, height, .02)
            uv = (0, .065, 1, .065, .5, .5)
            return self.meadow(stone=(-.40, -.10), top=.6, downhill=True, wind=wind,
                               detached=(blade, uv))

        self.assertFalse(scan(.19, 0.))
        self.assertFalse(scan(.15, 1.))
        self.assertEqual(scan(.19, 1.)[0][0], "body")

    def test_only_short_grass_in_a_dry_lane(self):
        # The slab covers the first cell. A short tuft in the second cell
        # does not mean that it is also safe to put a plume there.
        def fit(lane):
            row, = self.meadow(x=.94, stone=(-1, .10), lane=lane, kind="silver")
            return row

        self.assertGreater(float(fit(0)[6]), 1.)
        self.assertEqual(len(fit(140)), 6)

    def test_meadow_survivors_and_reload_guard(self):
        inv = {"tufts": 12, "silver": 3, "special": 1, "tiles": 1}
        changes = [["root", "silver", "0", "0", "0", "0"],
                   ["wall", "grass", "0", "1", "2", "3", "1.2", "2", "3"]]
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            path = folder / "art/test/clearance.json"
            path.parent.mkdir(parents=True)
            path.write_text('{"trees":[[1]],"stones":[]}')

            def run(after, remaining):
                scans = [(inv, changes), (after, remaining)]
                meadow = patch("placement.survey_meadow", side_effect=scans)
                with meadow, patch("placement.flora_scan", return_value=({}, [])):
                    return placement.fit_meadow(folder, folder, None, None, None, "test")

            expected = dict(inv, tufts=11, silver=2)
            result, _ = run(expected, [])
            self.assertEqual((result["relocated"], result["excluded"]), (1, 1))
            self.assertIn('"trees":[[1]]', path.read_text())
            with self.assertRaisesRegex(ValueError, "unexpected meadow"):
                run(inv, [])
            with self.assertRaisesRegex(ValueError, "unexpected meadow"):
                run(expected, changes)

    def flora(self, kind, surfaces, mid=None, basis=(1,0,0, 0,1,0, 0,0,1), color=0., lane=0):
        # The slab spans x=1.12 to 1.28. It misses the root at x=1.
        self.meadow(stone=(.62,.78))
        pose = points(1.,-.03,.75,*basis)
        data = numbers(1 + int(bool(mid)), 0, int(kind=="berry"), 1) + pose
        if mid:
            data += numbers(1,2,1) + pose
        data += numbers(1 + int(bool(mid)))
        for i, triangles in enumerate([surfaces,mid] if mid else [surfaces]):
            data += label(kind if kind=="berry" else f"{kind}_{i}_1") + numbers(len(triangles))
            for triangle in triangles:
                data += numbers(0,0) + points(0.) + numbers(3) + points(*triangle) + numbers(0)
                data += points(0,.9,0,.9,0,.9) + points(*([0.,0.,color,1.]*3))
        data += numbers(10,1) + points(0,0) + numbers(3,3) + numbers(*([lane << 24]*9))
        (self.work/"test-meadow.bin.flora").write_bytes(data)
        return placement.flora_scan(self.work, self.binary, "test")

    def test_mid_only_flower_is_counted_once(self):
        near = (0,0,0, .05,.5,0, .05,.5,.08)
        mid = (0,0,0, .25,.5,0, .25,.5,.08)
        self.assertFalse(self.flora("flower", [near])[1])
        groups, rows = self.flora("flower", [near], [mid])
        self.assertEqual(groups["flower"], {"roots": 1, "mid": 1, "special": 0})
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0][:3], ["body","flower","2"])

    def test_embedded_fruit_on_second_surface_and_tilted_frond(self):
        twig = (0,0,0, 0,.5,0, .05,.5,.08)
        fruit = (.19,.18,0, .22,.25,0, .22,.25,.08)
        groups, rows = self.flora("berry", [twig,fruit])
        self.assertEqual(groups["berry"]["special"], 1)
        self.assertEqual(rows[0][:3], ["body","berry","1"])
        # A crest leaf moves into the slab only in its actual tilted basis.
        frond = (0,0,0, 0,.32,0, 0,.32,.08)
        self.assertFalse(self.flora("clubmat", [frond])[1])
        self.assertTrue(self.flora("clubmat", [frond], basis=(.8,-.6,0, .6,.8,0, 0,0,1))[1])

    def test_reed_seed_heads_collapse_and_dry_lane_blocks_flower(self):
        blade = (0,0,0, .25,.5,0, .25,.5,.08)
        self.assertTrue(self.flora("reed", [blade])[1])
        self.assertFalse(self.flora("reed", [blade], color=1.)[1])
        _, (row,) = self.flora("flower", [blade], lane=180)
        self.assertEqual(len(row), 6)

    def test_rejects_unreviewed_or_empty_species(self):
        with self.assertRaisesRegex(ValueError, "unreviewed"):
            placement.require_flora("c", {"azalea": {}, "daylily": {}})
        for row in ("0 0 0", "2 -1 0", "2 2 1"):
            with self.assertRaisesRegex(ValueError, "inconsistent"):
                placement.parse_flora(f"COUNT 2 2\nGROUP fern {row}", "test")

    def test_missing_species_and_mid_reload_are_not_clear(self):
        with self.assertRaisesRegex(ValueError, "missing plant groups"):
            placement.require_flora("a", {})
        with self.assertRaisesRegex(ValueError, "missing mid-distance"):
            placement.require_flora("d", {k: {"roots": 2, "mid": 0, "special": 1}
                                           for k in placement.EXPECTED_FLORA["d"]})
        inv = {"fern": {"roots": 3, "mid": 2, "special": 1}}
        changes = [["root","fern","2","4","5","6"], ["body","fern","1","1","2","3","1","2.3","3"]]
        plan, report = placement.plan_flora(inv, changes)
        self.assertEqual(report["after"]["fern"], {"roots": 2, "mid": 1, "special": 1})
        self.assertEqual(len(plan["fern"]), 2)
        with self.assertRaisesRegex(ValueError, "unexpected plants"):
            placement.check_flora("test", report, (inv, []))
        with self.assertRaisesRegex(ValueError, "unexpected plants"):
            placement.check_flora("test", report, (report["after"], changes))
        placement.check_flora("test", report, (report["after"], []))
        self.assertEqual(report["flaggedByPass"], [2,0])


if __name__ == "__main__":
    unittest.main()
