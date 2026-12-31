#!/usr/bin/env python3
"""Exercise the real catalog and controlled drift without changing the checkout."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import audit
import verify

QA = audit.BASE / "saejae-integration-qa"
VERIFY = QA / "scripts/verify.py"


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
            (camera, "heads.json a", "heads.json aa", "shot keys"),
            (camera, 'walk "$run" h', 'walk "$run" hh', "invalid walk keys"),
            (camera, "capture \"$run\" tests/vistas15/heads.json a",
             'drive "$run" hongye/test_bridges.gd a b f', "invalid driver inputs"),
            (camera, "capture \"$run\"", "caputre \"$run\"", "invalid QA command"),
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

    def test_code_is_not_a_link_and_python_is_checked(self):
        page = QA / "features/camera.md"
        original = audit.read
        snippet = "\n```bash\npython3 - <<'PY'\napi['task'](Path(dest))\nPY\n```\n"
        with patch.object(audit, "read", lambda p: original(p) + (snippet if p == page else "")):
            self.assertEqual(audit.audit()[0], [])
            snippet = snippet.replace("api['task']", "api[")
            self.assertTrue(any("invalid inline Python" in err for err in audit.audit()[0]))
            snippet = "\n```json\n[[1,,2]]\n```\n"
            self.assertTrue(any("invalid JSON" in err for err in audit.audit()[0]))


class ProofTests(unittest.TestCase):
    def test_camera_inputs(self):
        shot = ["near", 1, 2, 0, -20]
        self.assertEqual(verify.shot_labels({"a": [shot]}, "a"), {"a": ["a-near"]})
        for rows in ([], [shot, shot], [shot[:-1]], [shot + ["unlcok"]], [shot + ["unlock"]], [["../out", 1, 2, 3, 4]],
                     [[1, 2, 3, 4, 5]], [["x", 1, 2, float("nan"), 4]]):
            with self.subTest(rows=rows), self.assertRaises(ValueError):
                verify.shot_labels({"a": rows}, "a")

    def test_open_gate_requires_a_moving_door_only_on_known_close_views(self):
        shot = ["entry", -303, -38, 85.5, 8, "unlock"]
        row = dict(tag="l-entry", assets={"gate": True}, on_floor=True, ok=True, gate="open", left=0)
        verify.check_shot("far.json", shot, row)
        with self.assertRaises(ValueError):
            verify.check_shot("tests/vistas15/approaches.json", shot, row)
        verify.check_shot("tests/vistas15/approaches.json", shot, dict(row, left=88))

    def test_driver_preconditions(self):
        for script, args in [("tests/vistas15/bridge_walk.gd", [""]),
                             ("tests/vistas15/bridge_walk.gd", ["d"]),
                             ("tests/vistas15/bridge_walk.gd", ["a", "b"]),
                             ("hongye/test_bridges.gd", ["a", "b", "f", "--fine"]),
                             ("tools/woodland/shrubs/plant.gd", ["a"]),
                             ("tests/terrain_spec.gd", [])]:
            with self.subTest(script=script, args=args), patch.dict("os.environ", QA_MAP="all"), \
                    self.assertRaises(ValueError):
                verify.drive_inputs(audit.ROOT, Path(script), args)

    def test_no_empty_pass(self):
        for path, args, log in [
                ("tests/vistas15/bridge_walk.gd", ["a"], "[bridgehead] maps=a failures=0"),
                ("tests/fire_sources.gd", ["af"], "[fire_sources] a sources=7 failures=0"),
                ("grotto/test_prayer.gd", ["a"], "[prayer] maps=a failures=0"),
                ("hongye/test_bridges.gd", ["bf", "--fine"], '[hongye] links=["b_l1"] failures=0'),
                ("tools/woodland/shrubs/plant.gd", ["e", "--check"], "CHECK e 0 shrubs, 0 refused"),
                ("tools/woodland/shrubs/plant.gd", ["e", "--check"], "")]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                verify.check_drive(path, args, log)

    def test_partial_walk_still_requires_forest_and_summit(self):
        import seasonal_play
        with tempfile.TemporaryDirectory() as name, patch.object(seasonal_play, "png", return_value="ok"):
            directory = Path(name)
            path = directory / "hk.log"
            tags = ["h", "h-forest", "k", "k-high"]
            lines = [f"NINE {t} hill floor=120 distance=3.96 at=(1, 2, 3) instances={{}}" for t in tags]
            for missing in (1, 3, None):
                rows = [line for i, line in enumerate(lines) if i != missing]
                path.write_text("\n".join(rows + ["NINE hk failures=0"]), encoding="utf-8")
                if missing is not None:
                    with self.assertRaises(ValueError):
                        seasonal_play.walks(directory, ["hk"])
                else:
                    self.assertEqual(list(seasonal_play.walks(directory, ["hk"])), tags)

    def test_resume_proof_requires_actions_save_and_every_frame(self):
        with tempfile.TemporaryDirectory() as name:
            dest = Path(name)
            phase, report = {"start": "resume", "steps": [{}]}, {"step": 0, "ticks": 2, "saves": []}
            events = ["arrival_ready", "resume_check", "begin", "end", "result"]
            for omit in ["resume_check", "end", "frame", None]:
                rows = [json.dumps({"event": e, "step": 0}) for e in events if e != omit]
                (dest / "events.jsonl").write_text("\n".join(rows))
                (dest / "frames.jsonl").write_text('{"tick":1}\n' + ('' if omit == "frame" else '{"tick":2}\n'))
                if omit:
                    with self.assertRaises(ValueError):
                        verify.check_phase(dest, phase, report)
                else:
                    verify.check_phase(dest, phase, report)
                    with self.assertRaises(ValueError):
                        verify.check_phase(dest, phase, dict(report, saves=["a_prayer"]))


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

    def test_import_changes_are_detected(self):
        with tempfile.TemporaryDirectory() as name:
            project = Path(name)
            cache = project / ".godot/imported"
            cache.mkdir(parents=True)
            scene = cache / "house.scn"
            scene.write_bytes(b"approved")
            baseline = verify.imported_tree(project)
            scene.write_bytes(b"different")
            self.assertNotEqual(baseline, verify.imported_tree(project))
            scene.unlink()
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
                work.mkdir()
                verify.main()
                self.assertTrue(work.exists(), "a second cleanup must not remove a reused path")


if __name__ == "__main__":
    unittest.main()
