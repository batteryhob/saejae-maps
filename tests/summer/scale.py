"""Audit Stage 3 space and existing pad replays without running Godot. See scale.md."""
import argparse
import csv
import gzip
import hashlib
import json
import math
import statistics
import sys
from collections import Counter, namedtuple
from itertools import groupby
from pathlib import Path


REPO = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / ".agents/skills/saejae-level-review/scripts"))

from experience import BASE, KNOWN, METRICS, TIMES, losses, metrics, number, text
from stage import fingerprint, require
from runtime_files import player_file


HZ = 60
CELL = 1.5
COUNTS = {"g": 9, "h": 8, "i": 10}
REVERSE = {"g": "g-return", "h": "h-reverse", "i": "i-reverse"}
CLIMB = {"climb", "mantle"}
TRACKED = {
    "after_action", "arrival_ready", "crossed", "travel_started",
    "boss_reached", "fox_audit", "splash",
}
Frame = namedtuple("Frame", "tick pos step floor wall state ground distance")

# Each pair of 3D anchors is shared with the direct run. The last tuple
# lists actions or walls that must occur strictly inside the optional segment.
PICKS = {
    "g": ("g-splash", (98, 29, 92), (73, 40, 14), ("g_artisan",)),
    "h": ("h-carry-climb", (15, 104, 34), (88, 119, -66), ("h_stone1",)),
    "i": ("i-carry", (-154, 8, 190), (-141, 167, -119), ("i_fox1", "i_stone1", "i_w3")),
}
EXTRA = {
    "g": [("g-crossings", (75, 16.3, 177), (62, 37, 44), ("g_kick4",))],
    "h": [("h-walk", (34, 20, 218), (32, 220, -214), ())],
    "i": [
        ("i-walk", (86, 29, 76), (-76, 158, -79), ()),
        ("i-west", (-154, 8, 190), (-27, 38, -18), ("i_w4",)),
    ],
}

# A loop returns to one junction after an interaction.
LOOPS = {
    "g": [("g-stone", (-175, 99, 23), "g_stone1")],
    "h": [
        ("h-carry-climb", (-116, 104, 17), "h_stone1"),
        ("h-carry", (-38, 224, -232), "h_stone1"),
        ("h-fox", (32, 15.2, 264), "h_fox1"),
    ],
    "i": [
        ("i-upper", (9, 191, -240), "i_stone2"),
        ("i-summit", (9, 191, -240), "i_stone2"),
    ],
}


def read(path):
    return json.loads(path.read_bytes())


def write(path, obj):
    with path.open("x", encoding="utf-8") as stream:
        json.dump(obj, stream, ensure_ascii=False, indent=2, allow_nan=False)
        stream.write("\n")


def lines(path, digest):
    source = path.open("rb") if path.is_file() else gzip.open(str(path) + ".gz", "rb")
    with source:
        for raw in source:
            digest.update(raw)
            yield json.loads(raw)


def runtime_files(files, project):
    # Reconstruct the path keys used by stage.py from qa-travel/manifest.json.
    return {
        name.removeprefix("project/"): digest
        for name, digest in files.items()
        if name.startswith("project/") and player_file(Path(name).relative_to("project"), project)
    }


def check_survey(path):
    survey = read(path)
    require(fingerprint(survey["inputs"]) == survey["runtime"], f"{path}: wrong runtime")
    require(survey["cell_m"] == CELL, f"{path}: grid resolution changed")
    for stage in (2, 3):
        fields = {k for k, row in survey["fields"].items() if row["stage"] == stage}
        require(fields == set(KNOWN[stage]), f"{path}: missing or extra fields for S{stage}")
        for key in fields:
            row = survey["fields"][key]
            require(all(number(n) for n in metrics(row).values()), f"{key}: missing metrics")
            require(row["walkable_m2"] >= row["off_main_m2"] >= row["off_main_gt6_m2"]
                    >= row["off_main_core6_m2"], f"{key}: invalid off-main area")
            require(row["walkable_m2"] >= row["core3_m2"] >= row["core6_m2"]
                    >= row["off_main_core6_m2"], f"{key}: invalid core area")
    return survey


def run_folder(runs, label):
    matches = sorted((runs / label).glob("*/000-map"))
    require(len(matches) == 1, f"{label}: expected one current run, found {len(matches)}")
    return matches[0]


