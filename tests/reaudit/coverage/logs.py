"""One-pass QA of completed pad logs. Used by overlay.py, never runs the game."""
from collections import Counter, defaultdict
from contextlib import contextmanager
import gzip
import hashlib
import json
import math
from pathlib import Path
import re
import struct

from grid import load, read, require

DRIVER = Path("tests/spring/qa-travel")
PROFILE = re.compile(r"20\d{6}T\d{6}Z-s[12]-[\w-]+")
FLOAT = struct.Struct("f")


def f32(n):
    return FLOAT.unpack(FLOAT.pack(n))[0]


def cell(pos, field):
    # Match Godot Vector2 (single precision) and Field.mark in src/schema.gd.
    x, _, z = pos
    a, b = field["origin"]
    i = math.floor(f32(f32(f32(x)-a) / 1.5))
    j = math.floor(f32(f32(f32(z)-b) / 1.5))
    w, h = field["size"]
    return i + j*w if 0 <= i < w and 0 <= j < h else None


def profiles(paths):
    found = set()
    for path in paths:
        path = path.resolve()
        require(path.is_dir(), f"프로필 입력 폴더 확인 필요 {path.name}")
        if PROFILE.fullmatch(path.name):
            found.add(path)
        else:
            # One batch, route work root or one of its case directories.
            for pattern in ("20*T*Z-s*-*", "*/20*T*Z-s*-*", "*/*/20*T*Z-s*-*"):
                found.update(p.resolve() for p in path.glob(pattern) if p.is_dir() and PROFILE.fullmatch(p.name))
    require(found, "입력 경로에 재생 프로필이 없습니다.")
    return sorted(found, key=lambda p: (p.name, str(p)))


def pending(run):
    if not all((run/k).is_file() for k in ("results.json", "manifest.json", "plan.json")):
        return "진행 중 또는 결과 없음"
    try:
        results = read(run/"results.json")
    except json.JSONDecodeError:
        return "결과 기록 중 또는 파일 손상"
    if len(results) != len(read(run/"plan.json")["runs"]):
        return "일부 구간 미완료"
    if not results or any(r["engine_exit"] or r["engine_error"] or r["error"] for r in results):
        return "실패한 주행"
    if (run.parent/"run.log").exists() and not (run.parent/"done").exists():
        return "경로 검사 완료 표식 없음"
    if run.parent.name.startswith("saejae-s2-"):
        batch = read(run.parent/"summary.json")
        if not any(row["run"] == run.name for row in batch["passed"]):
            return "묶음 검증 대기"
    return None


