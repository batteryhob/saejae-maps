import json
import unittest

import camera_sweep as sweep


class EntranceTest(unittest.TestCase):
    def test_pine_only_crosses_when_turning_in_e(self):
        pine = (70.54025268554688, 257.5528869628906)
        path = sweep.reference("e")
        self.assertFalse(sweep.blocks(*pine, [path[0], path[sweep.TICKS.index(209)]]))
        self.assertTrue(sweep.blocks(*pine, [path[sweep.TICKS.index(241)]]))
        self.assertTrue(sweep.blocks(*pine, sweep.corridor("e")))
        self.assertFalse(sweep.blocks(-.59, -9.14, sweep.corridor("a")))

    def test_distance_is_to_finite_segment(self):
        path = [(0., 0., 3., 4.)]
        self.assertTrue(sweep.blocks(1.5, 2., path))
        self.assertFalse(sweep.blocks(3.6, 4.8, path))
        self.assertFalse(sweep.blocks(-.6, -.8, path))
        self.assertTrue(sweep.blocks(0., .3, [(0., 0., 0., 0.)]))

    def test_missing_and_changed_recordings_are_rejected(self):
        path = sweep.reference("d")
        log = ["SWEEP " + json.dumps([t]+row) for t, row in zip(sweep.TICKS, path)]
        self.assertEqual(sweep.verify("d", "\n".join(log)), path)
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            sweep.verify("d", "\n".join(log[:-1]))
        log[38] = 'SWEEP [241,0,0,0,0]'
        with self.assertRaisesRegex(ValueError, "changed at 241"):
            sweep.verify("d", "\n".join(log))
