"""Numerical reproducibility across runners, with strict within-run comparisons."""
from copy import deepcopy
import json
from pathlib import Path
import unittest

from camera_reference import check_survey, same_transform
from movement import VIEWS
from capture import check_quality


class CameraReferenceTest(unittest.TestCase):
    def setUp(self):
        self.ref = json.loads(VIEWS.read_text())
        self.before = deepcopy((self.ref["views"], self.ref["fov"]))

    def test_creek_decimal_rotation_on_github_runner(self):
        creek = self.before[0][4]
        self.assertEqual(creek["row"][0], "creek")
        creek["rot"] = "(-13.63663, 0.0, 0.0)"
        check_survey(self.before, self.ref)
        creek["rot"] = "(-13.63563, 0.0, 0.0)"
        with self.assertRaisesRegex(ValueError, "creek.*rot"):
            check_survey(self.before, self.ref)

    def test_probe_motion_state_and_fov_still_fail(self):
        for key, value in [("floor", False), ("cam", "(65.93896, 11.82306, 201.3194)"),
                           ("rot", "(nan, 10.0, 0.0)"), ("state", "air")]:
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "bend"):
                views, fovs = deepcopy(self.before)
                views[0][key] = value
                check_survey((views, fovs), self.ref)
        self.before[1][2] += 0.01
        with self.assertRaisesRegex(ValueError, "FOV"):
            check_survey(self.before, self.ref)

    def test_transform_translation_and_basis_have_separate_limits(self):
        entries = json.loads(Path(__file__).with_name("entry_colours.json").read_text())
        for data in entries.values():
            self.assertTrue(same_transform(data["pose"], data["pose"]))
        pose = "[X: (1, 0, 0), Y: (0, 1, 0), Z: (0, 0, 1), O: (10, 1, -3)]"
        self.assertTrue(same_transform(pose.replace("10,", "10.00001,"), pose))
        self.assertFalse(same_transform(pose.replace("10,", "10.0002,"), pose))
        self.assertFalse(same_transform(pose.replace("1, 0, 0", "1, 0, 0.00001"), pose))
        self.assertFalse(same_transform(pose.replace("X:", "Z:"), pose))

    def test_quality_settings_are_enforced(self):
        quality = dict(id="falls", post_aa=0, scale=1.0, brush=False, ink=True, eco=True)
        check_quality([quality], True)
        for key, value in dict(post_aa=1, scale=0.75, brush=True, ink=False, eco=False).items():
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, key):
                check_quality([{**quality, key: value}], True)
