"""Map completed QA pad traces to a frozen 1.5 m grid. No Godot sessions or game edits."""
import argparse
from collections import Counter
import json
from pathlib import Path
import tempfile

from grid import read, reference, require
from logs import inspect, pending, profiles, projection, provenance, proof_key


def spans(cells):
    """Inclusive start, count. Row-major indices, one point per contacted grid cell."""
    runs = []
    for n in sorted(cells):
        if runs and runs[-1][0]+runs[-1][1] == n:
            runs[-1][1] += 1
        else:
            runs.append([n, 1])
    return runs


class Sheet:
    def __init__(self, fields):
        self.fields = fields
        self.frames = {}
        self.profiles = {}
        self.points = {k:{mode:set() for mode in ("new", "map", "resume")} for k in fields}
        self.contacts = {}
        self.stats = {k:Counter() for k in fields}
        self.aliases = {}
        self.ticks = self.duplicate_phases = self.between = 0

    def add(self, data):
        ident, run = data["profile_sha256"], data["name"]
        if ident in self.profiles:
            self.aliases[run] = self.profiles[ident]["name"]
            return
        self.profiles[ident] = data
        for trace in data["phases"]:
            digest, mode = trace["frames_sha256"], trace["phase"].split("-")[1]
            raw = trace.pop("cells")
            key = run+"/"+trace["phase"]
            trace["cells"] = {k:len(v) for k,v in raw.items()}
            if digest in self.frames:
                trace["same_frames_as"] = self.frames[digest]
                self.duplicate_phases += 1
                continue
            self.frames[digest] = key
            self.ticks += trace["ticks"]
            self.between += trace["between"]
            for field, counts in trace["frames"].items():
                self.stats[field].update(counts)
                self.points[field][mode].update(raw.get(field, set()))
            for arena, event in trace["arenas"].items():
                self.contacts.setdefault(arena, dict(example=key, tick=event["tick"],
                                                    pos=event["pos"], phases=0))["phases"] += 1

    def summarize(self, key, ref):
        field, by_start = self.fields[key], self.points[key]
        samples = set().union(*by_start.values())
        other = samples-field["reach"]
        bands = {}
        for label, region in field["bands"].items():
            bands[label] = dict(estimated=len(region), sampled=len(samples & region),
                                no_sample=len(region-samples), new_game=len(by_start["new"] & region),
                                map_or_resume_only=len((samples-by_start["new"]) & region))
        require(sum(row["sampled"] for row in bands.values())+len(other)==len(samples), "중복 집계")
        return dict(title=ref["title"], origin_xz=field["origin"], size=field["size"],
                    bounds_m=ref["bounds_m"], grid_sha256=ref["grid_sha256"], bands=bands,
                    ticks=self.stats[key], distinct_ground_cells=len(samples),
                    outside_reached=len(other), arena_contacts={name:self.contacts.get(name)
                        for name in field["arenas"]}, touched_rle=spans(samples),
                    touched_by_start_rle={mode:spans(pts) for mode,pts in by_start.items()})

    def output(self, survey, excluded):
        builds = {p["project_sha256"] for p in self.profiles.values()}
        require(len(builds)==1, "유효한 완료 기록이 없거나 보관본 지문이 다릅니다.")
        require(sum(sum(v.get(k, 0) for k in ("paused", "ground", "climb", "other"))
                    for v in self.stats.values())+self.between == self.ticks, "물리 프레임 누락")
        return dict(format="saejae-contact-1", runtime=survey["runtime"], project_sha256=builds.pop(),
                    engine=survey["engine"], cell_m=survey["cell_m"], physics_hz=60,
                    counts=dict(profiles=len(self.profiles), unique_phases=len(self.frames),
                                duplicate_profiles=len(self.aliases), duplicate_phases=self.duplicate_phases,
                                ticks=self.ticks, between=self.between, excluded=len(excluded)),
                    fields={k:self.summarize(k,v) for k,v in survey["fields"].items()},
                    profiles=list(self.profiles.values()), duplicate_profiles=self.aliases, excluded=excluded)


