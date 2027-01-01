"""J–O에 들어 있는 나무와 돌이 부딪히거나 비운 자리를 넘지 않는지 검사한다. 원본은 읽기만 하고 사본은 --out에 만든다.

  python3 -B tools/woodland/j_o/build.py --out <저장소 밖 폴더> --check j k l m n o

숲을 다시 만들어 원본에 넣는 일은 dense.py만 한다. 옮기는 법과 재검사는 같은 폴더의 README.md에 있다.
"""
# 부딪힘은 placement/solver/solve.cpp, 시선과 걷는 자리는 sight.cpp가 잰다. 맞춤과 굽기 함수는 dense.py가 불러 쓴다.
import argparse
import filecmp
import json
import os
import shutil
import signal
import subprocess
import sys
import threading
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2]
PLACEMENT = HERE.parent / "placement"
RUNTIME = PLACEMENT / "runtime"
sys.path[:0] = [str(HERE.parent / "summer"), str(RUNTIME), str(PROJECT / ".agents/skills/saejae-level-review/scripts")]
from fit import fit, root, write  # noqa: E402  여름과 같은 규칙으로 뺀다
from runtime_files import RUNTIME as GAME, player_file  # noqa: E402  배포, 검수와 같은 게임 파일 목록
from wash import _water, raster  # noqa: E402

MAPS = "jklmno"
MOVED = """이 도구는 검사만 한다. 아무것도 바꾸지 않고 멈췄다.
옛 숲을 만들어 넣던 기능은 지웠다. 지면 장면까지 덮어써서 지금의 계절과 새 숲을 잃게 했다.
  들어 있는 숲을 검사   python3 -B tools/woodland/j_o/build.py --out <저장소 밖 폴더> --check j k l m n o
  숲을 다시 만들기      python3 -B tools/woodland/j_o/dense.py --out <저장소 밖 폴더> k
  옮기는 법과 재검사    tools/woodland/j_o/README.md"""


class Removed(argparse.Action):
    """없앤 선택지를 쓰면 다른 인자를 살피기 전에 멈춘다."""

    def __call__(self, parser, *_):
        parser.error(MOVED)


