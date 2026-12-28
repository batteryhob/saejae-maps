"""Verify that the caller's Godot experiments cannot change the review layout."""
import os
import unittest
from pathlib import Path
from unittest.mock import patch

from prepare import godot, review_env


class ReviewEnvironment(unittest.TestCase):
    def test_headless_check_uses_review_settings_and_isolated_paths(self):
        home = Path("/scratch/study")
        inherited = {"HOME": "/user", "XDG_DATA_HOME": "/games", "D_STYLE": "ink",
                     "D_ECO": "off", "D_SHELTER": "off", "D_SEASON": "winter"}
        with patch.dict(os.environ, inherited, clear=True), patch("prepare.subprocess.run") as run:
            run.return_value.returncode = 0
            run.return_value.stdout = "OK"
            godot("project", home, "--script", "check_maps.gd")
            self.assertEqual(dict(os.environ), inherited)
            self.assertEqual(run.call_args.kwargs["env"], {
                "HOME": str(home), "XDG_DATA_HOME": str(home / "data"),
                "XDG_CACHE_HOME": str(home / "cache"), "XDG_CONFIG_HOME": str(home / "config"),
                "D_STYLE": "light", "D_SEASON": "spring", "D_BRUSH": "raw", "D_MUK": "all",
                "D_ECO": "on", "D_CORD": "on", "D_RANGES": "on", "D_SHELTER": "on",
            })

    def test_capture_keeps_display_and_uses_its_own_output(self):
        with patch.dict(os.environ, {"DISPLAY": ":1", "LIBGL_ALWAYS_SOFTWARE": "1", "OUT": "other"}):
            env = review_env(Path("home"), OUT="frames", CHECK_ART="1")
            self.assertEqual(env["DISPLAY"], ":1")
            self.assertEqual(env["LIBGL_ALWAYS_SOFTWARE"], "1")
            self.assertEqual(env["OUT"], "frames")
            self.assertEqual(env["CHECK_ART"], "1")
            self.assertEqual(os.environ["OUT"], "other")


if __name__ == "__main__":
    unittest.main()