def campaign(phase):
    walls = [step["wall"] for step in phase["steps"] if step["op"] == "climb"]
    return (phase.get("start") == "new" and phase.get("quest_only") is True
            and phase.get("no_prayer") is True
            and phase.get("portals") == ["g>GH>h", "h>HI>i"]
            and walls == ["g_w1", "h_w1", "h_w2", "i_w1"])


def select_story(runs, override):
    if override is not None:
        return override / "000-new" if (override / "000-new").is_dir() else override
    hits = [p for p in runs.glob("*/*/000-new")
            if campaign(read(p.parent / "plan.json")["runs"][0])]
    require(len(hits) <= 1, "Multiple title campaigns. Specify --story DIR.")
    return hits[0] if hits else None


def read_events(folder, steps, label):
    digest = hashlib.sha256()
    events = []
    begin = end = 0
    for event in lines(folder / "events.jsonl", digest):
        kind = event["event"]
        if kind == "begin":
            require(begin == end and begin < len(steps) and event["step"] == begin
                    and event["data"] == steps[begin], f"{label}: command {begin} differs")
            begin += 1
        elif kind == "end":
            require(begin == end + 1 and event["step"] == end and not event["data"]["failure"],
                    f"{label}: incomplete command {end}")
            end += 1
        elif kind in TRACKED:
            events.append(event)
    require(begin == end == len(steps), f"{label}: incomplete command stream")
    return events, digest.hexdigest()


def airborne(frame):
    return not frame.ground and frame.state not in CLIMB and frame.state != "locked"


def read_frames(folder, result, label):
    digest = hashlib.sha256()
    frames = {}
    totals = Counter()
    prev = None
    count = 0
    physics = None
    for f in lines(folder / "frames.jsonl", digest):
        count += 1
        require(f["tick"] == count and (physics is None or f["physics"] == physics + 1),
                f"{label}: discontinuous frame stream at tick {count}")
        physics = f["physics"]
        if "pos" not in f:
            require(f.get("between_scenes"), f"{label}: missing position at tick {count}")
            prev = None
            continue
        key = f["map"]
        pos = tuple(f["pos"])
        if prev is not None and prev[0] == key:
            totals[key] += math.dist(prev[1], pos)
        prev = (key, pos)
        frames.setdefault(key, []).append(Frame(count, pos, f["step"], f["floor"],
                                                f["wall"], f["state"], f["on_floor"], totals[key]))
    require(count == result["ticks"], f"{label}: missing frames")
    # JSON coordinates use double precision. Godot totals use Vector3.length().
    require(abs(sum(totals.values()) - result["distance_m"]) < 0.05,
            f"{label}: trajectory and recorded distance disagree")
    return frames, digest.hexdigest()


def air_notes(frames):
    counter = Counter()
    notes = []
    longest = 0
    for key, rows in frames.items():
        bad = [i for i, f in enumerate(rows) if airborne(f)]
        if not bad:
            continue
        counter.update(rows[i].floor for i in bad)
        for in_air, span in groupby(rows, airborne):
            if in_air:
                longest = max(longest, sum(1 for _ in span))
        i, j = bad[0], bad[-1]
        notes.append(dict(field=key, start=rows[i].tick, end=rows[j].tick, bad_ticks=len(bad),
                          first_floor=rows[i].floor, last_floor=rows[j].floor,
                          before=rows[i - 1].state if i else None,
                          after=rows[j + 1].state if j + 1 < len(rows) else None))
    return dict(nonclimb_air_ticks=dict(counter), air_context=notes,
                max_consecutive_nonclimb_air_ticks=longest)


