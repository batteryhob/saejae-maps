"""Verify sampling and completeness independently of the GL runtime replay."""
import unittest

from parity import stands, check_report


def root(x, species, variant=0, flags=0):
    return dict(x=x, z=0., species=species, variant=variant, flags=flags)


class Coverage(unittest.TestCase):
    def test_selects_all_species_from_streamed_ground(self):
        rows = [root(-.1, "pine"), root(-9, "birch"), root(-10, "pine", 1),
                root(0, "pine"), root(10, "oak"), root(11, "willow", flags=1)]
        plan = stands(dict(map="a", roots=rows))
        self.assertEqual([item["cell"] for item in plan], [(-1, 0), (1, 0)])
        self.assertEqual(plan[0]["roots"], rows[:3])
        self.assertEqual(plan[1]["roots"], [rows[4]])
        with self.assertRaises(ValueError):
            stands(dict(map="a", roots=[rows[4], rows[5]]))

    def test_return_and_landscape_required(self):
        plan = stands(dict(map="e", roots=[root(1, "pine"), root(2, "cherry")]))
        sub = dict(ridges=3, falling=7, settled=9)
        match = dict(map="e", roots=2, checks=14, failures=0, meadow=2,
                     species=["cherry", "pine"], meshes=6, landscape=sub)
        check_report("e", plan, match)
        for fault in [dict(checks=12), dict(meshes=4), dict(meadow=0), dict(species=["pine"]),
                      dict(landscape=dict(sub, ridges=2)), dict(landscape=dict(sub, settled=0))]:
            with self.subTest(fault=fault), self.assertRaises(ValueError):
                check_report("e", plan, {**match, **fault})
        with self.assertRaises(ValueError):
            check_report("c", plan, dict(match, map="c"))
