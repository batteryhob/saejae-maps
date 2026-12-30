import tempfile
from pathlib import Path
import unittest

from PIL import Image

from seasonal_play import compare, png, stamp


class Captures(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_black_and_single_pixel(self):
        img = Image.new("RGB", (160, 90))
        path = self.root/"a.png"
        for bright in [0, 255]:
            img.putpixel((10, 10), (bright, bright, bright))
            img.save(path)
            with self.assertRaisesRegex(ValueError, "near-solid"):
                png(path, img.size)

    def test_unchanged_frame_reported_but_movement_regression_fails(self):
        img = Image.new("RGB", (160, 90))
        img.putdata([(x, y, (x+y)%256) for y in range(90) for x in range(160)])
        img.resize((1280, 720)).save(self.root/"a.png")
        line = "NINE a test floor=120 distance=4 at=(1, 2, 3) instances={}\nNINE a failures=0"
        p = self.root/"a.log"
        p.write_text(line)
        self.assertTrue(compare(self.root, self.root, ("a",))["a"]["same_image"])
        p.write_text(line.replace("floor=120", "floor=119"))
        with self.assertRaisesRegex(ValueError, "invalid walk"):
            compare(self.root, self.root, ("a",))

    def test_stale_source(self):
        for part in ("art", "maps", "src", "fonts"):
            (self.root/part).mkdir()
        for part in ("main.tscn", "project.godot"):
            (self.root/part).touch()
        stamp(self.root, self.root)
        (self.root/"art/a.gd").write_text("new")
        with self.assertRaisesRegex(ValueError, "stale"):
            stamp(self.root, self.root)


if __name__ == "__main__":
    unittest.main()
