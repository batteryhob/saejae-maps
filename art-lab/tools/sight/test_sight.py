"""Small mutation checks for the camera contract. No game installation needed."""
import copy
from pathlib import Path
import tempfile
import unittest

if __package__:
    from . import REFERENCE, check, compare
else:
    from __init__ import REFERENCE, check, compare


def report(name):
    rows = [dict(copy.deepcopy(data), label=key, matched=True) for key, data in REFERENCE[name].items()]
    return dict(id=name, observer_only=True, records=rows, mismatches=0)


class SightTest(unittest.TestCase):
    def test_map_handoff(self):
        rows = [compare(report(m), m) for m in "abcdef"]
        fields = ("contract", "see", "hide", "initial", "extra", "unseen")
        self.assertEqual([sum(row[k] for row in rows) for k in fields], [357, 200, 157, 129, 71, 0])

    def test_repeated_target_preserves_count(self):
        sample = report("e")
        sample["records"][1] = sample["records"][0]
        with self.assertRaisesRegex(ValueError, "duplicate"):
            compare(sample, "e")

    def test_changed_pitch_tick(self):
        sample = report("e")
        row = next(r for r in sample["records"] if "vertical" in r)
        row["vertical"]["look_down"]["first_tick"] += 1
        with self.assertRaisesRegex(ValueError, "vertical"):
            compare(sample, "e")

    def test_changed_eye_or_observer_position(self):
        for field in ("from", "to", "camera_pos"):
            with self.subTest(field=field):
                sample = report("a")
                sample["records"][0][field][1] += 0.1
                with self.assertRaisesRegex(ValueError, field):
                    compare(sample, "a")

    def test_collision_ray_changed(self):
        for field in ("contract", "observer"):
            with self.subTest(field=field):
                sample = report("d")
                ray = sample["records"][0][field]
                ray["clear"] = not ray["clear"]
                with self.assertRaisesRegex(ValueError, field):
                    compare(sample, "d")

    def test_stale_report_rejected(self):
        with tempfile.TemporaryDirectory() as work:
            prior = Path(work) / "d-sight.json"
            prior.write_text("{}")
            with self.assertRaisesRegex(ValueError, "missing camera report"):
                check(None, work, lambda *_: "SIGHT d", "d")
            self.assertFalse(prior.exists())


if __name__ == "__main__":
    unittest.main()
