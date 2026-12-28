import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image
import visual_check as review


class VisualTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.photo = self.root / "a-209.png"
        self.ref = self.root / "colours.json"
        self.report = self.root / "report.json"
        self.pose = {"image": self.photo.name, "camera": json.loads(review.REFERENCE.read_text())["a-209.png"]["pose"], "fov": 55}
        self.frames = {"a": [self.pose]}
        self.image = Image.new("RGB", (1280, 720), (80, 120, 140))
        self.image.save(self.photo)
        self.ref.write_text(json.dumps(review.survey(self.root, self.frames)))
        swap = patch.object(review, "REFERENCE", self.ref)
        self.addCleanup(swap.stop)
        swap.start()

    def test_rounding_or_leaf_movement_is_not_a_lost_stand(self):
        self.image.paste((83, 121, 142), (0, 0, 1280, 720))
        self.image.paste((180, 220, 240), (38, 39, 48, 56))
        self.image.save(self.photo)
        review.validate(self.root, self.frames, self.report)

    def test_local_canopy_loss(self):
        self.image.paste((160, 170, 180), (160, 80, 320, 240))
        self.image.save(self.photo)
        with self.assertRaisesRegex(ValueError, "RGB deviations"):
            review.validate(self.root, self.frames, self.report)
        values = json.loads(self.report.read_text())[self.photo.name]
        self.assertLess(values["mean"], review.MAX_MEAN)

    def test_global_washout(self):
        self.image.paste((87, 125, 146), (0, 0, 1280, 720))
        self.image.save(self.photo)
        with self.assertRaisesRegex(ValueError, "RGB deviations"):
            review.validate(self.root, self.frames, self.report)

    def test_wrong_camera_or_missing_view(self):
        self.pose["camera"] = "elsewhere"
        with self.assertRaisesRegex(ValueError, "pose changed"):
            review.validate(self.root, self.frames, self.report)
        with self.assertRaisesRegex(ValueError, "Unreviewed view set"):
            review.validate(self.root, {}, self.report)