def compare(prior, latest):
    require(all(prior[k]==latest[k] for k in ("format", "runtime", "project_sha256", "cell_m", "engine")),
            "이전 격자 또는 실행본이 다릅니다.")
    index = {p["name"]:p for p in latest["profiles"]}
    for p in prior["profiles"]:
        name = p["name"]
        require(name in index and all(p[k] == index[name][k] for k in ("profile_sha256","manifest_sha256")),
                "이전 프로필 누락 또는 원본 해시 변경 "+name)
    for k,row in prior["fields"].items():
        require(row["grid_sha256"] == latest["fields"][k]["grid_sha256"], k+" 격자 지문 변경")


def verify_routes(path, report):
    """Correlate a separate route report, including profiles ingested from an earlier directory."""
    data = read(path/"report.json" if path.is_dir() else path)
    require(data["runtime"] == report["runtime"] and data["project_sha256"] == report["project_sha256"],
            "경로 분석 실행본 불일치")
    runs = {p["name"]:p for p in report["profiles"]}
    verified = []
    for tag, row in data["cases"].items():
        if "frames_sha256" not in row:
            continue
        name = report["duplicate_profiles"].get(row["run"],row["run"])
        require(name in runs and row["plan_sha256"] == runs[name]["plan_sha256"]
                and proof_key([row]) == proof_key(runs[name]["phases"]), tag+" 대응하는 원본 주행이 없습니다.")
        verified.append(name)
    require(verified, "대조할 경로 원본 지문이 없습니다.")
    return sorted(verified)


def build(opts):
    root, out = opts.source.resolve(), opts.out.resolve()
    require(not out.exists() and not out.is_relative_to(root), "저장소 외부의 새 출력 폴더가 필요합니다.")
    space, survey = reference(root, opts.survey)
    fields = projection(root, space, survey, opts.grid)
    refs = provenance(root, survey)
    sheet = Sheet(fields)
    excluded = {}
    seen = {}
    for run in profiles(opts.inputs):
        reason = pending(run)
        if reason:
            require(opts.partial, run.name+" "+reason)
            excluded[run.name] = reason
            continue
        print(run.name, flush=True)
        data = inspect(run, root, survey, fields, refs, space)
        if run.name in seen:
            require(seen[run.name] == data["profile_sha256"], "동명 프로필의 증거가 다릅니다.")
            continue
        seen[run.name] = data["profile_sha256"]
        sheet.add(data)
    report = sheet.output(survey, excluded)
    report["qa_sha256"] = {name:space.sha(Path(__file__).with_name(name))
                            for name in ("overlay.py","grid.py","logs.py","sheet.py")}
    for rel in ("tests/spring/qa-travel/review.py","tests/reaudit/arenas.py"):
        report["qa_sha256"][rel] = space.sha(root/rel)
    if opts.previous:
        prior = read(opts.previous/"coverage.json" if opts.previous.is_dir() else opts.previous)
        compare(prior, report)
    report["route_reports"] = [verify_routes(path, report) for path in opts.routes_report]
    require(space.sources(root) == survey["inputs"], "분석 중 실행본이 변경되었습니다.")
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        target = Path(tmp)/"coverage"
        target.mkdir()
        (target/"coverage.json").write_text(json.dumps(report, ensure_ascii=False, sort_keys=True,
                                                       separators=(",", ":"), allow_nan=False)+"\n", encoding="utf-8")
        if not opts.no_chart:
            from sheet import draw
            draw(fields, report, target/"coverage.png")
        target.rename(out)
    print(out, report["counts"])
    for k,v in report["fields"].items():
        print(k, {name:(b["sampled"], b["estimated"]) for name,b in v["bands"].items()},
              "outside", v["outside_reached"], "arenas", sum(map(bool,v["arena_contacts"].values())))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path.cwd())
    parser.add_argument("--survey", type=Path, help="Override the source tree's docs/reaudit/space.json")
    parser.add_argument("--grid", type=Path, required=True, help="Verified grid.py cache")
    parser.add_argument("--out", type=Path, required=True, help="Fresh location outside the repository")
    parser.add_argument("--partial", action="store_true", help="List and exclude in-progress or failed profiles")
    parser.add_argument("--previous", type=Path, help="Verify every previously observed profile and input hash")
    parser.add_argument("--routes-report", action="append", type=Path, default=[],
                        help="Cross-check a separate route report against the selected raw profiles")
    parser.add_argument("--no-chart", action="store_true", help="JSON only, no Pillow required")
    parser.add_argument("inputs", nargs="+", type=Path, help="Profile or batch directories")
    build(parser.parse_args())
