"""Small counterexamples for the five-stage report. No generated gameplay evidence."""
import hashlib
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from review import check_pad_launch, check_project, check_route, pad_frames


def fixture():
    reports = []
    for stage, (a, b, c), marks in (
            (1, "abc", [["lesson", "climb"]]),
            (2, "def", [["taken", "f_skirt"]]),
            (3, "ghi", [["taken", k + "_trace"] for k in "ghi"]),
            (4, "jkl", [["taken", "j_story"], ["taken", "l_help"]]),
            (5, "mno", [])):
        first, second = (a+b).upper(), (b+c).upper()
        phase = dict(mode="new", arrivals=[[a, "start"], [b, first], [c, second]],
                     portals=[f"{a}>{first}>{b}", f"{b}>{second}>{c}"],
                     marks=marks, gate=["open"], boss_events=1, tail_framed={k: 0 for k in (a,b,c)})
        reports.append(dict(stage=stage, pad=True, partial=False, engine="fixture", phases=[phase]))
    return reports


class RouteTest(unittest.TestCase):
    def test_imported_project(self):
        with TemporaryDirectory() as folder:
            project = Path(folder)
            files = {'project.godot', 'src/setup.gd', 'gwan/doors.glb', 'hongye/gureum_west.glb', 'fonts/font.ttf'}
            generated = {'.godot/imported/cache.ctex', 'src/setup.gd.uid', 'fonts/font.ttf.import',
                         'hongye/gureum_west_Pine.jpg', 'hongye/gureum_west_Pine.jpg.import',
                         'gwan/doors.glb.import', 'gwan/doors_Granite.jpg', 'gwan/doors_Granite.jpg.import'}
            for name in files | generated:
                path = project / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.touch()
            hashes = dict.fromkeys(files, hashlib.sha256(b'').hexdigest())
            check_project(project, hashes)
            for name in ('extra.gd', 'src/extra.tscn', 'gwan/other_Granite.jpg', 'src/setup.gd.import',
                         'hongye/gureum_west_unknown.jpg', 'hongye/gureum_east_Pine.jpg.import'):
                path = project / name
                path.touch()
                with self.subTest(extra=name), self.assertRaises(ValueError):
                    check_project(project, hashes)
                path.unlink()
            (project / 'src/setup.gd').write_text('changed')
            with self.assertRaises(ValueError):
                check_project(project, hashes)

    def test_controller_invocation(self):
        run = Path('/runs/one')
        drivers = ('pad.gd', 'spring.gd', 'tail_sight.gd', 'transit.gd')
        hashes = {f: hashlib.sha256(Path(__file__).with_name(f).read_bytes()).hexdigest() for f in drivers}
        meta = dict(pad=True, render=False, stage=1, sha256=hashes)
        argv = ['godot', '--fixed-fps', '60', '--path', '/runs/one/project', '--headless',
                '--script', '/runs/one/pad.gd', '--', '--log=/runs/one/000-new', '--stage=1']
        check_pad_launch(run, meta, argv, [])
        for op, name in [('climb', 'adapter.gd'), ('clearing', 'clearing.gd')]:
            steps = [{'op': op}]
            with self.subTest(missing=name), self.assertRaises(ValueError):
                check_pad_launch(run, meta, argv, steps)
            hashes[name] = 'different'
            with self.subTest(changed=name), self.assertRaises(ValueError):
                check_pad_launch(run, meta, argv, steps)
            hashes[name] = hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
            check_pad_launch(run, meta, argv, steps)
            del hashes[name]
        for i, bad in [(2, '30'), (4, '/other/project'), (7, '/runs/one/spring.gd'), (10, '--stage=2')]:
            with self.subTest(arg=i), self.assertRaises(ValueError):
                check_pad_launch(run, meta, argv[:i] + [bad] + argv[i + 1:], [])
        hashes.pop('pad.gd')
        with self.assertRaises(ValueError):
            check_pad_launch(run, meta, argv, [])

    def test_button_edges(self):
        frames = [dict(tick=1, step=-1, hold={'interact': 1.0}),
                  dict(tick=2, step=0, hold={'move_forward': .7})]
        press = dict(tick=0, data=dict(at_tick=1, button=10, pressed=True))
        release = dict(tick=1, data=dict(at_tick=2, button=10, pressed=False))
        self.assertEqual(list(pad_frames(frames, [press, release])), frames)
        for bad in ([], [press], [press, press, release], [dict(press, tick=1), release],
                    [press, release, release]):
            with self.subTest(events=bad), self.assertRaises(ValueError):
                list(pad_frames(frames, bad))
        for hold in ({'unbound': 1}, {'interact': .5}, {'interact': 1, 'move_back': 1.1}):
            with self.subTest(hold=hold), self.assertRaises(ValueError):
                list(pad_frames([dict(frames[0], hold=hold), frames[1]], [press, release]))

    def test_complete_order(self):
        rows = fixture()
        check_route(rows)
        for incomplete in (rows[:-1], rows[::-1], rows[:4] + [rows[0]]):
            with self.assertRaises(ValueError):
                check_route(incomplete)

    def test_shortcuts(self):
        for key, value in (("arrivals", [["g", "start"], ["i", "HI"]]),
                           ("tail_framed", {}), ("tail_framed", {"g": 0, "i": 0}),
                           ("portals", ["g>GH>h"]), ("marks", []), ("mode", "resume"),
                           ("gate", ["shut"]), ("boss_events", 2)):
            with self.subTest(key=key):
                rows = fixture()
                rows[2]["phases"][0][key] = value
                with self.assertRaises(ValueError):
                    check_route(rows)

    def test_mixed_conditions(self):
        for update in (dict(engine="other"), dict(partial=True), dict(pad=False)):
            rows = fixture()
            rows[0].update(update)
            with self.assertRaises(ValueError):
                check_route(rows)


if __name__ == "__main__":
    unittest.main()
