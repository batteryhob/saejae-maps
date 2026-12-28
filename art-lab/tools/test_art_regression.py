"""Small binary fixtures and failure replays for the seasonal art gate."""
import json
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import art_regression as ar


def _uint(n):
    return struct.pack("<I", n)


def _text(s):
    return _uint(len(s)) + s.encode()


def _mesh(stone, tag, n=3):
    shader = "res://art/d/snow/leaves.gdshader" if not stone else "stone"
    vertices = b"".join(struct.pack("<fff", tag, 4.*(i % 3), 0.) for i in range(n))
    indices = struct.pack("<III", 0, 1, 2)
    extra = bytes(24*n) if not stone else b""  # vertex colors + snow UV
    return _uint(stone) + _uint(1) + _text(shader) + _uint(n) + vertices + _uint(3) + indices + extra


def _instance(key, flags, x, profile=1., mesh=0):
    return (_text(key) + _uint(mesh) + _uint(flags) +
            struct.pack("<16f", x, 0, 0, 1, 0, 0, 0, .75, 0, 0, 0, 1, 0, 0, 0, profile))


def _snapshot(mismatch=False, duplicate=False):
    data = _uint(13) + b"".join(_mesh(0, i, 5-(i-1)%3) for i in range(10))
    data += b"".join(_mesh(1, 10 if duplicate else 10+i) for i in range(3))
    data += bytes(12) + _uint(2) + _uint(3) + bytes(6 * 4)
    rows = [_instance("wall", ar.STONE | ar.FIXED, 1., mesh=10), _instance("pine", ar.FIXED, 2.),
            _instance("pine_0_2", ar.LEDGE, 3.)]
    for v in range(3):
        rows.append(_instance(f"gravel_{v}", ar.STONE, 4.+v, mesh=10+v))
        for lod in range(3):
            variant = v + int(mismatch and lod == 2)
            rows.append(_instance(f"willow_{lod}_{variant}", 0, -10.*v, .25, mesh=1+3*v+lod))
    return data + _uint(len(rows)) + b"".join(rows)


def _write(path, data):
    path.write_text(json.dumps(data), encoding="utf-8")