def replay(folder, survey, label, expected=None):
    run = folder.parent
    plan = read(run / "plan.json")
    manifest = read(run / "manifest.json")
    require(manifest["stage"] == 3 and manifest["pad"] and not manifest["partial"],
            f"{label}: invalid stage or controller mode")
    require(manifest["godot"] == survey["engine"], f"{label}: different engine")
    files = manifest["sha256"]
    require(runtime_files(files, run / "project") == survey["inputs"], f"{label}: different build")
    require(hashlib.sha256((run / "plan.json").read_bytes()).hexdigest() == files["plan.json"],
            f"{label}: plan changed")
    require(len(plan["runs"]) == 1, f"{label}: expected a single phase")
    phase = plan["runs"][0]
    if expected is not None:
        require(plan == read(expected), f"{label}: plan differs from frozen input")
        require(phase["start"] == "map" and phase["map"] == label[0], f"{label}: wrong map")
    else:
        require(campaign(phase), f"{label}: expected title-to-gate campaign")
    require(folder.name == "000-" + phase["start"], f"{label}: phase mismatch")
    results = read(run / "results.json")
    require(len(results) == 1, f"{label}: wrong result count")
    result = results[0]
    require(result["step"] == len(phase["steps"]) - 1 and not result["error"]
            and result["engine_exit"] == 0 and not result["engine_error"], f"{label}: failed run")
    require(abs(result["seconds"] * HZ - result["ticks"]) < .001, f"{label}: clock mismatch")
    events, event_hash = read_events(folder, phase["steps"], label)
    frames, frame_hash = read_frames(folder, result, label)
    if expected is not None:
        require(set(frames) == {phase["map"]}, f"{label}: unexpected transition")
    walls = {f.wall for rows in frames.values() for f in rows if f.wall and f.state in CLIMB}
    foxes = [e["data"] for e in events if e["event"] == "fox_audit"]
    brief = dict(
        plan=label, run=run.name, start=phase["start"], entry=phase.get("entry"),
        ticks=result["ticks"], m=round(result["distance_m"], 2), s=round(result["seconds"], 3),
        walls=sorted(walls),
        actions=[e["data"]["id"] for e in events if e["event"] == "after_action"],
        splash={e["data"]["id"]: e["data"]["stunned"] for e in events if e["event"] == "splash"},
        foxes=[dict(id=f["id"], pins=f["goals"], fog_same=f["unchanged_fog"]) for f in foxes],
        plan_sha256=files["plan.json"], events_sha256=event_hash, frames_sha256=frame_hash,
        **air_notes(frames),
    )
    return brief, frames, events


def anchor(rows, point):
    valid = (row for row in rows if row.ground and row.state == "ground")
    nearest = min(valid, key=lambda row: math.dist(row.pos, point))
    return nearest, math.dist(nearest.pos, point)


def segment(rows, start, end):
    selected = [f for f in rows if start <= f.tick <= end]
    require(start < end and len(selected) == end - start + 1, "Missing or unordered segment")
    return dict(start=start, end=end, m=round(selected[-1].distance - selected[0].distance, 3),
                s=round((end - start) / HZ, 3), ticks=end - start,
                climb_ticks=sum(f.state in CLIMB for f in selected[1:]),
                walls=sorted({f.wall for f in selected[1:] if f.wall and f.state in CLIMB}))


def window(rows, a, b):
    left, d1 = anchor(rows, a)
    right, d2 = anchor(rows, b)
    span = segment(rows, left.tick, right.tick)
    points = [f for f in rows if left.tick < f.tick <= right.tick]
    span.update(anchor_error_m=[round(d1, 4), round(d2, 4)],
                pos=[[round(x, 3) for x in f.pos] for f in (left, right)],
                floors=list(dict.fromkeys(f.floor for f in points if f.floor)),
                nonclimb_air_ticks=sum(airborne(f) for f in points))
    return span, (left.pos, right.pos), max(d1, d2)


def compare(main, alt, events, config):
    name, a, b, targets = config
    direct, ends, d1 = window(main, a, b)
    side, other, d2 = window(alt, a, b)
    selected = [(e["tick"], e["data"]["id"]) for e in events
                if e["event"] == "after_action" and side["start"] < e["tick"] <= side["end"]]
    missing = set(targets) - {name for _, name in selected} - set(side["walls"])
    require(not missing, f"{name}: missing branch events {missing}")
    gaps = [math.dist(x, y) for x, y in zip(ends, other)]
    return dict(plan=name, exit_point=a, join_point=b, anchor_pair_gaps_m=[round(x, 3) for x in gaps],
                matched=max(*gaps, d1, d2) <= CELL, segment_direct=direct, segment_side=side,
                actions=selected, delta_m=round(side["m"] - direct["m"], 3),
                delta_s=round(side["s"] - direct["s"], 3))


