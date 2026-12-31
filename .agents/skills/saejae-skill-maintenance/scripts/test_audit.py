#!/usr/bin/env python3
"""Exercise the real catalog and controlled drift without changing the checkout."""
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import audit


QA = audit.BASE / "saejae-integration-qa"
VERIFY = QA / "scripts/verify.py"
spec = importlib.util.spec_from_file_location("verify", VERIFY)
verify = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verify)


class CatalogTests(unittest.TestCase):
    def test_repository(self):
        issues, uses, counts = audit.audit()
        self.assertEqual(issues, [])
        self.assertGreater(counts["features"], 0)
        self.assertTrue(uses["tests/vistas15/heads.json"])

    def test_detect_drift(self):
        original = audit.read
        camera = QA / "features/camera.md"
        for file, target, replacement, expected in [
            (QA / "features/README.md", "(camera.md)", "(save.md)", "feature index"),
            (camera, "## Gotchas", "## Other", "sections"),
            (camera, "shots.gd)", "not-found.gd)", "missing or external"),
            (camera, "heads.json a", "heads.json z", "shot keys"),
            (camera, 'python3 "$qa"', 'if then python3 "$qa"', "syntax error"),
            (audit.ROOT / ".claude/skills" / QA.name / "SKILL.md",
             "name: saejae-", "name: wrong-", "adapter drift"),
        ]:
            with self.subTest(target=target):
                actual = original(file)
                self.assertIn(target, actual)
                changed = actual.replace(target, replacement, 1)
                with patch.object(audit, "read", lambda p: changed if p == file else original(p)):
                    issues, _, _ = audit.audit()
                self.assertTrue(any(expected in s for s in issues), issues)


class IsolationTests(unittest.TestCase):
    def test_added_file_in_copy(self):
        with tempfile.TemporaryDirectory() as name:
            project = Path(name)
            (project / "maps").mkdir()
            (project / ".godot").mkdir()
            baseline = verify.imported_tree(project)
            (project / ".godot/cache").touch()
            self.assertEqual(baseline, verify.imported_tree(project))
            (project / "maps/m_water.gd").touch()
            self.assertNotEqual(baseline, verify.imported_tree(project))

    def test_cleanup_keeps_proof_and_rejects_another_run(self):
        with tempfile.TemporaryDirectory() as name:
            run = Path(name).resolve()
            work = run / "work"
            work.mkdir()
            evidence = run / "evidence"
            evidence.mkdir()
            result = evidence / "frames.json"
            result.write_text("test", encoding="utf-8")
            with patch("sys.argv", [str(VERIFY), "cleanup", str(run)]):
                with self.assertRaises(FileNotFoundError):
                    verify.main()
                meta = {"root": str(audit.ROOT), "run": str(work)}
                verify.write(run / verify.MARKER, meta)
                with self.assertRaises(ValueError):
                    verify.main()
                self.assertTrue(work.exists())
                verify.write(run / verify.MARKER, dict(meta, run=str(run)))
                verify.main()
                self.assertFalse(work.exists())
                self.assertEqual(result.read_text(encoding="utf-8"), "test")


if __name__ == "__main__":
    unittest.main()
