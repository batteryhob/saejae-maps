"""Private, temporary practice data only. Browser coverage is optional."""
import argparse
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

import observe


def practice(stage):
    def field(key):
        return dict(first=[["start", 0], ["pause", 30], ["resume", 30], ["finish", 60]],
                    explore=[["start", 0], ["return", 100], ["finish", 150]],
                    **{name: f"연습 {key} {name}" for name in observe.TEXT})

    config = configs[stage]
    return dict(format=config["format"], stage=stage, runtime=config["runtime"], session="0000000000000000",
                experience="practice", consent=True, redacted=True, outside_help=False,
                fields={k: field(k) for k in config["names"]})


class RecordTest(unittest.TestCase):
    def test_scoped_shape(self):
        from experience import KNOWN, number, text
        for stage in configs:
            data = observe.records(practice(stage), configs[stage])
            plays = data["playtest.json"]
            self.assertEqual(list(plays["fields"]), KNOWN[stage])
            self.assertEqual(plays["runtime"], configs[stage]["runtime"])
            for key, play in plays["fields"].items():
                log = data[key+".json"]
                self.assertEqual((log["stage"], log["kind"], log["id"]), (stage, "observer-log", key))
                self.assertEqual(log["runtime"], plays["runtime"])
                self.assertEqual(play["notes"], f'docs/evidence/first-play/{plays["session"]}/{key}.json')
                self.assertEqual((play["kind"], play["verdict"]), ("practice", "hold"))
                self.assertFalse(play["unaided"])
                self.assertTrue(play["completed"])
                self.assertTrue(all(text(play[k]) for k in ("landmark", "choice", "return", "fatigue", "value")))
                self.assertNotEqual(log["observed"], log["reported"])
                for k, s in (("first_s", .06), ("explore_s", .15)):
                    self.assertTrue(number(play[k]))
                    self.assertEqual(play[k], s)
                    self.assertEqual(play[k], log[k])
            self.assertEqual(len(list(observe.warnings_for_review(data))), 3)

    def test_intervention_and_abandonment(self):
        raw = practice(1)
        raw["experience"] = "fresh"
        raw["fields"]["b"]["first"].insert(1, ["help", 15])
        raw["fields"]["c"]["explore"][-1] = ["stop", 120]
        raw["fields"]["c"]["value"] = "미측정"
        data = observe.records(raw, configs[1])
        fields = data["playtest.json"]["fields"]
        self.assertTrue(all(not f["unaided"] and f["verdict"] == "hold" for f in fields.values()))
        self.assertFalse(fields["c"]["completed"])
        self.assertEqual(data["c.json"]["explore_status"], "stop")
        self.assertEqual(len(list(observe.warnings_for_review(data))), 5)
        raw["fields"]["b"]["first"].pop(1)
        raw["outside_help"] = True
        fields = observe.records(raw, configs[1])["playtest.json"]["fields"]
        self.assertTrue(all(not f["unaided"] for f in fields.values()))

    def test_reject_bad_order_privacy_and_overrides(self):
        for changes in ({"consent": False}, {"redacted": False}, {"runtime": "wrong"}, {"stage": True},
                        {"session": "../xx"}, {"verdict": "pass"}, {"experience": "unknown"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                observe.records({**practice(1), **changes}, configs[1])
        bad = ([], [["start", 0]], [["start", 1], ["finish", 3]], [["start", 0], ["finish", 0]],
               [["start", 0], ["pause", 1], ["resume", 3], ["finish", 4]],
               [["start", 0], ["hidden", 2], ["resume", 2], ["finish", 1]],
               [["start", 0], ["stop", 4], ["start", 0]], [["start", 0], ["finish", True]])
        for patch in [dict(first=e) for e in bad] + [dict(note="unknown"), dict(value="@"), dict(choice="https://invalid")]:
            raw = practice(1)
            raw["fields"]["a"].update(patch)
            with self.subTest(patch=patch), self.assertRaises(ValueError):
                observe.records(raw, configs[1])
        raw = practice(1)
        raw["fields"]["c"]["first"][-1][0] = "stop"
        with self.assertRaises(ValueError):
            observe.records(raw, configs[1])

    def test_split_no_overwrite(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            target = Path(folder)
            src = target / "practice.json"
            raw = practice(2)
            src.write_text(observe.encode(raw), encoding="utf-8")
            observe.split(configs, src, target)
            self.assertEqual({p.name for p in (target/raw["session"]).iterdir()},
                             {"playtest.json", "d.json", "e.json", "f.json"})
            with self.assertRaises(FileExistsError):
                observe.split(configs, src, target)
            src.write_text('{"stage":1, "stage":2}', encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "중복"):
                observe.split(configs, src, target)


class BrowserTest(unittest.TestCase):
    def test_offline_phone(self):
        if not browser_path:
            self.skipTest("Add --browser /path/to/chromium to run touch UI tests")
        from playwright.sync_api import expect, sync_playwright
        with tempfile.TemporaryDirectory() as folder, sync_playwright() as pw:
            root = Path(folder)
            observe.build(configs, root/"bundle")
            browser = pw.chromium.launch(executable_path=str(browser_path), headless=True,
                                         args=["--disable-background-networking"])
            for stage, config in configs.items():
                with self.subTest(stage=stage):
                    ctx = browser.new_context(offline=True, is_mobile=True, has_touch=True,
                                              viewport={"width": 320, "height": 720})
                    errors = []
                    ctx.on("request", lambda r: errors.append(r.url) if r.url.startswith("http") else None)
                    html = next((root/"bundle").glob(f"stage{stage}-*.html")).read_text(encoding="utf-8")

                    def page():
                        p = ctx.new_page()
                        p.set_default_timeout(10000)
                        p.on("pageerror", lambda e: errors.append(str(e)))
                        p.set_content(html)
                        return p

                    def save(p, path):
                        p.locator("#redact").check()
                        with p.expect_download() as downloaded:
                            p.tap("#download")
                        downloaded.value.save_as(path)
                        self.assertEqual(p.input_value("#raw"), path.read_text(encoding="utf-8"))

                    p = page()
                    self.assertTrue(p.is_disabled("#start"))
                    p.select_option("#experience", "practice")
                    self.assertTrue(p.is_disabled("#start"))
                    p.locator("#consent").check()
                    ids = list(config["names"])
                    p.tap("#map-"+ids[1])
                    self.assertTrue(p.is_disabled("#start"))
                    p.tap("#map-"+ids[0])
                    p.tap("#start")
                    self.assertTrue(p.is_disabled("#download"))
                    self.assertTrue(p.is_disabled("#map-"+ids[1]))
                    self.assertTrue(p.is_disabled("[data-phase=explore]"))
                    p.tap("[data-mark=discover]")
                    p.tap("#start")
                    p.tap("#download")
                    self.assertIn("개인 정보", p.inner_text("#warning"))
                    p.fill("#note-observed", "x@example.invalid")
                    p.locator("#redact").check()
                    p.tap("#download")
                    self.assertIn("연락처", p.inner_text("#warning"))
                    p.fill("#note-observed", "연습")
                    src = root/"paused.json"
                    save(p, src)
                    sid = p.inner_text("#sid")
                    p.close()
                    p = page()
                    p.set_input_files("#load", src)
                    expect(p.locator("#status")).to_have_text("일시 정지")
                    self.assertEqual(sid, p.inner_text("#sid"))
                    for phase in ("first", "explore"):
                        p.tap(f"[data-phase={phase}]")
                        for key in ids:
                            p.tap("#map-"+key)
                            p.tap("#start")
                            p.tap("[data-mark=choice]")
                            p.tap("#finish")
                            self.assertTrue(p.is_hidden("#start"))
                            if phase == "explore":
                                for name in observe.TEXT:
                                    p.fill("#note-"+name, f"연습 {key} {name}")
                        self.assertTrue(p.evaluate("document.documentElement.scrollWidth <= innerWidth"))
                    src = root/"finished.json"
                    save(p, src)
                    with contextlib.redirect_stdout(io.StringIO()):
                        observe.split(configs, src, root)
                    plays = json.loads((root/sid/"playtest.json").read_text(encoding="utf-8"))
                    for field in plays["fields"].values():
                        self.assertEqual((field["verdict"], field["kind"]), ("hold", "practice"))
                        self.assertTrue(field["completed"])
                    p.set_viewport_size({"width": 1100, "height": 900})
                    self.assertTrue(p.evaluate("document.documentElement.scrollWidth <= innerWidth"))
                    tampered = json.loads(src.read_text(encoding="utf-8"))
                    tampered["runtime"] = "wrong"
                    src.write_text(observe.encode(tampered), encoding="utf-8")
                    p.set_input_files("#load", src)
                    expect(p.locator("#warning")).to_contain_text("실행본")
                    self.assertEqual(errors, [])
                    ctx.close()
            browser.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path.cwd())
    parser.add_argument("--browser", type=Path)
    opts = parser.parse_args()
    browser_path = opts.browser.resolve() if opts.browser else None
    configs = observe.current(opts.source.resolve())
    unittest.main(argv=[__file__], verbosity=2)