class ArtGate(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.binary = self.root / "d.bin"
        self.binary.write_bytes(_snapshot())
        self.audit_file = self.root / "tree-audit/d.json"
        self.audit = ar.save("d", self.binary, self.audit_file)
        self.placement = dict(after=dict(roots=5, models=11, stones=3, fixedMeshes=1),
                              meadow=dict(after=dict(tufts=100, silver=0)),
                              flora=dict(after={"fern": {"roots": 123}}))
        _write(self.root / "placement.json", {"d": self.placement})
        self.manifest = dict(mode="painted", baseline={"maps/d_data.gd": "revision1"},
                             treeAuditSha256={"d": ar._sha(self.audit_file)})
        _write(self.root / "manifest.json", self.manifest)
        files = patch.multiple(ar, SAMPLE=self.root/"sample.json", TARGETS=self.root/"targets.json")
        files.start()
        self.addCleanup(files.stop)
        camera = dict(origin=[5., 3., 0.], forward=[-1., 0., 0.], layout="revision1")
        _write(ar.SAMPLE, {"entry209": {"d": camera},
                           "maps": {"d": {"front209": 2, "trees": 5, "tree.willow": 3, "flora.fern": 123}}})
        _write(ar.TARGETS, {})

    def test_exact_model_count_and_protected_geometry(self):
        self.assertEqual(self.audit["species"], {"pine": 2, "willow": 3})
        self.assertEqual(self.audit["rocks"], {"gravel": 3})
        self.assertEqual(self.audit["fixedMeshes"], 1)
        self.assertEqual(self.audit["roots"][-1]["lods"], [0, 1, 2])
        self.assertEqual(self.audit["roots"][-1]["height"], 6)
        self.assertEqual(self.audit["roots"][-1]["profile"], 1)
        self.assertEqual(ar.measure("d", self.audit, self.placement)[1], [])

    def test_truncation_and_lod_variant_switch(self):
        for broken in (_snapshot()[:-1], _snapshot() + b"x", _snapshot(mismatch=True)):
            self.binary.write_bytes(broken)
            with self.assertRaises(ValueError):
                ar.capture(self.binary)

    def test_distinct_rock_labels_cannot_hide_reused_mesh(self):
        self.binary.write_bytes(_snapshot(duplicate=True))
        with self.assertRaisesRegex(ValueError, "identical geometry"):
            ar.capture(self.binary)

    def test_tree_scale_and_spatial_collapse_with_same_population(self):
        ar.review(self.root, "d", "Example D review")
        for root in self.audit["roots"]:
            if root["species"] == "willow":
                root["height"] *= .5
                root["x"] *= .01
        _write(self.audit_file, self.audit)
        self.manifest["treeAuditSha256"]["d"] = ar._sha(self.audit_file)
        _write(self.root / "manifest.json", self.manifest)
        errors = ar.check(self.root)
        self.assertIn("d: treeCells 2 < 3", errors)
        self.assertIn("d: height.willow 3.0 < 6.0", errors)

    def test_missing_lod_even_if_counts_changed_together(self):
        self.placement["after"]["models"] -= 1
        self.audit["models"] -= 1
        self.audit["roots"][-1]["lods"].pop()
        with self.assertRaisesRegex(ValueError, "LOD"):
            ar.measure("d", self.audit, self.placement)

    def test_missing_and_reversed_detail_on_every_host(self):
        for name in ("a", "b", "c", "d", "e", "f", "next"):
            for levels in ([0], [1], [0, 1], [0, 2], [1, 2], [0, 1, 2]):
                with self.subTest(name=name, levels=levels):
                    audit = json.loads(self.audit_file.read_text())
                    audit["map"] = name
                    audit["roots"][-1].update(lods=levels, vertices=[3, 4, 5])
                    audit["models"] -= 3-len(levels)
                    report = dict(self.placement, after=dict(self.placement["after"], models=audit["models"]))
                    with self.assertRaisesRegex(ValueError, "missing LOD|wrong geometry detail"):
                        ar.measure(name, audit, report, {"layout": "test"})

    def test_shifted_basis_rejected_even_at_same_root(self):
        before = _instance("willow_1_0", 0, -0., .25, mesh=2)
        after = before[:-52] + struct.pack("<f", .9) + before[-48:]
        self.binary.write_bytes(_snapshot().replace(before, after))
        with self.assertRaisesRegex(ValueError, "transform changed"):
            ar.capture(self.binary)

    def test_repeat_crosses_grid_boundary(self):
        # The pine pair from sparse release 610084d on map D, plus exact limits.
        first = dict(species="pine", x=-1.75, z=-189.75, flags=0, variant=1, profile=0)
        second = dict(first, x=2.451364, z=-193.484329)
        for other, expected in ((second, (1, 1)), (dict(second, profile=1), (1, 0)),
                                (dict(first, x=4.25), (1, 1)), (dict(first, x=6.25), (0, 1)),
                                (dict(first, x=6.251), (0, 0)), (dict(second, variant=2), (0, 0))):
            self.assertEqual(tuple(map(len, ar.repeats([first, other]))), expected)

    def test_same_mesh_with_two_different_profiles_at_eight_metres(self):
        tree = dict(species="pine", x=1., z=8., flags=0, variant=0, profile=2)
        pair = [tree, dict(tree, x=9., profile=1)]
        self.assertEqual(ar.repeats(pair), ([], []))
        self.assertEqual(len(ar.repeats(pair, model_radius=8)[0]), 1)

    def test_sector_edges_distance_pitch_and_exclusions(self):
        cam = dict(origin=[1., 10., 2.], forward=[0., -.6, -.8])
        roots = [dict(x=x, z=z, flags=0) for x, z in
                 [(1., -58.), (-9., -8.), (11., -8.), (11.01, -8.), (1., -58.01), (1., 2.), (1., 3.)]]
        roots += [dict(x=1., z=0., flags=f) for f in (ar.LEDGE, ar.FIXED)]
        self.assertEqual(ar.forward_count(roots, cam), 3)
        with self.assertRaisesRegex(ValueError, "209 camera"):
            ar.forward_count(roots, dict(cam, forward=[0., 1., 0.]))

    def test_front_sector_preserved_even_if_tree_totals_and_grid_coverage_match(self):
        ar.review(self.root, "d", "Three willows visible from the approach")
        # Move one tree behind the camera. The two left meet the historical
        # floor but fall below this revision's reviewed approach.
        self.audit["roots"][-1]["x"] += 100
        _write(self.audit_file, self.audit)
        self.manifest["treeAuditSha256"]["d"] = ar._sha(self.audit_file)
        _write(self.root / "manifest.json", self.manifest)
        self.assertEqual(ar.check(self.root), ["d: front209 2 < 3"])

    def test_review_requires_camera_for_same_layout(self):
        self.manifest["baseline"]["maps/d_data.gd"] = "revision2"
        _write(self.root / "manifest.json", self.manifest)
        with self.assertRaisesRegex(ValueError, "refresh the 209 camera"):
            ar.review(self.root, "d", "Old camera no longer valid")

    def test_empty_approach_cannot_be_approved_on_historically_empty_map(self):
        sample = ar._read(ar.SAMPLE)
        sample["maps"]["d"]["front209"] = 0  # Like the original A shot
        sample["entry209"]["d"]["forward"] = [1., 0., 0.]
        _write(ar.SAMPLE, sample)
        with self.assertRaisesRegex(ValueError, "empty 209 approach"):
            ar.review(self.root, "d", "No regression against the original sample")

    def test_artifacts_and_revision_are_pinned(self):
        with self.assertRaisesRegex(ValueError, "unreviewed map"):
            ar.validate(self.root)
        with self.assertRaisesRegex(ValueError, "reason"):
            ar.review(self.root, "d", " ")
        ar.review(self.root, "d", "Example D review")
        ar.validate(self.root)
        self.manifest["baseline"]["maps/d_data.gd"] = "revision2"
        _write(self.root / "manifest.json", self.manifest)
        with self.assertRaisesRegex(ValueError, "unreviewed map"):
            ar.validate(self.root)
        self.audit_file.write_text("{}", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "mesh audit"):
            ar.validate(self.root)

    def test_cannot_rebaseline_missing_willow_even_with_same_tree_total(self):
        for root in self.audit["roots"]:
            if root["species"] == "willow":
                root["species"] = "oak"
        self.audit["species"]["oak"] = self.audit["species"].pop("willow")
        _write(self.audit_file, self.audit)
        self.manifest["treeAuditSha256"]["d"] = ar._sha(self.audit_file)
        _write(self.root / "manifest.json", self.manifest)
        with self.assertRaisesRegex(ValueError, "missing tree.willow"):
            ar.review(self.root, "d", "Do not replace missing willows with oaks")

    def test_meadow_and_herb_loss_detected_without_any_rock_collision(self):
        ar.review(self.root, "d", "Example D review")
        self.placement["meadow"]["after"]["tufts"] -= 1
        self.placement["flora"]["after"]["fern"]["roots"] -= 1
        _write(self.root / "placement.json", {"d": self.placement})
        errors = ar.check(self.root)
        self.assertIn("d: tufts 99 < 100", errors)
        self.assertIn("d: flora.fern 122 < 123", errors)

    def test_six_map_build_cannot_offer_only_d(self):
        self.manifest["mode"] = "study"
        _write(self.root / "manifest.json", self.manifest)
        _write(ar.SAMPLE, {"maps": dict.fromkeys("abcdef", {})})
        with self.assertRaisesRegex(ValueError, "map set"):
            ar.validate(self.root)


if __name__ == "__main__":
    unittest.main()
