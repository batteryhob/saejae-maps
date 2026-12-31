"""Small geometry, log, and provenance tests. Never writes a session or acceptance record."""
import copy
import gzip
import json
from pathlib import Path
import tempfile
import unittest

from logs import Trace, cell, stream
from overlay import Sheet, spans, compare, verify_routes


def field():
    return dict(origin=[-3.,-3.], size=[4,4], bands=dict(main={0}, near={1,2}, far={3}), reach={0,1,2,3},
                arenas={"a_a1":dict(center=[-3.,0.,-3.], floor="a_f1",radius=.75)})


def phase():
    return dict(phase="000-map", ticks=4, between=0, frames={"a":dict(ground=4)}, arenas={},
                cells={"a":{0,1,8}}, frames_sha256="fixture", events_sha256="fixture")


class Tests(unittest.TestCase):
    def test_gate_snapshot_precedes_feedback_in_spring(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            (folder/"result.json").write_text("{}")
            def feed(stage, tag, lag):
                (folder/"run.json").write_text(json.dumps(dict(stage=stage)))
                data = dict(event=tag, tick=50+lag, data=dict(frame=dict(tick=50)))
                path = folder/"events.jsonl"
                path.write_text(json.dumps(data)+"\n")
                trace = Trace({})
                list(trace.lines(path))
                self.assertEqual(trace.checks, {50:dict(tick=50)})
            feed(1, "gate_checked", 0)
            for tag in ("gate_checked", "gate_feedback"):
                feed(2, tag, 24)
                for lag in (0, 23, 25):
                    with self.assertRaises(ValueError):
                        feed(2, tag, lag)
            for stage,tag in ((1,"gate_checked"),(2,"picked")):
                with self.assertRaises(ValueError):
                    feed(stage,tag,24)

    def test_cells(self):
        g = field()
        self.assertEqual(cell([-3,9,-3],g),0)
        self.assertEqual(cell([-1.5,160,-3],g),1)
        self.assertEqual(cell([-1.5,0,-1.5],g),5)
        self.assertIsNone(cell([-3.001,0,-3],g))
        self.assertIsNone(cell([3,0,-3],g))
        self.assertEqual(spans({9,8,2,0,1,5}), [[0,3],[5,1],[8,2]])

    def test_projection_and_repeats(self):
        sheet = Sheet({"a":field()})
        def record(name, ident):
            return dict(name=name,profile_sha256=ident,phases=[phase()])
        sheet.add(record("one","x"))
        sheet.add(record("copied","x"))
        sheet.add(record("shared","y"))
        row = sheet.summarize("a",dict(title="fixture",bounds_m=[6,6],grid_sha256="fixture"))
        self.assertEqual(sheet.ticks,4)
        self.assertEqual(sheet.duplicate_phases,1)
        self.assertEqual(sheet.aliases,{"copied":"one"})
        self.assertEqual(row["distinct_ground_cells"],3)
        self.assertEqual(row["outside_reached"],1)
        self.assertEqual(row["bands"]["main"]["sampled"],1)
        self.assertEqual(row["bands"]["near"]["no_sample"],1)
        self.assertEqual(row["bands"]["far"]["sampled"],0)
        self.assertIsNone(row["arena_contacts"]["a_a1"])

    def test_stream(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)/"test.jsonl"
            gzip.open(str(p)+".gz","wb").close()
            with stream(p) as compressed:
                self.assertEqual(compressed.read(),b"")
            p.touch()
            with self.assertRaises(ValueError), stream(p):
                pass

    def test_ground_only_and_same_floor(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp)/"000-map"
            f.mkdir()
            (f/"argv.json").write_text(json.dumps(["--headless","--fixed-fps","60","--script","pad.gd",
                                                    "--path",str(Path(tmp)/"project")]))
            ground = dict(map="a",pos=[-3.,0.,-3.],on_floor=True,state="ground",paused=False,floor="a_f1")
            masks = [dict(state="climb"),dict(on_floor=False),dict(paused=True),dict(floor="a_f2"),{}]
            frames = [dict(ground|v,tick=i+1) for i,v in enumerate(masks)]
            obj = Trace({"a":field()})
            obj.events = "fixture"
            obj.result = dict(last_frame=frames[-1],distance_m=0.,distance_xz=0.)
            obj.checks = {}
            list(obj.frames(frames,f))
            result = obj.phases[0]
            self.assertEqual(result["cells"]["a"],{0})
            self.assertEqual(result["frames"]["a"]["ground"],2)
            self.assertEqual(result["arenas"]["a_a1"]["tick"],5)
            self.assertEqual(result["arenas"]["a_a1"]["ticks"],1)
            obj.checks = {5:frames[3]}
            with self.assertRaises(ValueError):
                list(obj.frames(frames,f))

    def test_prior_and_route_hashes(self):
        record = dict(name="one",profile_sha256="x",manifest_sha256="y",plan_sha256="z",phases=[phase()])
        old = dict(format="fixture",runtime="r",project_sha256="g",cell_m=1.5,engine="v",profiles=[record],
                   fields={"a":dict(grid_sha256="w")},duplicate_profiles={})
        latest = copy.deepcopy(old)
        compare(old, latest)
        latest["profiles"][0]["profile_sha256"] = "changed"
        with self.assertRaises(ValueError):
            compare(old, latest)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/"report.json"
            row = dict(run="one",plan_sha256="z",frames_sha256="fixture",events_sha256="fixture")
            routes = dict(runtime="r",project_sha256="g",cases={"case":row})
            path.write_text(json.dumps(routes))
            self.assertEqual(verify_routes(path,old),["one"])
            row["events_sha256"] = "changed"
            path.write_text(json.dumps(routes))
            with self.assertRaises(ValueError):
                verify_routes(path,old)


if __name__ == "__main__":
    unittest.main(verbosity=2)
