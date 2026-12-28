"""An overlapping footprint is not a waiver for a detour or a bridge."""
import json
from pathlib import Path
import unittest

from check import check_overlap, optional_contact


class OptionalFloorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        frames = Path('docs/art-review/stage1/a-overlap-frames.jsonl')
        cls.sample = json.loads(frames.read_text().splitlines()[0])
        cls.steps = json.loads(Path('tests/plans/high-left.json').read_text())['runs'][0]['steps']

    def test_command(self):
        for changed in (dict(map='b'), dict(floor='c_f24'), dict(state='climb'), dict(on_floor=False),
                        dict(step=1), dict(step=-1), dict(focus='a_artisan'), dict(paused=True)):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                optional_contact('high-left', self.steps, self.sample | changed)
        with self.assertRaises(ValueError):
            optional_contact('gate-left', self.steps, self.sample)

    def test_both_strips_and_actual_ground(self):
        first = optional_contact('high-left', self.steps, self.sample)
        self.assertEqual(check_overlap(Path('.'), [first])['shared'], 1)
        high = list(first)
        high[2] += 10.0
        pool = [first[0], -40.0, -10.8, -40.0, 0.0]
        for rows in ([], [first, first], [high], [pool]):
            with self.subTest(rows=rows), self.assertRaisesRegex(ValueError, 'Missing overlap|Unverified optional'):
                check_overlap(Path('.'), rows)


if __name__ == '__main__':
    unittest.main()
