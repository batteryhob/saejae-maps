"""The gameplay A/B check needs a reversible, visible response per effect."""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np

import entries


class ProbeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        folder = self.root / "probes"
        folder.mkdir()
        self.base = np.zeros((720, 1280, 3), dtype=np.int16)
        self.active = self.base.copy()
        self.active[300:304, 90:130, 1] = 8
        self.frames = {}
        lines = []
        for tick in entries.PROBE_TICKS:
            key = f"a-{tick}"
            frame = {"image": key+".png", "ground": 1, "herbs": 2}
            lines.append("PROBE " + json.dumps(frame))
            self.frames[frame["image"]] = self.base
            for effect in (*entries.EFFECTS, "restore"):
                filename = f"{key}-{effect}.png"
                (folder / filename).touch()
                self.frames[filename] = self.base if effect == "restore" else self.active
        (self.root / "a.log").write_text("\n".join(lines))
        reader = patch.object(entries, "_pixels", side_effect=lambda path: self.frames[path.name])
        reader.start()
        self.addCleanup(reader.stop)

    def test_walk_or_turn_and_unchanged_control(self):
        self.frames["a-209-verge.png"] = self.base
        with patch("builtins.print"):
            rows = entries.probe(self.root, "a")
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows[1]["off"]["verge"]["pixels"], 160)
        self.frames["a-209-restore.png"] = self.active
        with self.assertRaisesRegex(ValueError, "restored"):
            entries.probe(self.root, "a")

    def test_hud_actor_or_single_pixel_are_not_surface_evidence(self):
        false_signal = self.base.copy()
        false_signal[:200] = 100
        false_signal[300:530, 560:701] = 100
        false_signal[600:670, 290:900] = 100
        false_signal[326, 90] = 255
        for tick in entries.PROBE_TICKS:
            self.frames[f"a-{tick}-herbs.png"] = false_signal
        with self.assertRaisesRegex(ValueError, "no visible response.*herbs"):
            entries.probe(self.root, "a")

    def test_uninstrumented_release_fails(self):
        (self.root / "a.log").write_text("ENTRY {}")
        with self.assertRaisesRegex(ValueError, "missing live"):
            entries.probe(self.root, "a")
