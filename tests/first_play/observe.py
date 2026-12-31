"""Generate offline observer pages and split a recorded session into held evidence."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys

NAMES = dict(a="감돌벼루", b="도래골", c="송곳니재", d="너럭여울", e="겹굽이벼랑", f="감투바위재")
TEXT = ("observed", "reported", "landmark", "choice", "return", "fatigue", "value")
MARKS = {"choice", "hesitate", "discover", "return", "help"}
# After a pause the same elapsed millisecond is retained. A finished run cannot restart.
ALLOWED = {
    "idle": {"start"}, "running": MARKS | {"pause", "hidden", "finish", "stop"},
    "paused": {"resume", "finish", "stop"}, "finish": set(), "stop": set()
}
STATE = {"start": "running", "resume": "running", "pause": "paused",
         "hidden": "paused", "finish": "finish", "stop": "stop"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def encode(data):
    return json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False) + "\n"


def current(root):
    sys.path.insert(0, str(root/".agents/skills/saejae-level-review/scripts"))
    import stage
    from experience import KNOWN
    os.chdir(root)
    for name in ("project.godot", "main.tscn"):
        stage.file(name)
    for key in NAMES:
        stage.file("maps/"+key+"_data.gd")
        stage.file("maps/"+key+".tscn")
    runtime = stage.fingerprint(stage.files(stage.RUNTIME))
    return {s: dict(format="saejae-observer-1", runtime=runtime, stage=s,
                    names={k: NAMES[k] for k in KNOWN[s]}) for s in (1, 2)}


def build(configs, out):
    template = Path(__file__).with_name("form.html").read_text(encoding="utf-8")
    token = '{"format":"unbound"}'
    require(template.count(token) == 1, "관찰지 템플릿 확인 필요")
    out.mkdir(parents=True, exist_ok=False)
    for stage, config in configs.items():
        dest = out / f"stage{stage}-{config['runtime'][:12]}.html"
        dest.write_text(template.replace(token, encode(config)), encoding="utf-8")
        print(dest)


def read_clock(events):
    state, elapsed = "idle", 0
    require(type(events) is list, "기록 형식 오류")
    for e in events:
        require(type(e) is list and len(e) == 2, "시점 형식 오류")
        action, ms = e
        require(type(action) is str and action in ALLOWED[state], "진행 순서 오류")
        require(type(ms) is int and elapsed <= ms < 2**53, "시간 오류")
        require(state == "running" or ms == elapsed, "대기 시간이 포함됨")
        elapsed = ms
        state = STATE.get(action, state)
    require(state != "running", "측정을 멈춘 뒤 내보내기 필요")
    require(state != "finish" or elapsed > 0, "통과 시간 누락")
    return state, elapsed/1000 if events else None


def records(raw, config):
    keys = list(config["names"])
    require(type(raw) is dict and set(raw) == {
        "format", "runtime", "stage", "session", "experience", "fields", "consent", "outside_help", "redacted"
    }, "원본 형식 오류")
    require(all(raw[k] == config[k] for k in ("format", "runtime", "stage")) and
            type(raw["stage"]) is int, "실행본 또는 스테이지 불일치")
    require(raw["redacted"] is True and raw["consent"] is True, "동의 또는 비식별 확인 누락")
    require(type(raw["outside_help"]) is bool, "추가 힌트 여부 누락")
    sid = raw["session"]
    require(type(sid) is str and re.fullmatch("[0-9a-f]{16}", sid), "세션 번호 오류")
    kind = raw["experience"]
    require(kind in ("fresh", "known", "practice"), "초행 조건 누락")
    require(type(raw["fields"]) is dict and set(raw["fields"]) == set(keys), "지도 목록 불일치")
    scope = dict(stage=config["stage"], runtime=config["runtime"], session=sid)
    plays = dict(**scope, fields={})
    output = {"playtest.json": plays}
    all_first, attempted, cues = True, False, raw["outside_help"]
    for key in keys:
        row = raw["fields"][key]
        require(type(row) is dict and set(row) == {*TEXT, "first", "explore"}, key+" 기록 항목 오류")
        for name in TEXT:
            value = row[name]
            require(type(value) is str and len(value) <= 2000, key+" 메모 길이 오류")
            require(not re.search(r"@|https?://|01[016789][ .-]?\d{3,4}[ .-]?\d{4}", value, re.I),
                    key+" 연락처나 주소 삭제 필요")
        require(all_first or not row["first"], key+" 앞 지도 미통과")
        first, first_s = read_clock(row["first"])
        explore, explore_s = read_clock(row["explore"])
        all_first = all_first and first == "finish"
        attempted = attempted or bool(row["first"])
        cues = cues or any(e[0] == "help" for e in row["first"] + row["explore"])
        output[key+".json"] = dict(**scope, id=key, kind="observer-log", experience=kind,
            first_s=first_s, explore_s=explore_s, first_status=first, explore_status=explore,
            observed=row["observed"], reported=row["reported"], outside_help=raw["outside_help"],
            first_events_ms=row["first"], explore_events_ms=row["explore"])
        plays["fields"][key] = {
            "kind": ("unmeasured" if not row["first"] else
                     {"fresh": "human-first-play", "known": "revisit", "practice": "practice"}[kind]),
            "unaided": False, "completed": first == explore == "finish",
            "first_s": first_s, "explore_s": explore_s,
            **{name: row[name] for name in TEXT[2:]},
            "verdict": "hold", "notes": f"docs/evidence/first-play/{sid}/{key}.json",
        }
    require(attempted, "첫 통과를 시작한 기록이 없음")
    require(all_first or not any(r["explore"] for r in raw["fields"].values()), "초행 전에 자유 탐험을 시작함")
    for row in plays["fields"].values():
        row["unaided"] = row["kind"] == "human-first-play" and not cues
    return output


def warnings_for_review(bundle):
    """Report blockers only. A complete transcript remains on hold."""
    from experience import text
    seen = set()
    for key, row in bundle["playtest.json"]["fields"].items():
        log = bundle[key+".json"]
        missing = [k for k in TEXT if not text(log[k] if k in log else row[k])]
        if not row["unaided"]:
            yield key+" 무안내 초행 조건 미충족"
        if not row["completed"]:
            yield key+" 첫 통과 또는 자유 탐험 미완료"
        if missing:
            yield key+" 미기록 항목 " + ", ".join(missing)
        if text(log["observed"]) and log["observed"].strip() == log["reported"].strip():
            yield key+" 관찰과 진술이 동일함"
        choice = row["choice"].strip()
        if text(choice) and choice in seen:
            yield key+" 선택 이유가 다른 지도와 동일함"
        seen.add(choice)


def unique(pairs):
    require(len(pairs) == len(dict(pairs)), "중복 JSON 키")
    return dict(pairs)


def split(configs, path, out):
    require(path.stat().st_size <= 2_000_000, "기록 용량 초과")
    content = path.read_bytes()
    raw = json.loads(content.decode("utf-8"), object_pairs_hook=unique)
    require(type(raw) is dict and type(raw.get("stage")) is int and raw["stage"] in configs,
            "스테이지 번호 확인 필요")
    bundle = records(raw, configs[raw["stage"]])
    target = out/raw["session"]
    target.mkdir(parents=True, exist_ok=False)
    for key, doc in bundle.items():
        (target/key).write_text(encode(doc), encoding="utf-8")
    print("아트 보류 · 검수자 대조용", target)
    print("원본 SHA-256", hashlib.sha256(content).hexdigest())
    for warning in warnings_for_review(bundle):
        print("  ·", warning)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "split"))
    parser.add_argument("--source", type=Path, default=Path.cwd())
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--record", type=Path)
    opt = parser.parse_args()
    root, out = opt.source.resolve(), opt.out.resolve()
    require(not out.is_relative_to(root), "저장소 밖의 개인 작업 폴더를 지정하세요.")
    path = opt.record.resolve() if opt.record else None
    configs = current(root)
    if opt.action == "build":
        require(not path, "build에는 원본을 지정하지 마세요.")
        build(configs, out)
    else:
        require(path is not None, "분리할 --record가 필요합니다.")
        split(configs, path, out)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, TypeError) as err:
        sys.exit("보류 · "+str(err))
