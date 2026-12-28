import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import placement


class Replant(unittest.TestCase):
    def test_only_confirmed_failed_planting_leaves_ledger_and_canopy(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            data = {"forms": [[2, 3, 0, 0, 1], [1, 5, 1, 1, 0]],
                    "ledger": {"0,0": [["deciduous", 2, 3], ["pine", 1, 5], ["slab", 2, 3]]}}
            (folder/"d-site").mkdir()
            (folder/"d-site/sites.json").write_text(json.dumps(data))
            with patch("d_update.install_sites") as bake:
                rejected = placement.drop_survey_rejects(None, None, folder, None,
                           [["TREE", "2", "3", "cherry_0_2", "2", "0"],
                            ["TREE", "1", "5", "pine_0_1", "1", "1"]])
                self.assertEqual(rejected, [(2., 3., "cherry")])
                self.assertEqual(bake.call_args.args[-1], {"forms": [[1, 5, 1, 1, 0]],
                                 "ledger": {"0,0": [["pine", 1, 5], ["slab", 2, 3]]}})
                with self.assertRaisesRegex(ValueError, "No unique planting"):
                    placement.drop_survey_rejects(None, None, folder, None,
                                    [["TREE", "9", "2", "fixed", "2", "0"]])
                self.assertEqual(bake.call_count, 1)
