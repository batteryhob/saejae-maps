"""Map-space light, cast placement, water envelope and rebake isolation."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np

from lookdev import chae, wash


class WashTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def survey(self, path, stream=True):
        # The grid origin differs from the playable corner. Put a high wall
        # on the sun side and offset a single tree from the field centre.
        grid = np.zeros((23, 23), dtype="f")
        grid[:, 4] = 20.
        foot = [-3.75, 12.25, 1., 0., 1., .85, .86, 7., 4., 4.]
        banks = [-10., 10., -8., 10., -10., 10.25, -8., 10.25] if stream else []
        header = [-12., 3., 18., 19., -14., 1., 23., 23., 1., len(foot), len(banks)]
        np.array([*header, *grid.ravel(), *foot, *banks], dtype="<f4").tofile(path)

    def test_half_metre_world_origin_and_projected_canopy(self):
        samples = self.root / "samples"
        self.survey(samples)
        image = wash.raster("a", samples)
        self.assertEqual(image.shape, (38, 36, 4))
        self.assertEqual(image[14, 6, 1], 255)
        self.assertEqual(image[18, 16, 1], 0)
        self.assertGreater(image[18, 16, 3], 200)
        self.assertGreater(image[15, 18, 0], image[18, 16, 0])
        self.assertLess(image[15, 18, 2], image[30, 30, 2])
        self.assertLess(image[20, 6, 2], image[20, 30, 2])
        with self.assertRaisesRegex(ValueError, "stream mesh"):
            wash.raster("c", samples)
        self.survey(samples, False)
        self.assertFalse(wash.raster("c", samples)[..., 1].any())
        with self.assertRaisesRegex(ValueError, "stream mesh"):
            wash.raster("f", samples)

    def test_fresh_bake_and_wash_only_use_the_same_survey(self):
        args = self.root, self.root, self.root, ["b"]
        host = self.root / "b"
        host.mkdir()

        def engine(*call):
            if call[-2] == "--contact":
                call[-1].write_bytes(b"fresh")
                self.survey(call[-1].with_suffix(".res.samples"), False)
                return "CONTACT b test"
            self.assertEqual(call[-3:-1], (36, 38))
            call[-1].write_bytes(call[-4].read_bytes())
            return ""

        with patch("builtins.print"):
            chae.masks(*args, engine)
            contact = host / "contact.res"
            self.assertEqual(contact.read_bytes(), b"fresh")
            contact.write_bytes(b"retained")
            result = host / "wash.res"
            fresh = result.read_bytes()
            result.unlink()
            chae.washes(*args, engine)
            self.assertEqual(result.read_bytes(), fresh)
            self.assertEqual(contact.read_bytes(), b"retained")
            self.assertEqual(set(host.iterdir()), {result, contact})
