#!/usr/bin/env python3
"""4·5스테이지의 공통 연동을 저장소의 J~O로 검사한다. 사본 하나에서 모두 돌리며 저장소와 사용자의 저장은 건드리지 않는다."""
import argparse
import os
import re
import runpy
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / ".agents/skills/saejae-level-review/scripts"))
from runtime_files import copy_game  # noqa: E402

MAPS = "jklmno"
# 이름, 스크립트, 인수, 일부러 일으키는 오류. 오류가 이보다 많거나 적거나 다르면 실패다
ABSENT = [  # 맵을 뺀 사본에서 돈다
    (f"absent{stage}", "title.gd", [f"--case=absent{stage}"],
     [re.escape(f"journey: 맵 장면을 열 수 없다: res://maps/{key}.tscn ({stage}스테이지)")])
    for stage, key in [(4, "j"), (5, "m")]
]
PROBES = [
    ("bare", "bare.gd", [], []),
    ("rules", "rules.gd", [], []),
    ("quest", "quest.gd", [], []),
    ("slots", "slots.gd", [], []),
    ("fault", "fault.gd", [], []),
    ("reentry", "reentry.gd", [], []),
    ("title", "title.gd", ["--case=present"], []),
    ("scenery4", "scenery.gd", ["--stage=4"], []),
    ("scenery5", "scenery.gd", ["--stage=5"], []),
    ("travel4", "travel.gd", ["--stage=4", "--case=new"], []),
    ("resume4", "travel.gd", ["--stage=4", "--case=resume"], []),
    ("travel5", "travel.gd", ["--stage=5", "--case=new"], []),
    ("resume5", "travel.gd", ["--stage=5", "--case=resume"], []),
]
# 잘못 적은 --stage. 다른 스테이지로 열지 않고 까닭을 알리며 종료값 2로 끝나야 한다
MISTAKES = ("--stage", "--stage=", "--stage=0", "--stage=6", "--stage=-1", "--stage=2x", "--stage=1.5", "--stage=two")
NAMES = ["absent", "mistake", *(row[0] for row in PROBES)]


def profile(home):
    env = {k: v for k, v in os.environ.items() if k not in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY")}
    env.update(HOME=str(home), TMPDIR=str(home), XDG_DATA_HOME=f"{home}/data", XDG_CONFIG_HOME=f"{home}/config",
               XDG_CACHE_HOME=f"{home}/cache", XDG_STATE_HOME=f"{home}/state", GODOT_SILENCE_ROOT_WARNING="1",
               HIGHPASS_PROFILE=f"{home}/data/godot/app_userdata/문경새재")
    return env


@contextmanager
def without(maps, away):
    """사본의 maps/에서 J~O를 잠시 치운다. 나오면 제자리에 돌려놓는다."""
    away.mkdir()
    for letter in MAPS:
        for path in list(maps.glob(letter + "[._]*")):
            path.rename(away / path.name)
    try:
        yield
    finally:
        for path in list(away.iterdir()):
            path.rename(maps / path.name)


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


def probe(game, home, name, script, args, wanted):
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
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--source", type=Path, default=HERE.parents[2], help="project.godot가 있는 폴더")
    ap.add_argument("--work", type=Path, help="사본, 캐시, 로그를 둘 폴더. 저장소 밖이어야 한다. 없으면 시스템 임시 폴더이고 끝나면 지운다")
    ap.add_argument("--only", nargs="+", choices=NAMES, metavar="이름", default=NAMES, help="돌릴 검사. " + " ".join(NAMES))
    a = ap.parse_args()
    source = a.source.resolve()
    lost = [path for letter in MAPS for path in (f"maps/{letter}.tscn", f"maps/{letter}_data.gd") if not (source / path).is_file()]
    if lost:
        ap.error("맵이 빠졌다: " + ", ".join(lost))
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
    copy_game(source, game)
    runpy.run_path(str(HERE.parents[1] / "spring/qa-travel/play.py"))["import_copy"](game)

    def run(row):
        home = root / ("travel%s" % row[0][-1] if row[0].startswith("resume") else row[0])  # 이어하기는 앞 과정의 저장을 읽는다
        home.mkdir(exist_ok=True)
        return probe(game, home, *row)

    good = True
    if "absent" in a.only:
        with without(game / "maps", root / "away"):
            for row in ABSENT:
                good = run(row) and good
    if "mistake" in a.only:
        good = refuse(game, root / "mistake") and good
    for row in PROBES:
        if row[0] in a.only:
            good = run(row) and good
    print("모두 통과" if good else "실패가 있다")
    raise SystemExit(0 if good else 1)


if __name__ == "__main__":
    main()