def projection(root, space, survey, cache):
    geometry = load(root/"tests/reaudit/arenas.py").geometry(survey)
    fields = {}
    for key, row in survey["fields"].items():
        raw = (root/"maps"/(key+"_data.gd")).read_text(encoding="utf-8")
        bounds, = re.findall(r'"bounds":\s*Rect2\(([^)]+)\)', raw)
        a, b, x, z = [f32(float(v)) for v in bounds.split(",")]
        w, h = math.ceil(x/space.CELL), math.ceil(z/space.CELL)
        path = cache/(key+".bin")
        blob = path.read_bytes()
        require(hashlib.sha256(blob).hexdigest() == row["grid_sha256"] and [x,z] == row["bounds_m"] and w*h == len(blob),
                key+" 격자 지문 또는 크기 불일치")
        reach = {n for n, flag in enumerate(blob) if flag & space.REACHED}
        main = {n for n, flag in enumerate(blob) if flag & space.MAIN}
        away = space.without_neighbors({(n%w,n//w) for n in reach-main}, {(n%w,n//w) for n in main}, 6)
        far = {j*w+i for i,j in away}
        bands = {"main": reach & main, "near": reach-main-far, "far": far}
        require(len(reach) == row["cells"] and len(far)*space.AREA == row["off_main_gt6_m2"] and
                len(reach-main)*space.AREA == row["off_main_m2"], key+" 구획 면적 불일치")
        fields[key] = dict(origin=[a,b], size=[w,h], bands=bands, reach=reach, arenas=geometry[key])
    return fields


def proof_key(rows):
    return [(v["frames_sha256"], v["events_sha256"]) for v in rows]


def provenance(root, survey):
    """Only import profile locks from the same frozen build. New profiles get their own hashes."""
    plans, branches = {}, {}
    for name in ("first", "second", "cross"):
        path = root/"docs"/("spring/travel" if name=="cross" else "reaudit")/(name+".json")
        if not path.is_file():
            continue
        doc = read(path)
        for tag, row in doc.get("cases", doc.get("verified", {})).items():
            project = row.get("game_sha256", doc.get("project_sha256"))
            rows = row.get("phases") or [row]+([row["resume"]] if row.get("resume") else [])
            key = (project, row["plan_sha256"])
            data = proof_key(rows)
            require(key not in plans or plans[key][1] == data, tag+" 기준 주행 충돌")
            plans[key] = tag, data
    path = root/"docs/reaudit/branches.json"
    if path.is_file():
        doc = read(path)
        if doc["runtime"] == survey["runtime"]:
            for tag, row in doc["cases"].items():
                plan = read(root/"tests/plans"/(row["plan"]+".json"))
                if tag == "b_a2":
                    entry, = [s for s in plan["runs"][0]["steps"] if s.get("id") == "b_f2"]
                    entry["id"] = "b_f3"
                branches[json.dumps(plan, sort_keys=True)] = tag, proof_key([row])
    return plans, branches


@contextmanager
def stream(path):
    compressed = Path(str(path)+".gz")
    require(path.is_file() != compressed.is_file(), "원본 로그 누락 또는 이중 보관 "+path.name)
    with (path.open("rb") if path.is_file() else gzip.open(compressed, "rb")) as source:
        yield source


class Trace:
    """Intercept the existing strict reviewer at its JSONL boundary. No patched game files."""
    def __init__(self, fields):
        self.fields = fields
        self.saved = None
        self.phases = []

    def lines(self, path):
        digest = hashlib.sha256()
        with stream(path) as source:
            def items():
                for raw in source:
                    digest.update(raw)
                    yield json.loads(raw)
            if path.name == "events.jsonl":
                self.checks = {}
                self.result = read(path.parent/"result.json")
                stage = read(path.parent/"run.json")["stage"]
                for event in items():
                    tag, data = event["event"], event["data"]
                    if tag == "save_check":
                        self.saved = data
                    if tag == "resume_check":
                        require(self.saved is not None and data == self.saved, "재개한 저장 상태 불일치")
                    if tag == "result":
                        require(data == self.result, "이벤트 종료 상태 불일치")
                    if isinstance(data, dict):
                        f = data if tag == "arrival_ready" else data.get("frame")
                        if f and "tick" in f:
                            # spring.gd::_gate snapshots the gate before its 24-tick HUD check.
                            delay = 24 if stage == 2 and tag in ("gate_feedback", "gate_checked") else 0
                            require(f["tick"] + delay == event["tick"], f"{tag} 이벤트 기록 시점 불일치")
                            require(self.checks.setdefault(f["tick"], f) == f, "같은 시점의 이벤트 불일치")
                    yield event
                self.events = digest.hexdigest()
            elif path.name == "frames.jsonl":
                yield from self.frames(items(), path.parent)
                self.phases[-1]["frames_sha256"] = digest.hexdigest()
            else:
                yield from items()

    def frames(self, items, folder):
        argv = read(folder/"argv.json")
        require("--headless" in argv and argv[argv.index("--fixed-fps")+1] == "60"
                and Path(argv[argv.index("--script")+1]).name == "pad.gd"
                and Path(argv[argv.index("--path")+1]).parent.name == folder.parent.name,
                "프로필 또는 패드 재생 설정 불일치")
        prior, metres, xz = {}, 0., 0.
        cells, hits = defaultdict(set), {}
        counts = defaultdict(Counter)
        between, f = 0, None
        for f in items:
            tick = f["tick"]
            if tick in self.checks:
                require(f == self.checks.pop(tick), f"{tick} 이벤트와 물리 프레임 불일치")
            key = f["map"]
            if "pos" not in f:
                require(f["between_scenes"], "좌표 없는 물리 프레임")
                between += 1
                prior = {}
                yield f
                continue
            p = f["pos"]
            x, _, z = p
            require(key in self.fields and all(math.isfinite(v) for v in p), "프레임 좌표 오류")
            if prior.get("map") == key:
                metres += math.dist(p,prior["pos"])
                step = math.hypot(x-prior["pos"][0], z-prior["pos"][2])
                require(step <= 1.00001, "비연속 위치")
                xz += step
            prior = f
            stats = counts[key]
            if f["paused"]:
                stats["paused"] += 1
            elif not f["on_floor"] or f["state"] != "ground":
                stats["climb" if f["state"] == "climb" else "other"] += 1
            else:
                stats["ground"] += 1
                grid = self.fields[key]
                index = cell(p, grid)
                if index is None:
                    stats["out_of_bounds"] += 1
                else:
                    cells[key].add(index)
                for name, arena in grid["arenas"].items():
                    a, _, b = arena["center"]
                    if f["floor"] == arena["floor"] and math.hypot(x-a,z-b) <= arena["radius"]:
                        hits.setdefault(name, dict(tick=tick, ticks=0, pos=p))["ticks"] += 1
            yield f
        require(f and not self.checks and self.result["last_frame"] == f, "물리 프레임 대조 누락")
        require(abs(metres-self.result["distance_m"]) < .01 and abs(xz-self.result["distance_xz"]) < .01,
                f"프레임 이동거리 불일치 {metres:.4f} / {xz:.4f}")
        self.phases.append(dict(phase=folder.name, ticks=f["tick"], between=between, frames=counts,
                                arenas=hits, cells=cells, events_sha256=self.events))

    def verify_save(self, run, stage):
        home = run/"profile"
        require(home.is_dir() and not any(home.rglob("s[12].json.tmp")), "프로필 또는 저장 원본 누락")
        saves = list(home.rglob("s[12].json"))
        if self.saved is None:
            require(not saves, "프로필에 예상 밖 저장 데이터")
            return None
        require(len(saves) == 1 and saves[0].name == f"s{stage}.json" and self.saved == read(saves[0]),
                "마지막 저장 이벤트와 프로필 불일치")
        return hashlib.sha256(saves[0].read_bytes()).hexdigest()


def inspect(run, root, survey, fields, refs, space):
    manifest = read(run/"manifest.json")
    hashes = manifest["sha256"]
    require(all((run/k).resolve().is_relative_to(run) for k in hashes), "보관본 밖의 파일 참조")
    project = {k[8:]:v for k,v in hashes.items() if k.startswith("project/")}
    runtime = {k:v for k,v in project.items() if Path(k).suffix not in (".uid",".import",".pyc")
               and "__pycache__" not in Path(k).parts}
    require(runtime == survey["inputs"] == space.sources((run/"project").resolve())
            and manifest["godot"] == survey["engine"], "실행본 또는 엔진 불일치")
    required = {"plan.json","play.py","transit.gd","spring.gd","tail_sight.gd","pad.gd"}
    plan = read(run/"plan.json")
    for step in (s for phase in plan["runs"] for s in phase["steps"]):
        if step["op"] in ("climb","rock_suite"):
            required.add({"climb":"adapter.gd","rock_suite":"rock_audit.gd"}[step["op"]])
    require(set(hashes) == required|{"project/"+k for k in project} and
            all(hashes[k] == space.sha(root/DRIVER/k) for k in required-{"plan.json"}),
            "재생 도구 지문 불일치")
    require(manifest["pad"] and manifest["tail"] and not manifest["partial"] and not manifest["render"]
            and run.name.startswith(f'{manifest["utc"]}-s{manifest["stage"]}-'), "프로필 설정 불일치")
    qa = load(root/DRIVER/"review.py")
    trace = Trace(fields)
    qa.lines = trace.lines
    verified = qa.review(run)
    save = trace.verify_save(run, verified["stage"])
    key = verified["project_sha256"], verified["plan_sha256"]
    require(len(trace.phases) == len(verified["phases"]), "주행 구간 누락")
    data = proof_key(trace.phases)
    tag = ""
    plans, branches = refs
    known = plans.get(key) or branches.get(json.dumps(plan, sort_keys=True))
    if known:
        tag, expected = known
        require(data == expected, tag+" 기존 프레임 또는 사건 해시 불일치")
    if run.parent.name.startswith("saejae-s2-"):
        batch = read(run.parent/"summary.json")
        entry, = [row for row in batch["passed"] if row["run"] == run.name]
        require(Path(entry["review"]).name == entry["review"], "검수표 경로 불일치")
        note = read(run.parent/entry["review"])
        require(all(verified[k] == note[k] for k in verified) and entry["project_sha256"] == key[0]
                and entry["frames"] == sum(t["ticks"] for t in trace.phases), "묶음 재검증 결과 불일치")
        tag = entry["plan"]
    elif (run.parent/"plan.json").is_file():
        require(read(run.parent/"plan.json") == plan, "경로 입력 불일치")
        tag = run.parent.name
        for file in ("report.json","partial.json"):
            path = run.parent.parent/file
            if not path.exists():
                continue
            report = read(path)
            row = report["cases"].get(tag)
            if row and row.get("run") == run.name and "frames_sha256" in row:
                require(report["runtime"] == survey["runtime"] and report["project_sha256"] == key[0]
                        and row["plan_sha256"] == key[1] and proof_key([row]) == data, "경로 분석 해시 불일치")
    ident = space.fingerprint([key, data, save])
    return dict(name=run.name, tag=tag, stage=verified["stage"], manifest_sha256=space.sha(run/"manifest.json"),
                project_sha256=key[0], plan_sha256=key[1], save_sha256=save, profile_sha256=ident,
                historical_hash_match=bool(known), phases=trace.phases)
