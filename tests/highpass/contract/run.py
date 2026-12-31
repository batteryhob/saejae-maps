#!/usr/bin/env python3
"""4·5스테이지의 공통 연동을 임시 사본에서 검사한다. 저장소와 사용자의 저장은 건드리지 않는다.

기본은 임시 맵(fixture.py)이라 J~O가 없거나 만드는 중이어도 돌아간다. --live 4 5는 그 스테이지의 진짜 맵을 쓴다.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.dont_write_bytecode = True
import fixture  # noqa: E402

HERE = Path(__file__).resolve().parent
PARTS = ("src", "maps", "fonts", "project.godot", "main.tscn", "pieces", "art")
# 이름, 스크립트, 인수, 일부러 일으키는 오류. 오류가 이보다 많거나 적거나 다르면 실패다
ABSENT = [
    (f"absent{stage}", "title.gd", [f"--case=absent{stage}"],
     [re.escape(f"journey: 맵 장면을 열 수 없다: res://maps/{key}.tscn ({stage}스테이지)")])
    for stage, key in [(4, "j"), (5, "m")]
]
# 검사 자신의 시험. 임시 맵으로만 돈다
BARE = ("bare", "bare.gd", [], [])
# 지형 잡음의 씨앗이 맵 글자라(geo/ground.gd) 빌려 온 지형의 바닥이 1 m 안팎으로 달라진다. 임시 맵에서만 넘긴다
DRIFT = r"map [%s]: \S+: y [-\d.]+인데 설 수 있는 바닥은 [-\d.]+다\. 1 m 안으로 맞춘다"
PROBES = [
    ("rules", "rules.gd", [], []),
    ("quest", "quest.gd", [], []),
    ("slots", "slots.gd", [], []),
    ("title", "title.gd", ["--case=present"], []),
    ("kick4", "kick.gd", ["--stage=4"], []),
    ("kick5", "kick.gd", ["--stage=5"], []),
    ("travel4", "travel.gd", ["--stage=4", "--case=new"], []),
    ("resume4", "travel.gd", ["--stage=4", "--case=resume"], []),
    ("travel5", "travel.gd", ["--stage=5", "--case=new"], []),
    ("resume5", "travel.gd", ["--stage=5", "--case=resume"], []),
]
# 잘못 적은 --stage. 다른 스테이지로 열지 않고 까닭을 알리며 종료값 2로 끝나야 한다
MISTAKES = ("--stage", "--stage=", "--stage=0", "--stage=6", "--stage=-1", "--stage=2x", "--stage=1.5", "--stage=two")


def copy(source, game):
    game.mkdir()
    skip = shutil.ignore_patterns(".git", ".godot", "*.uid", "*.import", "*.tmp")
    for part in PARTS:
        path = source / part
        if path.is_file():
            shutil.copyfile(path, game / part)
        elif path.is_dir():
            shutil.copytree(path, game / part, ignore=skip)


def profile(home):
    env = {k: v for k, v in os.environ.items() if k not in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY")}
    env.update(HOME=str(home), TMPDIR=str(home), XDG_DATA_HOME=f"{home}/data", XDG_CONFIG_HOME=f"{home}/config",
               XDG_CACHE_HOME=f"{home}/cache", XDG_STATE_HOME=f"{home}/state", GODOT_SILENCE_ROOT_WARNING="1",
               HIGHPASS_PROFILE=f"{home}/data/godot/app_userdata/문경새재")
    return env


def refuse(game, home):
    home.mkdir()
    flaws = []
    for arg in MISTAKES:
        done = subprocess.run(["godot", "--headless", "--path", str(game), "--", arg], env=profile(home), cwd=home,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60)
        errors = re.findall(r"^(?:SCRIPT |USER )?ERROR: (.*)$", done.stdout, re.M)
        if done.returncode != 2 or len(errors) != 1 or not errors[0].startswith(f"journey: {arg}: "):
            flaws.append(f"{arg}: 종료값 {done.returncode}, 오류 {errors}")
    print(f"{'실패' if flaws else '통과'}  mistake  {len(MISTAKES):>5}건")
    for line in flaws:
        print("      " + line)
    return not flaws


def probe(game, home, drift, name, script, args, wanted):
    env = profile(home)
    began = time.monotonic()
    log = home.parent / f"{name}.log"
    with log.open("w") as stream:  # 오래 걸리는 검사를 도는 동안에도 읽을 수 있다
        try:
            code = subprocess.run(["godot", "--headless", "--fixed-fps", "60", "--path", str(game), "--script",
                                   str(HERE / script), "--", *args], env=env, cwd=home, stdout=stream,
                                  stderr=subprocess.STDOUT, timeout=1800).returncode
        except subprocess.TimeoutExpired:
            code = "없음. 30분 안에 끝나지 않았다"
    out = log.read_text("utf-8", errors="replace")
    errors = re.findall(r"^(?:SCRIPT |USER )?ERROR: (.*)$", out, re.M)
    if drift:
        errors = [e for e in errors if not re.fullmatch(DRIFT % drift, e)]
    flaws = [line for line in out.splitlines() if line.startswith("FAIL ")]
    for want in wanted:
        hit = next((e for e in errors if re.fullmatch(want, e)), None)
        if hit is None:
            flaws.append(f"나야 할 오류가 없다: {want}")
        else:
            errors.remove(hit)
    flaws += [f"엔진 오류: {e}" for e in errors]
    tally = re.search(r"^HIGHPASS checks=([1-9]\d*) failures=(\d+)$", out, re.M)
    if tally is None and not wanted:
        flaws.append("검사가 끝까지 돌지 않았다")
    if code != (2 if wanted else 0):
        flaws.append(f"종료값 {code}")
    print(f"{'실패' if flaws else '통과'}  {name:8} {tally[1] if tally else len(wanted):>5}건  {time.monotonic() - began:5.1f}초", flush=True)
    for line in flaws[:20]:
        print("      " + line)
    return not flaws


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--source", type=Path, default=HERE.parents[2], help="project.godot가 있는 폴더")
    ap.add_argument("--work", type=Path, help="사본, 캐시, 로그를 둘 폴더. 저장소 밖이어야 한다. 없으면 시스템 임시 폴더이고 끝나면 지운다")
    ap.add_argument("--live", type=int, nargs="*", choices=(4, 5), default=[], help="임시 맵 대신 진짜 맵을 쓸 스테이지")
    ap.add_argument("--only", nargs="*", help="돌릴 검사. absent bare mistake %s" % " ".join(p[0] for p in PROBES))
    a = ap.parse_args()
    source = a.source.resolve()
    if a.work is not None:
        work = a.work.resolve()
        if work == source or source in work.parents:
            ap.error("--work는 저장소 밖이어야 한다")
        work.mkdir(parents=True, exist_ok=True)
    keep = tempfile.TemporaryDirectory(prefix="highpass-") if a.work is None else None
    root = Path(keep.name) if keep else Path(tempfile.mkdtemp(prefix="contract-", dir=work))
    if not keep:
        print(root, flush=True)
    game = root / "game"
    copy(source, game)
    for stage in a.live:
        for letter in fixture.STAGES[stage]["maps"]:
            for tail in (".tscn", "_data.gd"):
                if not (game / "maps" / (letter + tail)).is_file():
                    ap.error(f"--live {stage}: maps/{letter}{tail}가 아직 없다")

    drift = "".join(rule["maps"] for stage, rule in fixture.STAGES.items() if stage not in a.live)

    def run(row):
        home = root / ("travel%s" % row[0][-1] if row[0].startswith("resume") else row[0])  # 이어하기는 앞 과정의 저장을 읽는다
        home.mkdir(exist_ok=True)
        return probe(game, home, drift, *row)

    def wanted(name):
        return a.only is None or name in a.only

    good = True
    if wanted("absent") and not a.live:  # 맵이 아직 없는 상태. 임시 맵을 넣기 전에 본다
        for letter in "jklmno":
            for path in (game / "maps").glob(letter + "[._]*"):
                path.unlink()
        for row in ABSENT:
            good = run(row) and good
    for stage in fixture.STAGES:
        if stage not in a.live:
            fixture.build(game / "maps", stage)
    if wanted("mistake"):
        good = refuse(game, root / "mistake") and good
    for row in PROBES if a.live else [BARE, *PROBES]:
        if wanted(row[0]):
            good = run(row) and good
    print("모두 통과" if good else "실패가 있다")
    raise SystemExit(0 if good else 1)


if __name__ == "__main__":
    main()
