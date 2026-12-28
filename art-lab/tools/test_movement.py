"""Protect the reviewed handoff independent of the dressing and archived kit."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import movement


class MovementReference(unittest.TestCase):
    def setUp(self):
        self.data = json.loads(movement.VIEWS.read_text())
        self.info = {"baseline": {"maps/d_data.gd": self.data["layout"]}}

    def test_requires_matching_game_and_twelve_probes(self):
        self.assertEqual(len(movement.reference(self.info)["views"]), 12)
        self.info["baseline"]["maps/d_data.gd"] = "new-terrain"
        with self.assertRaisesRegex(ValueError, "clean handoff"):
            movement.reference(self.info)

    def test_silent_camera_site_deletion(self):
        with tempfile.TemporaryDirectory() as work:
            data = self.data
            data["views"].pop()
            altered = Path(work) / "expected.json"
            altered.write_text(json.dumps(data))
            with patch.object(movement, "VIEWS", altered), self.assertRaisesRegex(ValueError, "movement sites changed"):
                movement.reference(self.info)
