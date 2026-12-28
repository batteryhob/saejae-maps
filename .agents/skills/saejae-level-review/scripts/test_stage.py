"""Small negative fixtures for the stage rules, independent of stage 1 coordinates."""
import copy
import unittest
from stage import new, validate, evidence


def sample():
    ids = list("def")
    fields = []
    for i, n in enumerate(ids):
        stones = [n+"_1", n+"_2"] if i == 0 else [n+"_1"]
        fields.append(dict(id=n, walls=1, arenas=1, routes=1, beats=1, prayers=[n+"_p"],
                           plinths=[n+"_t"], foxes=[n+"_f"], stones=stones, targets=[
                               [s, "stone"] for s in stones], portals={}))
    fields[1]["targets"].append(["e_smith", "artisan"])
    fields[2]["targets"].append(["f_chief", "midboss"])
    for a, b in zip(fields, fields[1:]):
        door = a["id"]+b["id"]
        a["portals"][door] = b["id"]
        b["portals"][door] = a["id"]
    for m in fields:
        m["special"] = []
        m["npcs"] = {key: role for key, role in m["targets"] if role != "stone"}
        m["owned"] = m["prayers"]+m["foxes"]+m["plinths"]+[key for key, _ in m["targets"]]
    return ids, fields


class StageTest(unittest.TestCase):
    def test_summer_cannot_reuse_previous_survey(self):
        new(3, list("ghi"))
        for ids in ("def", "ihg", "ghf"):
            with self.assertRaisesRegex(ValueError, "registered stage"):
                new(3, list(ids))
        new(4, list("jkl"))

    def test_permutation(self):
        ids, fields = sample()
        validate(ids, fields)
        for key in ["walls", "routes", "prayers", "foxes", "plinths", "stones", "targets", "portals"]:
            with self.subTest(key=key):
                bad = copy.deepcopy(fields)
                bad[1][key] = type(bad[1][key])()
                with self.assertRaises(ValueError):
                    validate(ids, bad)

    def test_broken_door(self):
        ids, fields = sample()
        fields[0]["portals"] = {"other": "e"}
        with self.assertRaises(ValueError):
            validate(ids, fields)

    def test_duplicate_pin(self):
        ids, fields = sample()
        fields[0]["targets"][1] = fields[0]["targets"][0]
        with self.assertRaises(ValueError):
            validate(ids, fields)

    def test_ownership(self):
        for wrong in ("d_other", "e_f"):
            ids, fields = sample()
            fields[1]["owned"].append(wrong)
            with self.assertRaises(ValueError):
                validate(ids, fields)

    def test_npc_inventory(self):
        for state in ("unknown", "extra"):
            ids, fields = sample()
            if state == "extra":
                fields[1]["owned"].append("e_two")
                fields[1]["npcs"]["e_two"] = "artisan"
            else:
                fields[1]["npcs"] = {}
            with self.assertRaises(ValueError):
                validate(ids, fields)

    def test_unreviewed(self):
        with self.assertRaises(ValueError):
            evidence(new(2, list("def")))
        for invalid in [list("ddd"), list("defe"), ["d_spring","e","f"], ["d","e"]]:
            with self.assertRaises(ValueError):
                new(2, invalid)


if __name__ == "__main__":
    unittest.main()
