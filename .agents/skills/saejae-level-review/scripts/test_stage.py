"""Small negative fixtures for the stage rules, independent of stage 1 coordinates."""
import copy
import unittest
from experience import KNOWN
from stage import RULES, new, validate, evidence


def sample(stage=2):
    ids = KNOWN[stage]
    rule = RULES[stage]
    fields = []
    for i, n in enumerate(ids):
        stones = [n+"_1", n+"_2"] if i == 0 else [n+"_1"]
        fields.append(dict(id=n, walls=1, arenas=1, routes=1, beats=1, prayers=[n+"_p"],
                           plinths=[n+"_t"], foxes=[n+"_f"], stones=stones, targets=[
                               [s, "stone"] for s in stones], portals={}, grounds=[n+"_a1"],
                           sites=[n+"_a1"]*2, scenery=[[n+"_k", rule["scenery"], n+"_a1"]] if rule["scenery"] else [],
                           items={key: item for key, item in rule["quest"].items() if key.startswith(n+"_")},
                           gates={"BOSS": list(rule["requires"])} if i == 2 else {}))
    fields[1]["targets"].append([ids[1]+"_smith", "artisan"])
    fields[2]["targets"].append([ids[2]+"_chief", "midboss"])
    for a, b in zip(fields, fields[1:]):
        door = a["id"]+b["id"]
        a["portals"][door] = b["id"]
        b["portals"][door] = a["id"]
    for m in fields:
        m["special"] = list(m["gates"])
        m["npcs"] = {key: role for key, role in m["targets"] if role != "stone"}
        m["owned"] = (m["prayers"]+m["foxes"]+m["plinths"]+[key for key, _ in m["targets"]]
                      + [key for key, _, _ in m["scenery"]] + list(m["items"]))
    return ids, fields


class StageTest(unittest.TestCase):
    def test_summer_cannot_reuse_previous_survey(self):
        new(3, list("ghi"))
        for ids in ("def", "ihg", "ghf"):
            with self.assertRaisesRegex(ValueError, "registered stage"):
                new(3, list(ids))
        new(4, list("jkl"))

    def test_autumn_and_winter_are_registered(self):
        new(5, list("mno"))
        for stage, wrong in ((4, "ghi"), (4, "mno"), (4, "lkj"), (5, "jkl"), (5, "mon"), (5, "pqr")):
            with self.subTest(stage=stage, ids=wrong), self.assertRaisesRegex(ValueError, "registered stage"):
                new(stage, list(wrong))

    def test_permutation(self):
        for stage in KNOWN:
            ids, fields = sample(stage)
            validate(ids, fields)
            for key in ["walls", "routes", "prayers", "foxes", "plinths", "stones", "targets", "portals", "sites"]:
                with self.subTest(stage=stage, key=key):
                    bad = copy.deepcopy(fields)
                    bad[1][key] = type(bad[1][key])()
                    with self.assertRaises(ValueError):
                        validate(ids, bad)

    def test_first_stage_has_only_climb_and_no_required_scenery(self):
        ids, fields = sample(1)
        self.assertEqual(fields[2]["gates"], {"BOSS": ["climb"]})
        self.assertFalse(any(m["scenery"] for m in fields))
        fields[0]["scenery"].append(["a_leaf", "leaf", "a_a1"])
        with self.assertRaisesRegex(ValueError, "scenery"):
            validate(ids, fields)

    def test_one_enemy_site_is_not_enough(self):
        for stage in KNOWN:
            ids, fields = sample(stage)
            fields[0]["sites"].pop()
            with self.subTest(stage=stage), self.assertRaisesRegex(ValueError, "enemy sites"):
                validate(ids, fields)

    def test_scenery_belongs_to_stage_and_arena(self):
        for stage in KNOWN:
            if stage == 1:
                continue
            other = RULES[2 if stage == 5 else stage + 1]["scenery"]
            for change in ("other stage", "no such arena", "second in one arena", "uncovered arena"):
                ids, fields = sample(stage)
                m = fields[0]
                if change == "other stage":
                    m["scenery"][0][1] = other
                elif change == "no such arena":
                    m["scenery"][0][2] = ids[0]+"_a9"
                elif change == "second in one arena":
                    m["scenery"].append([ids[0]+"_k2", RULES[stage]["scenery"], ids[0]+"_a1"])
                    m["owned"].append(ids[0]+"_k2")
                else:
                    m["grounds"].append(ids[0]+"_a2")
                    m["arenas"] = 2
                    m["sites"].extend([ids[0]+"_a2"]*2)
                with self.subTest(stage=stage, change=change), self.assertRaisesRegex(ValueError, "scenery"):
                    validate(ids, fields)

    def test_required_quest(self):
        for stage in KNOWN:
            rule = RULES[stage]
            ids, fields = sample(stage)
            fields[2]["gates"]["BOSS"].append("extra")
            with self.subTest(stage=stage, change="extra condition"), self.assertRaisesRegex(ValueError, "gate"):
                validate(ids, fields)
            ids, fields = sample(stage)
            fields[2]["gates"] = {}
            with self.subTest(stage=stage, change="no gate"), self.assertRaisesRegex(ValueError, "gate"):
                validate(ids, fields)
            ids, fields = sample(stage)
            fields[0]["gates"] = {"BOSS": list(rule["requires"])}
            with self.subTest(stage=stage, change="early gate"), self.assertRaisesRegex(ValueError, "gate"):
                validate(ids, fields)
            for key in rule["quest"]:
                home = next(i for i, n in enumerate(ids) if key.startswith(n+"_"))
                for change in ("missing", "wrong item", "second copy"):
                    ids, fields = sample(stage)
                    items = fields[home]["items"]
                    if change == "missing":
                        del items[key]
                    elif change == "wrong item":
                        items[key] = "gotgam"
                    else:
                        items[ids[home]+"_copy"] = rule["quest"][key]
                        fields[home]["owned"].append(ids[home]+"_copy")
                    with self.subTest(stage=stage, quest=key, change=change), \
                            self.assertRaisesRegex(ValueError, "quest"):
                        validate(ids, fields)

    def test_food_is_not_a_quest(self):
        ids, fields = sample(5)
        fields[0]["items"]["m_gotgam1"] = "gotgam"
        fields[0]["owned"].append("m_gotgam1")
        validate(ids, fields)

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