def loop(trajectory, events, config):
    name, point, action = config
    tick = next(e["tick"] for e in events
                if e["event"] == "after_action" and e["data"]["id"] == action)
    # Exclude earlier visits that belong to a separate traversal of the same junction.
    groups = [list(rows) for near, rows in groupby(trajectory, lambda f: math.dist(f.pos, point) <= CELL)
              if near]
    before = [g for g in groups if g[-1].tick < tick]
    after = [g for g in groups if g[0].tick > tick]
    require(before and after, f"{name}: junction missing before or after interaction")
    start, d1 = anchor(before[-1], point)
    end, d2 = anchor(after[0], point)
    return dict(plan=name, anchor=point, action=action, action_tick=tick,
                anchor_error_m=[round(d1, 4), round(d2, 4)],
                matched=max(d1, d2, math.dist(start.pos, end.pos)) <= CELL,
                **segment(trajectory, start.tick, end.tick))


def direct_segment(field, route, events, title, main, steps):
    start = next(e["tick"] for e in events if e["map"] == field and e["event"] == "arrival_ready")
    if title:
        stop = next(e["tick"] for e in events if e["map"] == field
                    and e["event"] in {"travel_started", "boss_reached"})
    else:
        # The isolated last map must hit a closed gate. Exclude that rejection.
        gate = next((i for i, step in enumerate(steps) if step["op"] == "gate"), len(steps))
        stop = max(f.tick for f in route if f.step < gate)
        require(main["actions"] == [field + "_trace"], f"{field}: optional action on main route")
    return segment(route, start, stop)


def scan(args, survey):
    plans, tracks, events = {}, {}, {}
    alternatives = list(PICKS.values()) + sum(EXTRA.values(), []) + sum(LOOPS.values(), [])
    needed = {row[0] for row in alternatives} | {k + "-main" for k in COUNTS}
    for key, expected in COUNTS.items():
        paths = sorted((args.plans / key).glob("*.json"))
        require(len(paths) == expected, f"{key}: expected {expected} field plans")
        for path in paths:
            label = key + "-" + path.stem
            info, frames, log = replay(run_folder(args.runs, label), survey, label, path)
            plans[label] = info
            if label in needed:
                tracks[label], events[label] = frames[key], log
        print(f"Checked {key}: {len(paths)} replays", flush=True)

    story = select_story(args.runs, args.story)
    title = None
    if story:
        title, campaign_tracks, campaign_log = replay(story, survey, "story")
        require(title["actions"] == ["g_trace", "h_trace", "i_trace"], "Unexpected title actions")
        crossings = [e["data"] for e in campaign_log if e["event"] == "crossed"]
        require(crossings == ["g>GH>h", "h>HI>i"], "Wrong title crossings")
        require([e["data"] for e in campaign_log if e["event"] == "boss_reached"] == [1],
                "Missing or repeated open gate event")
        require(not title["foxes"] and not title["splash"], "Optional action on main route")
    measured = {}
    for key in COUNTS:
        label = key + "-main"
        route = campaign_tracks[key] if title else tracks[label]
        log = campaign_log if title else events[label]
        steps = read(args.plans / key / "main.json")["runs"][0]["steps"]
        direct = direct_segment(key, route, log, title, plans[label], steps)
        branches = [compare(route, tracks[c[0]], events[c[0]], c) for c in [PICKS[key]] + EXTRA[key]]
        loops = [loop(tracks[c[0]], events[c[0]], c) for c in LOOPS[key]]
        field = {name: p for name, p in plans.items() if name.startswith(key + "-")}
        reverse = plans[REVERSE[key]]
        measured[key] = dict(
            direct=direct, direct_mode="title-to-gate" if title else "isolated-entry-to-approach-only",
            branches=branches, loops=loops,
            distinct_walls=sorted({w for row in field.values() for w in row["walls"]}),
            splash={k: v for row in field.values() for k, v in row["splash"].items()},
            foxes=[f for row in field.values() for f in row["foxes"]],
            reverse={k: reverse[k] for k in ("plan", "entry", "m", "s", "ticks", "walls")},
            arena_radii_m=survey["fields"][key]["arena_radii_m"],
            air_notes={n: p["nonclimb_air_ticks"] for n, p in field.items() if p["nonclimb_air_ticks"]},
        )
    return dict(runtime=survey["runtime"], stage=3, measured=measured, plans=plans, story=title)