def godot(folder, script=None, *args, limit=1200):
    """스크립트 오류가 나면 장면이 끝나지 않고 기다린다. 오류를 보는 즉시 멈춘다."""
    env = dict(os.environ, HOME=str(folder / "home"), GODOT_SILENCE_ROOT_WARNING="1")
    cmd = ["godot", "--headless", "--path", str(folder / "game")]
    cmd += ["--script", str(script), "--", *map(str, args)] if script else ["--import"]
    run = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, text=True, start_new_session=True)

    def stop():
        try:
            os.killpg(run.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass

    timer = threading.Timer(limit, stop)
    timer.start()
    failed = False
    for line in run.stdout:
        if line.strip() and not line.startswith("Godot Engine"):
            print(line, end="", flush=True)
        if "ERROR:" in line and not failed:
            failed = True
            threading.Timer(2, stop).start()
    run.wait()
    timer.cancel()
    if run.returncode or failed:
        raise RuntimeError(f"Godot failed while running {script or 'import'}")


def refresh(folder):
    """사본을 지금 원본에 맞춘다. 이미 가져온 자산의 .godot 캐시는 그대로 쓴다."""
    game = folder / "game"
    changed = not (game / ".godot").exists()
    for top in GAME:
        source = {p.relative_to(PROJECT) for p in (PROJECT / top, *(PROJECT / top).rglob("*"))
                  if p.is_file() and player_file(p.relative_to(PROJECT), PROJECT)}
        for old in [p for p in (game / top).rglob("*") if p.is_file()]:
            name = old.relative_to(game)
            if name not in source and name.suffix not in (".uid", ".import", ".jpg"):  # .jpg는 Godot이 건물 .glb에서 꺼낸다
                old.unlink()
        for name in sorted(source):
            goal = game / name
            if not goal.exists() or not filecmp.cmp(PROJECT / name, goal, shallow=False):
                goal.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(PROJECT / name, goal)
                changed = changed or name.suffix in (".png", ".jpg", ".ttf", ".otf", ".glb")
    if changed:
        godot(folder)


def tools(folder):
    cxx = [os.environ.get("CXX", "g++"), "-std=c++17", "-O3", "-ffp-contract=off"]
    for source, name in ((PLACEMENT / "solver" / "solve.cpp", "solve"), (HERE / "sight.cpp", "sight"), (HERE / "lean.cpp", "lean")):
        subprocess.run([*cxx, source, "-o", folder / name], check=True)


def light_field(folder, m, work):
    """접지 자세로 수관·물가·노출·밑동의 네 채널을 굽는다. 물이 없는 맵은 물가가 비어 있다."""
    out = raster(m, work / "contact.res.samples")
    banks = np.array(json.loads((work / "banks.json").read_text()), dtype=np.float32)
    if len(banks) != 0:
        origin = np.fromfile(work / "contact.res.samples", "<f4", count=2)
        out[:, :, 1] = _water(out.shape[:2], banks, origin) * 255
    elif m == "j":
        raise ValueError("j: no river sections")
    h, w, _ = out.shape
    out.tofile(work / "wash.rgba")
    godot(folder, RUNTIME / "wash.gd", work / "wash.rgba", w, h, work / "wash.res")
    for name in ("contact.res", "wash.res"):
        shutil.copyfile(work / name, folder / "game" / "art" / m / name)


def survey(folder, m, label):
    """지금 사본에 든 표를 실제 런타임이 놓은 자세로 받아 C++로 부딪힘을 잰다."""
    work = folder / m
    binary = work / f"{label}.bin"
    godot(folder, HERE / "survey.gd", m, binary, work / "contact.res")
    report = work / f"{label}.txt"
    with report.open("w") as stream:
        subprocess.run([folder / "solve", binary], stdout=stream, check=True, timeout=1200)
    return report


def bend(folder, m, report):
    """맵이 정한 소나무가 solve.cpp로 풀리지 않거나 너비가 8할에 못 미치면 lean.cpp가 찾은 자세로 바꾼다. 그래도 없으면 fit()이 멈춘다."""
    work = folder / m
    rows = json.loads((work / "siting.json").read_text())
    pinned = {root(r) for r in rows["trees"][:len(rows["trees"]) - rows["stats"]["kept"]["tree"]]}
    lines, bent = [], False
    for line in report.read_text().splitlines():
        kind, x, z, *rest = line.split()
        if kind == "TREE":
            stands = rest[2] == "1" and np.hypot(float(rest[3]), float(rest[4])) >= .799
            bent = not stands and root([None, float(x), float(z)]) in pinned
            if bent:
                found = subprocess.run([folder / "lean", report.with_suffix(".bin"), x, z], stdout=subprocess.PIPE, text=True)
                print("BENT", m, found.stdout.strip() or line, flush=True)
                lines += found.stdout.splitlines() or [line]
        if not (bent and kind in ("TREE", "STONE")):
            lines.append(line)
    report.write_text("\n".join(lines) + "\n")
    return report


def tally(work):
    """붉은 열매 덤불도 siting의 돌 목록에 산다. 수를 따로 적는다."""
    rows = json.loads((work / "siting.json").read_text())
    gone = {tuple(np.float32(r[:2])) for r in json.loads((work / "clearance.json").read_text())["stones"]}
    shrubs = sum(r[0] == "berry" for r in rows["stones"])
    left = sum(r[0] != "berry" and tuple(np.float32(r[1:3])) not in gone for r in rows["stones"])
    rows["stats"]["selected"].update(outcrops=left)
    if shrubs:
        rows["stats"]["selected"].update(shrubs=shrubs)
    write(work, "siting.json", rows)
    return rows["stats"]["selected"]


def settled(folder, m, label="final"):
    """마지막 표가 실제로 부딪힘 없이 서는지 다시 잰다. 남으면 멈춘다."""
    report = survey(folder, m, label)
    lines = report.read_text().splitlines()
    if len(lines) != 1 or not lines[0].startswith("COUNT "):
        raise RuntimeError(f"{m}: inspect unresolved collisions in {report}")
    _, trunks, lods, rocks, fixed = lines[0].split()
    counts = json.loads((folder / "game" / "art" / m / "siting.json").read_text())["stats"]["selected"]
    if (int(lods) != 3 * int(trunks) or int(trunks) != counts["trees"]
            or int(rocks) != counts["outcrops"] or int(fixed) <= 0):
        raise RuntimeError(f"{m}: unexpected submission counts in {report}: {lines[0]} against {counts}")
    return lines[0]


def space(folder, m):
    """비워 둘 공간의 선분. 배치와 무관하므로 맵과 구성표가 그대로면 앞의 것을 쓴다."""
    rays = folder / m / "space.rays"
    sources = [HERE / "sight.gd", HERE / "scenes.gd", PROJECT / "maps" / f"{m}_data.gd", PROJECT / "src" / "geo" / "land.gd"]
    if not rays.exists() or rays.stat().st_mtime < max(p.stat().st_mtime for p in sources):
        godot(folder, HERE / "sight.gd", m, rays)
    return rays


def crossings(folder, m, label):
    """실제 나무와 돌의 면이 시선, 걷는 길, 전투터, 차는 자리, 언 개울, 빠져나오는 틈을 넘는 것들."""
    work = folder / m
    result = subprocess.run([folder / "sight", work / f"{label}.bin", space(folder, m)],
                            stdout=subprocess.PIPE, text=True, timeout=1200)
    (work / f"{label}-sight.txt").write_text(result.stdout)
    lines = result.stdout.splitlines()
    if result.returncode not in (0, 1) or not lines or not lines[-1].startswith("SPACE "):
        raise RuntimeError(f"{m}: the protected space check did not finish")
    print(lines[-1], flush=True)
    return [line for line in lines if line.startswith("CROSS ")]


def prune(work, crossed):
    """넘은 장식만 뺀다. 구성표가 부른 나무가 걸리면 구성을 고쳐야 하므로 멈춘다."""
    spots = {"TREE": set(), "STONE": set()}
    for line in crossed:
        _, what, x, z, *_ = line.split()
        spots[what].add(root([None, float(x), float(z)]))
    named = {root([None, *row[:2]]): row for row in json.loads((work / "groups.json").read_text())["named"]}
    if spots["TREE"] & named.keys():
        raise RuntimeError(f"A named tree crosses the protected space: {crossed}")
    rows = json.loads((work / "siting.json").read_text())
    lost = named.keys() - {root(r) for r in rows["trees"]}
    if lost:
        print("LOST", [named[at] for at in lost], flush=True)
    fits = json.loads((work / "clearance.json").read_text())
    rows["trees"] = [r for r in rows["trees"] if root(r) not in spots["TREE"]]
    rows["stones"] = [r for r in rows["stones"] if r[0] == "berry" or root(r) not in spots["STONE"]]
    fits["trees"] = [r for r in fits["trees"] if root([None, *r[:2]]) not in spots["TREE"]]
    fits["stones"] = [r for r in fits["stones"] if root([None, *r[:2]]) not in spots["STONE"]]
    counts = rows["stats"]["selected"]
    counts.update(trees=len(rows["trees"]))
    gone = rows["stats"]["fit"].setdefault("crossed", dict(trees=0, stones=0))
    gone["trees"] += len(spots["TREE"])
    gone["stones"] += len(spots["STONE"])
    write(work, "siting.json", rows)
    write(work, "clearance.json", fits)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
                                     usage="%(prog)s --out OUT --check {j,k,l,m,n,o} ...")
    parser.add_argument("--out", type=Path, required=True, help="원본 밖의 작업 폴더. 다시 쓰면 바뀐 파일만 옮긴다")
    parser.add_argument("--check", action="store_true", help="원본에 든 결과를 그대로 검사한다")
    parser.add_argument("--publish", nargs=0, action=Removed, help="없앤 기능. 쓰면 아무것도 바꾸지 않고 멈춘다. dense.py를 쓴다")
    parser.add_argument("maps", choices=list(MAPS), nargs="+")
    args = parser.parse_args()
    if not args.check:
        parser.error(MOVED)
    folder = args.out.resolve()
    if folder.is_relative_to(PROJECT):
        parser.error("--out must be outside the project")
    (folder / "game").mkdir(parents=True, exist_ok=True)
    refresh(folder)
    tools(folder)
    for m in dict.fromkeys(args.maps):
        (folder / m).mkdir(exist_ok=True)
        line = settled(folder, m, "shared")
        crossed = crossings(folder, m, "shared")
        if crossed:
            raise RuntimeError(f"{m}: {crossed}")
        print("CHECKED", m, line, flush=True)


if __name__ == "__main__":
    main()
