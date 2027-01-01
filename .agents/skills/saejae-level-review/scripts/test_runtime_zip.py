"""Missing files, unreviewed content or a stale measurement must block a handoff ZIP."""
import json
import os
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from runtime_zip import measured, write_package, verify_package
from runtime_files import copy_game
from stage import RUNTIME, files, fingerprint


class PackageTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.addCleanup(os.chdir, Path.cwd())
        game = self.root / "game"
        game.mkdir()
        os.chdir(game)
        for key in ["project.godot", "main.tscn", "src/map_root.gd", "fonts/NanumGothic-Bold.ttf",
                    "fonts/OFL.txt", "docs/demo.png", "tests/check.gd", ".godot/temporary"]:
            path = Path(key)
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_text(key)
        self.survey = self.root / "space.json"
        self.refresh()
        self.inputs = measured(self.survey)
        self.dest = self.root / "release.zip"

    def refresh(self):
        inputs = files(RUNTIME)
        self.survey.write_text(json.dumps({"runtime": fingerprint(inputs), "inputs": inputs}))

    def test_roundtrip(self):
        self.assertEqual(len(self.inputs), 5)
        write_package(self.dest, self.inputs)
        verify_package(self.dest, self.inputs)
        with self.assertRaises(FileExistsError):
            write_package(self.dest, self.inputs)
        with self.assertRaises(ValueError):
            write_package(Path("inside.zip"), self.inputs)
        with ZipFile(self.dest, "a") as z:
            z.writestr("docs/unused.png", b"unreviewed")
        with self.assertRaisesRegex(ValueError, "Unexpected"):
            verify_package(self.dest, self.inputs)

    def test_qa_and_survey_must_match_at_handoff(self):
        qa = self.root / "sources.json"
        sample = {"ready": True, "runtime": fingerprint(self.inputs), "files": len(self.inputs)}
        qa.write_text(json.dumps(sample))
        self.assertEqual(measured(self.survey, qa), self.inputs)
        for bad in (dict(sample, ready=False), dict(sample, files=0), {}):
            qa.write_text(json.dumps(bad))
            with self.assertRaisesRegex(ValueError, "QA"):
                measured(self.survey, qa)
        qa.write_text(json.dumps(sample))
        Path("src/map_root.gd").write_text("newer than the QA session")
        self.refresh()
        with self.assertRaisesRegex(ValueError, "QA"):
            measured(self.survey, qa)

    def test_bad_archive(self):
        for kind in ("missing", "changed", "traversal"):
            with self.subTest(kind=kind):
                with ZipFile(self.dest, "w") as z:
                    for key in self.inputs:
                        if key == "src/map_root.gd" and kind == "missing":
                            continue
                        value = "x" * len(key) if kind == "changed" else key
                        z.writestr("repo/" + key, value)
                    if kind == "traversal":
                        z.writestr("repo/../private", b"x")
                with self.assertRaises(ValueError):
                    verify_package(self.dest, self.inputs)

    def test_dirty_source(self):
        Path("src/.env").write_text("fixture")
        with self.assertRaisesRegex(ValueError, "differs"):
            measured(self.survey)
        self.refresh()
        with self.assertRaisesRegex(ValueError, "unexpected"):
            measured(self.survey)

    def test_game_and_review_files_in_one_tree(self):
        chosen = {"art/shared/paper.png", "art/shared/paper.png.import", "jeongja/stroke.png",
                  "jeongja/stroke.png.import", "jeongja/jeongja.glb",
                  "hongye/gureum_west.glb", "waymark/forks.json", "waymark/glyphs.png", "waymark/glyphs.png.import", "waymark/guide.glb",
                  "maps/a.tscn", "grotto/rock.glb", "pieces/a/a_cave.tscn", "art/d/field.gd"}
        skipped = {"hongye/gureum_west_Granite.jpg", "hongye/gureum_west_Granite.jpg.import",
                   "waymark/README.md", "waymark/guide.glb.import", "art/WOODLAND.md", "art/shared/paper.gdshader.uid", "grotto/test_prayer.gd", "src/work.tmp",
                   "grotto/rock_Granite.jpg", "grotto/rock.glb.import", "gwan/review/f.tscn",
                   "jeongja/maps/b.tscn", "jeongja/review.gd", "fonts/NanumGothic-Bold.ttf.import",
                   "jeongja/jeongja_Giwa.jpg", "jeongja/jeongja_Giwa.jpg.import",
                   "jeongja/maps/b.png", "jeongja/maps/b.png.import", "art/shared/lost.png.import"}
        for folder in ("seokdeung", "seonghwang", "hongye"):
            Path(folder).mkdir()
        for key in chosen | skipped:
            path = Path(key)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(key)
        self.assertEqual(set(files(RUNTIME)), set(self.inputs) | chosen)
        game = self.root / "player"
        copy_game(Path.cwd(), game)
        copied = {p.relative_to(game).as_posix() for p in game.rglob("*") if p.is_file()}
        self.assertEqual(copied, set(self.inputs) | chosen)
        for path in copied:
            self.assertEqual((game/path).read_bytes(), Path(path).read_bytes())
        Path("seokdeung").rmdir()
        with self.assertRaisesRegex(ValueError, "seokdeung"):
            files(RUNTIME)
        with self.assertRaisesRegex(FileNotFoundError, "seokdeung"):
            copy_game(Path.cwd(), self.root / "missing")

    def test_isolated_preart_copy(self):
        Path("maps").mkdir()
        Path("maps/a.tscn").touch()
        game = self.root / "player"
        copy_game(Path.cwd(), game)
        self.assertTrue((game / "maps/a.tscn").is_file())
        with self.assertRaises(FileExistsError):
            copy_game(Path.cwd(), game)
        with self.assertRaises(ValueError):
            copy_game(Path.cwd(), Path("src/nested"))

    def test_interim_survey(self):
        record = json.loads(self.survey.read_text())
        self.survey.write_text(json.dumps(record | {"partial": ["j"]}))
        with self.assertRaisesRegex(ValueError, "interim"):
            measured(self.survey)

    def test_missing_license(self):
        Path("fonts/OFL.txt").unlink()
        self.refresh()
        with self.assertRaisesRegex(ValueError, "license"):
            measured(self.survey)


if __name__ == "__main__":
    unittest.main()