def parse():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", required=True, type=Path, help="Directory of qa-travel runs")
    parser.add_argument("--survey", required=True, type=Path, help="Full same-build space.json")
    parser.add_argument("--plans", type=Path, default=REPO / "tests/summer")
    parser.add_argument("--prior", type=Path, default=REPO / "docs/summer/qa/space.json")
    parser.add_argument("--story", type=Path, help="Title run or its 000-new folder")
    parser.add_argument("--out", type=Path, required=True, help="New or empty output directory")
    parser.add_argument("--prefix", default="docs/summer/technical/scale",
                        help="Repository-relative evidence paths after handoff")
    parser.add_argument("--review", type=Path, help="Independent verdicts tied to this runtime")
    args = parser.parse_args()
    require(args.prefix.strip() and not Path(args.prefix).is_absolute()
            and ".." not in Path(args.prefix).parts and "\\" not in args.prefix,
            "Expected a repository-relative evidence prefix")
    args.prefix = Path(args.prefix).as_posix()
    require(not args.out.is_symlink() and (not args.out.exists() or
            (args.out.is_dir() and not any(args.out.iterdir()))), "Output must be new or empty")
    return args


EXTENDED = ("bounds_m2", "off_main_declared_m2", "undeclared_m2", "main",
            "carry", "return", "main_used_m2")
NAMES = {
    "walkable_m2": "보행 가능 추정 m²",
    "off_main_m2": "주동선 밖 m²",
    "off_main_gt6_m2": "주동선에서 6m 초과 m²",
    "core3_m2": "가장자리에서 3m 안쪽 m²",
    "core6_m2": "가장자리에서 6m 안쪽 m²",
    "walls": "벽 수",
    "ways": "등반선 수",
    "floors_m": "선형 바닥 길이 m",
    "off_main_floors_m": "주동선 밖 바닥 길이 m",
    "off_main_core6_m2": "주동선에서 6m 초과, 가장자리에서 6m 안쪽 m²",
    "arenas": "전투터 수",
    "side": "선택 루트 수",
    "bounds_m2": "경계 사각형 m²",
    "off_main_declared_m2": "주동선 밖 선언 바닥 m²",
    "undeclared_m2": "미지정 격자 m²",
    "main": "주동선 수",
    "carry": "운반 루트 수",
    "return": "귀환 루트 수",
    "main_used_m2": "주동선이 쓰는 표면 m²"
}
REASONS = {
    "g": "동서 지류로 갈라지는 길과 높은 벽 세 곳에 등반을 집중했다. 장인 쪽과 서안 여울 쪽에서 돌아오는 길을 따로 비교했다.",
    "h": "두 단의 폭포와 서쪽 옆벽에 등반을 모으고 바깥 보행로를 나눴다. 돌을 얻고 되돌아오는 구간과 두 벽을 걷기로 우회하는 구간을 분리했다.",
    "i": "주벽, 동서 지류와 북쪽 안부로 길을 나눴다. 서쪽 돌을 들고 오르는 옆벽과 긴 보행 우회가 모두 상단 본길에 닿는지 비교했다."
}
CHOICE = {
    "g": "동쪽 첫 갈림에서 장인을 만나고 g_f2로 복귀",
    "h": "h_f10에서 서쪽 골짜기로 나가 돌을 회수하고 세 번째 전투터로 복귀",
    "i": "첫 갈림에서 여우와 서쪽 돌을 거쳐 i_w3를 올라 i_f4에 합류"
}


def more(row):
    values = {name: row.get(name, row["routes"].get(name)) for name in EXTENDED}
    values["main_used_m2"] = row["walkable_m2"] - row["off_main_m2"]
    return {**metrics(row), **values}


def aggregate(rows, func):
    return {m: round(func([row[m] for row in rows]), 3) for m in METRICS + EXTENDED}


def num(value):
    return f"{value:,.2f}".rstrip("0").rstrip(".")


def summary(span):
    return f"{span['m']:,.2f}m · {span['s']:,.2f}초"


def comparison(name, candidate, control, prior, baseline):
    # experience.ready only registers a same-field baseline if present in BASE.
    # Preserve the separately supplied historical comparison even when unregistered.
    peer_losses = losses(candidate, control)
    historical = losses(candidate, prior)
    registered = losses(candidate, baseline[name]) if name in baseline else set()
    return dict(losses=sorted(peer_losses), historical_losses=sorted(historical),
                baseline_losses=sorted(registered if name in baseline else historical),
                ledger_losses=sorted(peer_losses | registered),
                all_losses=sorted(peer_losses | registered | historical))


