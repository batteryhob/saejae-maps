"""Art review requires build-specific comparison and observed first play on all fields."""
import hashlib
import json
import math
from pathlib import Path

KNOWN = {1: list("abc"), 2: list("def"), 3: list("ghi"), 4: list("jkl"), 5: list("mno")}
METRICS = ("walkable_m2", "off_main_m2", "off_main_gt6_m2", "core3_m2", "core6_m2", "walls", "ways",
           "floors_m", "off_main_floors_m", "off_main_core6_m2", "arenas", "side")
TIMES = ("direct_m", "direct_s", "side_m", "side_s")
BASE = Path(__file__).with_name("baseline.json")


def metrics(row):
    return {m: row["routes"].get("side", 0) if m == "side" else row[m] for m in METRICS}


def losses(row, ref):
    return {m for m, n in metrics(row).items() if n < ref[m]}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def number(n):
    return type(n) in (float, int) and math.isfinite(n) and n > 0


def text(s):
    return isinstance(s, str) and s.strip().casefold() not in {
        "", "open", "pending", "hold", "todo", "tbd", "pass", "미측정", "미확인", "미정", "미검증", "미관측", "미판정", "ok", "보류", "미실시", "-"
    }


def ready(spec, add):
    """Validate coverage and provenance, never infer enjoyment from a measurement."""
    ids = [row["id"] for row in spec["fields"]]
    stage = spec["stage"]
    require(ids == KNOWN.get(stage, ids), "Wrong fields for this stage")
    require(spec.get("playtest") == "measured", "Unmeasured human first play")
    require(spec.get("unverified") == [], "Unresolved pre-art risks")
    records, hashes = set(), set()
    baseline = json.loads(BASE.read_text(encoding="utf-8"))["fields"]

    def attach(key):
        require(key and add(key), "Independent evidence required")
        p = Path(key).resolve()
        require(p not in records, "Repeated evidence file")
        digest = hashlib.sha256(p.read_bytes()).digest()
        require(digest not in hashes, "Duplicate file contents")
        hashes.add(digest)
        records.add(p)
        return p

    def load(name, scoped=True):
        doc = json.loads(attach(spec.get(name)).read_text(encoding="utf-8"))
        require(doc["runtime"] == spec["runtime"], name+" wrong build")
        require(not doc.get("partial"), name+" is an interim measurement")
        if scoped:
            require(doc["stage"] == stage and set(doc["fields"]) == set(ids), name+" coverage")
        return doc["fields"]

    def scoped(ref, key, kind):
        doc = json.loads(attach(ref).read_text(encoding="utf-8"))
        require(doc["runtime"] == spec["runtime"] and doc["stage"] == stage and doc["id"] == key
                and doc["kind"] == kind, key+" wrong "+kind+" record")
        return doc

    survey = load("survey", False)
    review = load("scale_record")
    plays = load("playtest_record")
    for s in range(max(1, stage-1), stage+1):
        maps = {k for k, row in survey.items() if row["stage"] == s}
        require(len(maps) == 3 and maps == set(KNOWN.get(s, maps)), "Survey stage coverage")
        for k in maps:
            row = survey[k]
            require(all(number(v) for v in metrics(row).values()), k+" missing spatial measurement")
            require(row["walkable_m2"] >= row["off_main_m2"] >= row["off_main_gt6_m2"]
                    and row["walkable_m2"] >= row["core3_m2"] >= row["core6_m2"], k+" invalid area")
    require({k for k, row in survey.items() if row["stage"] == stage} == set(ids), "Survey fields")
    peers, notes = set(), set()
    for i, key in enumerate(ids):
        row, play = review[key], plays[key]
        require(row["verdict"] == "pass" and
                all(text(row[k]) for k in ("choice", "return", "combat", "budget", "comparison")),
                key+" unresolved design or timing")
        require(all(number(row[k]) for k in TIMES),
                key+" missing route measurement")
        run = scoped(row["route_evidence"], key, "input-replay")
        require(all(row[k] == run[k] for k in TIMES) and text(run["direct_plan"])
                and text(run["side_plan"]) and run["direct_plan"] != run["side_plan"]
                and run["optional_skipped"] is True and run["rejoined"] is True,
                key+" route evidence inconsistent")
        lost = set()
        if key in baseline:
            lost = losses(survey[key], baseline[key])
            require(sorted(row["baseline_losses"]) == sorted(lost), key+" previous version comparison")
        if stage > 1:
            peer = row["previous"]
            require(peer not in peers and survey[peer]["stage"] == stage-1 and
                    (stage-1 not in KNOWN or peer == KNOWN[stage-1][i]), key+" invalid predecessor")
            peers.add(peer)
            delta = losses(survey[key], metrics(survey[peer]))
            require(sorted(row["losses"]) == sorted(delta), key+" missing comparison")
            lost.update(delta)
        if lost:
            require(row["resolution"] in ("retested", "justified") and text(row["reason"]),
                    key+" unresolved contraction")
            test = scoped(row["retest_evidence"], key, "comparison")
            require(sorted(test["losses"]) == sorted(lost) and test["verdict"] == "pass"
                    and all(text(test[k]) for k in ("control", "candidate", "result"))
                    and test["control"] != test["candidate"], key+" missing retest")
        require(play["kind"] == "human-first-play" and play["unaided"] is True
                and play["completed"] is True and play["verdict"] == "pass", key+" missing first play")
        require(all(number(play[k]) for k in ("first_s", "explore_s"))
                and all(text(play[k]) for k in ("landmark", "choice", "return", "fatigue", "value")),
                key+" incomplete human observations")
        require(play["choice"] not in notes, key+" repeated field observation")
        notes.add(play["choice"])
        observed = scoped(play["notes"], key, "observer-log")
        require(observed["first_s"] == play["first_s"] and observed["explore_s"] == play["explore_s"]
                and text(observed["observed"]) and text(observed["reported"])
                and observed["observed"] != observed["reported"], key+" inconsistent session notes")
