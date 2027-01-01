#!/usr/bin/env python3
"""Exercise the real catalog and controlled drift without changing the checkout."""
import hashlib
import json
import os
import subprocess
import sys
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
        self.assertEqual(counts["skills"], len(audit.SKILLS))
        self.assertGreater(counts["features"], 0)
        self.assertTrue(uses["tests/vistas15/heads.json"])

    def test_detect_drift(self):
        original = audit.read
        camera = QA / "features/camera.md"
        for file, target, replacement, expected in [
            (audit.BASE / "README.md", "#공통-기록", "#삭제된-절", "missing heading"),
            (audit.BASE / "README.md", "$saejae-landmarks L", "$saejae-build L", "missing invocation example"),
            (audit.BASE / "README.md", "(saejae-level-review/SKILL.md)",
             "(saejae-terrain/SKILL.md)", "list once"),
            (audit.BASE / "saejae-level-review/SKILL.md", "(templates/iteration.md)",
             "(templates/stage-plan.md)", "unlinked guide"),
            (QA / "SKILL.md", 'doctor "$run"', 'doctor "$run" a', "invalid QA command"),
            (QA / "SKILL.md", 'python3 "$qa" doctor "$run"', 'python3 -B "$qa" doctro "$run"', "invalid QA command"),
            (QA / "features/README.md", "(camera.md)", "(save.md)", "feature index"),
            (camera, "## Gotchas", "## Other", "sections"),
            (camera, "shots.gd)", "not-found.gd)", "missing or external"),
            (camera, "heads.json a", "heads.json z", "shot keys"),
            (camera, "heads.json a", "heads.json aa", "shot keys"),
            (camera, "pines-water.json dgi", "pines-water.json dgj", "shot keys"),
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
        self.assertEqual(verify.shot_labels({"d": [shot + [121.6]]}, "d"), {"d": ["d-near"]})
        for rows in ([], [shot, shot], [shot + [True]], [shot + [float("inf")]], [shot[:-1]], [shot + ["unlcok"]], [shot + ["unlock"]], [["../out", 1, 2, 3, 4]],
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
                             ("tests/terrain_spec.gd", []),
                             ("jeongja/test_placement.gd", ["da"]),
                             ("seonghwang/test_journey.gd", ["1", "1"]),
                             ("gwan/test_gate.gd", ["g"]),
                             ("tests/vistas15/collision_digest.gd", ["--imediately"]),
                             ("tests/vistas15/leave_d.gd", ["a"])]:
            with self.subTest(script=script, args=args), patch.dict("os.environ", QA_MAP="all"), \
                    self.assertRaises(ValueError):
                verify.drive_inputs(audit.ROOT, Path(script), args)

    def test_no_empty_pass(self):
        for path, args, log in [
                ("tests/highpass/contract/title.gd", [], "HIGHPASS checks=0 failures=0"),
                ("tests/vistas15/leave_d.gd", [], "D_EXIT ticks=4 planted=476 freed=true originals=15"),
                ("jeongja/test_placement.gd", ["d", "a"], "[jeongja] d installed=true failures=0"),
                ("gwan/test_gate.gd", ["l"], "[gwan] PASS l, BOSS x, shut -> open, boss_reached x0"),
                ("seonghwang/test_journey.gd", ["1"], '[seonghwang] stages=["1"] failures=0'),
                ("tests/vistas15/bridge_walk.gd", ["a"], "[bridgehead] maps=a failures=0"),
                ("tests/fire_sources.gd", ["af"], "[fire_sources] a sources=7 failures=0"),
                ("grotto/test_prayer.gd", ["a"], "[prayer] maps=a failures=0"),
                ("hongye/test_bridges.gd", ["bf", "--fine"], '[hongye] links=["b_l1"] failures=0'),
                ("tools/woodland/shrubs/plant.gd", ["e", "--check"], "CHECK e 0 shrubs, 0 refused"),
                ("tools/woodland/shrubs/plant.gd", ["e", "--check"], "")]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                verify.check_drive(path, args, log)

    def test_asset_checks_require_every_path(self):
        files = [Path(p) for p in ("art/a.tscn", "art/b.png", "art/b.png.import", "gwan/ilju.glb")]
        art = hashlib.sha256(b"art/a.tscn\nart/b.png").hexdigest()
        model = hashlib.sha256(b"gwan/ilju.glb").hexdigest()
        with patch.object(verify, "game_files", return_value=files):
            for path, log, digest in (
                ("jeongja/test_paint.gd", f"[paint] PASS GLB=1 surfaces=24 paths={model}", model),
                ("tests/vistas15/art_resources.gd",
                 'ART_RESOURCES {"PackedScene":1,"CompressedTexture2D":1} paths=' + art + ' failures=0', art),
            ):
                verify.check_drive(path, [], log)
                for bad in ("", log + "\n" + log, log.replace(digest, "0" * 64), log.replace("1", "0", 1)):
                    with self.subTest(path=path, log=bad), self.assertRaises(ValueError):
                        verify.check_drive(path, [], bad)

    def test_collision_sequence_requires_all_maps_and_two_digests(self):
        path = "tests/vistas15/collision_digest.gd"
        rows = [f"SCENE {k} 10 {'a'*64} 20 {'b'*64}" for k in verify.FIELDS]
        verify.check_drive(path, [], "\n".join(rows))
        for bad in (rows[:-1], rows + rows[-1:], rows[::-1], [rows[0][:-1], *rows[1:]], rows + ["SCENE partial"]):
            with self.assertRaises(ValueError):
                verify.check_drive(path, [], "\n".join(bad))

    def test_early_exit_must_keep_normal_shapes(self):
        with tempfile.TemporaryDirectory() as name:
            run = Path(name)
            (run / "work").mkdir()
            out = run / "evidence"
            out.mkdir()
            rows = [f"SCENE {k} 10 {'a'*64} 20 {'b'*64}" for k in verify.FIELDS]
            with self.assertRaisesRegex(ValueError, "without --immediate"):
                verify.compare_collisions(run, out, rows, True)
            verify.compare_collisions(run, out, rows, False)
            verify.compare_collisions(run, out, rows, True)
            changed = rows.copy()
            changed[3] = changed[3][:-1] + "c"
            with self.assertRaisesRegex(ValueError, "changed on d"):
                verify.compare_collisions(run, out, changed, True)
            self.assertEqual(json.loads((out / "scenes.json").read_text()), changed)

    def test_waymark_distribution(self):
        path = "tests/waymarks/check.gd"
        ok = "[waymarks] a guardians=1 guides=2 failures=0\n[waymarks] b guardians=2 guides=2 failures=0"
        verify.check_drive(path, ["ab"], ok)
        for incomplete in (ok.splitlines()[1], ok.replace("guardians=2", "guardians=1"), ok.replace("guides=2", "guides=1")):
            with self.assertRaises(ValueError):
                verify.check_drive(path, ["ab"], incomplete)

    def test_campfire_locations_and_lights(self):
        path = "tests/campfire.gd"
        rows = ["[campfire] a fires=2 failures=0", "[fire_sources] a sources=6 failures=0",
                "[campfire] k fires=0 failures=0", "[fire_sources] k sources=4 failures=0"]
        ok = "\n".join(rows)
        verify.check_drive(path, ["ak"], ok)
        for incomplete in ("\n".join(rows[:-1]), ok.replace("fires=0", "fires=1"), ok.replace("fires=2", "fires=1")):
            with self.assertRaises(ValueError):
                verify.check_drive(path, ["ak"], incomplete)

    def test_mist_and_tree_survey_require_all_steps(self):
        mist = "tests/vistas15/pass_mist.gd"
        survey = "tools/woodland/audit/small_trees.gd"
        success = "[pass_mist] shut, climb, revisit: true boss_reached=1"
        trees = "TREES a count=5 crest=0 fixed=0\nTREES a ms=10"
        verify.check_drive(mist, [], success)
        verify.check_drive(survey, ["a"], trees)
        for path, args, lines in [(mist, [], success[:-1]+"2"), (survey, ["ab"], trees),
                                  (survey, ["a"], trees.splitlines()[0])]:
            with self.assertRaises(ValueError):
                verify.check_drive(path, args, lines)

    def test_exit_must_keep_originals_and_populate_after_four_ticks(self):
        path = "tests/vistas15/leave_d.gd"
        log = ("D_EXIT detached=true children=0\n"
               "D_EXIT ticks=0 planted=0 freed=true originals=15\n"
               "D_EXIT ticks=1 planted=0 freed=true originals=15\n"
               "D_EXIT ticks=4 planted=42 freed=true originals=15")
        verify.check_drive(path, [], log)
        for bad in (log.replace("42", "0"), log.replace("15", "1", 1), log.replace("ticks=1", "ticks=5")):
            with self.assertRaises(ValueError):
                verify.check_drive(path, [], bad)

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
    def test_frozen_tools_import_without_the_checkout(self):
        # A healthy first launch used to hide a broken placement tool in the QA copy.
        with tempfile.TemporaryDirectory() as name:
            project = Path(name)
            inventory = {}
            digest = verify.fingerprint(project, copy=True, inventory=inventory)
            self.assertEqual(digest, verify.fingerprint(project))
            self.assertEqual((project / VERIFY.relative_to(audit.ROOT)).read_bytes(), VERIFY.read_bytes())
            self.assertIn("main.tscn", inventory)
            self.assertNotIn("gwan/test_gate.gd", inventory)
            self.assertNotIn(VERIFY.relative_to(audit.ROOT).as_posix(), inventory)
            (project / VERIFY.relative_to(audit.ROOT)).write_text("# edited checker")
            self.assertNotEqual(digest, verify.fingerprint(project))
            for tool in ("tools/woodland/placement/run.py", "tests/reaudit/space/run.py"):
                result = subprocess.run([sys.executable, "-B", tool, "--help"], cwd=project,
                                        env={**os.environ, "PYTHONPATH": ""}, capture_output=True)
                self.assertEqual(result.returncode, 0, result.stderr)
            for filename in ("gate-l.json", "pines-water.json", "outlets.json"):
                sheet = project / verify.SHEETS / filename
                self.assertEqual(sheet.read_bytes(), (audit.ROOT / verify.SHEETS / filename).read_bytes())
            self.assertFalse((project / ".git").exists())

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