def decision(review, key, valid):
    if review is None:
        return "open", "open", ""
    item = review["fields"][key]
    verdict = item["verdict"]
    compared = item["comparison_verdict"]
    note = item["observation"]
    require(verdict in ("open", "pass") and compared in ("open", "pass")
            and isinstance(note, str), f"{key}: invalid review")
    if "pass" in (verdict, compared):
        require(valid and text(note), f"{key}: missing title, rejoin or independent observation")
    return verdict, compared, note.strip()


def cautions(data, row):
    risks = []
    if not data["story"]:
        risks.append("실제 타이틀부터 열린 관문까지 직행 재생 필요")
    if not all(v["matched"] for v in row["branches"] + row["loops"]):
        risks.append("공통 갈림 또는 재합류 좌표 대조 필요")
    for label, notes in row["air_notes"].items():
        context = data["plans"][label]["air_context"][0]
        for floor, ticks in notes.items():
            if context["bad_ticks"] == 1 and context["after"] == "climb":
                risks.append(f"{label} {floor}의 {context['start']}틱에 접지를 잃었고 다음 틱에 벽에 매달렸다.")
            else:
                risks.append(f"{label} {floor} 비등반 중 접지 이탈 {ticks}틱. 양방향 통과를 따로 대조해야 한다.")
    return risks


def records(args, key, peer, data, survey, prior, changes, review):
    field = survey["fields"][key]
    row = data["measured"][key]
    direct = row["direct"]
    branch = row["branches"][0]
    side = branch["segment_side"]
    name = branch["plan"]
    reverse = row["reverse"]
    before = more(survey["fields"][peer])
    current = more(field)
    old = more(prior["fields"][key])
    tag = dict(runtime=survey["runtime"], stage=3, id=key)
    times = dict(direct_m=direct["m"], direct_s=direct["s"], side_m=side["m"], side_s=side["s"])
    choice = (f"{CHOICE[key]}. {summary(side)}. 직행 대비 "
              f"{branch['delta_m']:+.2f}m, {branch['delta_s']:+.2f}초.")
    returned = (f"합류점은 {branch['join_point']}. 직행과 선택 경로의 합류 위치 차이 "
                f"{branch['anchor_pair_gaps_m'][1]:.3f}m. 별도 귀환 입력 {reverse['plan']} 재생 시 "
                f"{reverse['entry']}에서 출발해 {summary(reverse)} 이동했다.")
    radii = row["arena_radii_m"].values()
    radius = num(min(radii)) if min(radii) == max(radii) else f"{min(radii)}~{max(radii)}"
    stunned = {id_ for targets in row["splash"].values() for id_ in targets}
    combat = (f"전투터 {field['arenas']}개, 설계 반경 {radius}m. 물차기 {len(row['splash'])}곳에서 "
              f"표적 {len(stunned)}개의 스턴을 관측했다. 실제 적의 공격과 이탈은 측정하지 않았다.")
    budget = (f"{key.upper()} 본길 {summary(direct)} 중 등반·턱 넘기 {direct['climb_ticks']/HZ:.2f}초. "
              "선택 구간, 재시작, 귀환 시간을 더하지 않았다.")
    comp = ", ".join(f"{NAMES[m]} {num(before[m])}→{num(current[m])}" for m in changes["losses"])
    comp = comp or "전 단계 같은 순번보다 감소한 판정 지표 없음"
    if changes["historical_losses"]:
        comp += " / 전판 대비 " + ", ".join(
            f"{NAMES[m]} {num(old[m])}→{num(current[m])}" for m in changes["historical_losses"])
    valid = bool(data["story"]) and all(v["matched"] for v in row["branches"] + row["loops"])
    verdict, compared, note = decision(review, key, valid)
    if note:
        comp += " / " + note
    entry = dict(
        previous=peer, baseline_losses=changes["baseline_losses"], losses=changes["losses"],
        historical_losses=changes["historical_losses"], all_losses=changes["all_losses"],
        verdict=verdict, choice=choice, combat=combat, budget=budget, comparison=comp,
        reason=REASONS[key], resolution="retested",
        route_evidence=f"{args.prefix}/{key}-input.json",
        retest_evidence=f"{args.prefix}/{key}-comparison.json",
        **times,
    )
    entry["return"] = returned
    inputs = dict(
        **tag, kind="input-replay", **times, side_plan=name, branch=branch,
        direct_plan="story#" + key if data["story"] else key + "-main",
        optional_skipped=bool(data["story"]), rejoined=branch["matched"], direct_cut=direct,
        side_source=data["plans"][name], direct_source=data["story"] or data["plans"][key + "-main"],
    )
    evidence = dict(
        **tag, kind="comparison", losses=changes["ledger_losses"], all_losses=changes["all_losses"],
        historical_losses=changes["historical_losses"], verdict=compared,
        control=f"{peer.upper()} / {survey['runtime']} / 이전 {key.upper()} {prior['runtime']}",
        candidate=f"{key.upper()} / {survey['runtime']}", result=comp + ". " + choice + " " + returned,
        stage2=before, stage3=current, prior3=old, branches=row["branches"], loops=row["loops"],
        cautions=cautions(data, row), observed_walls=row["distinct_walls"], splash=row["splash"],
        reverse=reverse, fox_observations=row["foxes"],
    )
    # Validate scale evidence independently of first-play records. Never synthesize a human session.
    require(all(number(entry[t]) and entry[t] == inputs[t] for t in TIMES), f"{key}: route timing")
    require(inputs["side_plan"] != inputs["direct_plan"], f"{key}: repeated plan")
    require(all(text(entry[k]) for k in ("choice", "combat", "budget", "comparison", "return", "reason")),
            f"{key}: incomplete technical record")
    return entry, inputs, evidence


def field_notes(key, peer, title, row, evidence):
    sections = ["", f"## {peer.upper()} → {key.upper()} {title}", ""]
    sections.extend(row[k] for k in ("comparison", "reason", "choice", "return", "combat", "budget"))
    sections.extend(["", "|입력|같은 구간 직행|선택 구간|분기·합류점 차이 m|합류|",
                     "|---|---:|---:|---:|---|"])
    for op in evidence["branches"]:
        gaps = " · ".join(str(x) for x in op["anchor_pair_gaps_m"])
        status = "확인" if op["matched"] else "원본 대조 필요"
        sections.append(f"|{op['plan']}|{summary(op['segment_direct'])}|"
                        f"{summary(op['segment_side'])}|{gaps}|{status}|")
    sections.extend(["", "|같은 지점 왕복|목적|거리와 시간|", "|---|---|---:|"])
    for op in evidence["loops"]:
        sections.append(f"|{op['plan']}|{op['action']}|{summary(op)}|")
    sections.extend(["", f"실제 등반한 벽 {len(evidence['observed_walls'])}/{evidence['stage3']['walls']}개."
                         f" 등반선 {evidence['stage3']['ways']}개 전체의 성공 여부는 별도 검증 대상이다."])
    return sections + evidence["cautions"]


def report(args, data, survey, prior, review):
    fields = survey["fields"]
    baseline = read(BASE)["fields"]
    tag = dict(runtime=survey["runtime"], stage=3)
    groups = {
        "2": [more(fields[k]) for k in KNOWN[2]],
        "3": [more(fields[k]) for k in KNOWN[3]],
        "prior3": [more(prior["fields"][k]) for k in KNOWN[3]],
    }
    totals = {key: {"sum": aggregate(v, sum), "median": aggregate(v, statistics.median)}
              for key, v in groups.items()}
    textout = [
        "# 여름 탐험 동선 측정", "",
        f"실행본 `{survey['runtime']}` · 1.5m 격자 · 60Hz 패드 이벤트.",
        f"전판 `{prior['runtime']}`. 지문이 같으면 기준판 자체를 재측정한 자료다.", "",
        "|지표|2 합계|3 합계|변화|2 중앙값|3 중앙값|전판 3 합계|전판 3 중앙값|",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    a, b, c = (totals[k] for k in ("2", "3", "prior3"))
    for m in METRICS + EXTENDED:
        values = [a["sum"][m], b["sum"][m], b["sum"][m] - a["sum"][m],
                  a["median"][m], b["median"][m], c["sum"][m], c["median"][m]]
        textout.append("|" + NAMES[m] + "|" + "|".join(num(n) for n in values) + "|")
    textout.append("")
    if data["story"]:
        textout.append("타이틀에서 세 흔적만 회수했다. 맵마다 조작 가능 시점부터 다음 맵 전환 요청이나 열린 관문 이벤트까지 쟀다.")
    else:
        textout.append("**타이틀부터 열린 관문까지의 기록이 없다.** 독립 진입부터 출구 접근까지의 참고값만 제공한다.")
    textout.extend(["", "|맵|본길 전체|분기부터 합류까지 직행|같은 양 끝을 잇는 선택 경로|선택 − 직행|",
                    "|---|---:|---:|---:|---:|"])
    entries = {}
    sections = []
    proofs = {}
    table = [["peer", "field", "metric", "stage2", "stage3", "delta", "prior3", "vs_prior3"]]
    for peer, key in zip(KNOWN[2], KNOWN[3]):
        prev = more(fields[peer])
        current = more(fields[key])
        old = more(prior["fields"][key])
        changes = comparison(key, fields[key], prev, old, baseline)
        for m in METRICS + EXTENDED:
            table.append([peer, key, m, prev[m], current[m], round(current[m] - prev[m], 3),
                          old[m], round(current[m] - old[m], 3)])
        entry, inputs, evidence = records(args, key, peer, data, survey, prior, changes, review)
        entries[key] = entry
        proofs[f"{key}-input.json"] = inputs
        proofs[f"{key}-comparison.json"] = evidence
        op = inputs["branch"]
        textout.append(f"|{key.upper()}|{summary(inputs['direct_cut'])}|{summary(op['segment_direct'])}|"
                       f"{summary(op['segment_side'])}|{op['delta_m']:+.2f}m · {op['delta_s']:+.2f}초|")
        sections.extend(field_notes(key, peer, fields[key]["title"], entry, evidence))

    textout.append("")
    area = "off_main_core6_m2"
    drop = a["sum"][area] - b["sum"][area]
    local = fields["f"][area] - fields["i"][area]
    if drop > 0 and local > 0:
        textout.append(f"I에서 본길과 가장자리에서 떨어진 공간이 {local:,.2f}m² 줄었다."
                       f" 세 맵의 해당 지표 순감소량 중 {100 * local / drop:.1f}%다.")
    h = data["measured"]["h"]
    branch = h["branches"][0]["segment_side"]
    trip = h["loops"][0]
    if branch["start"] < trip["start"] and trip["end"] < branch["end"]:
        textout.append(f"H의 돌 회수 선택 구간 중 네 번째 터와 돌 사이 왕복만 {summary(trip)}로"
                       f" 거리의 {100 * trip['m'] / branch['m']:.1f}%다.")
    textout.extend([
        "", "본길 전체와 선택 구간은 합산하지 않는다. 분기와 합류는 실제 접지 프레임에서 양쪽 경로의 3차원 좌표를"
        " 대조했다. 기준점까지 거리와 두 입력 사이의 차이가 모두 격자 한 칸(1.5m) 이내인지 확인했다.",
        "설계상 주동선은 모든 main 경로의 합집합이다. 실측 본길은 흔적만 회수한 특정 입력이다."
        " 선택 루트 수는 선언한 side 레코드 수다.",
        *sections, "", "초행자의 발견, 피로, 전투 중 선택 유지와 아트 승인은 이 측정의 범위에 포함되지 않는다.",
    ])
    require(len({fingerprint(v) for v in proofs.values()}) == 6, "Repeated evidence")
    out = args.out
    out.mkdir(exist_ok=True, parents=True)
    require(not any(out.iterdir()), "Output must be empty")
    for name, evidence in proofs.items():
        write(out / name, evidence)
    write(out / "scale_record.json", dict(**tag, fields=entries))
    write(out / "aggregate.json", dict(**tag, prior=prior["runtime"], totals=totals))
    write(out / "runs.json", data)
    with (out / "comparison.csv").open("x", encoding="utf-8-sig", newline="") as stream:
        csv.writer(stream).writerows(table)
    with (out / "SUMMARY.md").open("x", encoding="utf-8") as stream:
        stream.write("\n".join(textout) + "\n")


def main():
    args = parse()
    survey = check_survey(args.survey)
    prior = check_survey(args.prior)
    review = read(args.review) if args.review else None
    if review is not None:
        require(review["runtime"] == survey["runtime"] and review["stage"] == 3
                and set(review["fields"]) == set(KNOWN[3]), "Review runtime or field mismatch")
    report(args, scan(args, survey), survey, prior, review)
    print(f"Recorded technical evidence at {args.out}. No first-play or art decision.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, TypeError, IndexError, StopIteration) as error:
        raise SystemExit(f"STOP: {error or 'missing required event'}")
