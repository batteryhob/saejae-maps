"""J–O의 나무·돌·덤불·낮은 포기와 접지 음영, 노출 자료를 원본 밖의 사본에서 다시 만든다.

구성은 scenes.gd, 배치는 plan.gd, 부딪힘은 placement/solver/solve.cpp, 시선과 걷는 자리는 sight.cpp가 맡는다.
"""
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
sys.path[:0] = [str(HERE.parent / "summer"), str(RUNTIME)]
from fit import fit, root, write  # noqa: E402  여름과 같은 규칙으로 뺀다
from wash import _water, raster  # noqa: E402

SEASON = dict(j="autumn", k="autumn", l="autumn", m="winter", n="winter", o="winter")
PRODUCTS = ("ground.tscn", "siting.json", "clearance.json", "contact.res", "wash.res")


def godot(folder, script=None, *args, limit=1200):
    """스크립트 오류가 나면 장면이 끝나지 않고 기다린다. 오류를 보는 즉시 멈춘다."""
    env = dict(os.environ, HOME=str(folder / "home"), GODOT_SILENCE_ROOT_WARNING="1")
    env.pop("SJ_BASE_FOREST", None)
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
    for top in ("art", "fonts", "maps", "src"):
        source = {p.relative_to(PROJECT) for p in (PROJECT / top).rglob("*") if p.is_file()}
        for old in [p for p in (game / top).rglob("*") if p.is_file()]:
            name = old.relative_to(game)
            if name not in source and name.suffix not in (".uid", ".import"):
                old.unlink()
        for name in sorted(source):
            goal = game / name
            if not goal.exists() or not filecmp.cmp(PROJECT / name, goal, shallow=False):
                goal.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(PROJECT / name, goal)
                changed = changed or name.suffix in (".png", ".jpg", ".ttf", ".otf")
    for name in ("project.godot", "main.tscn"):
        shutil.copyfile(PROJECT / name, game / name)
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
    young = json.loads((work / "edge.json").read_text())["young"]
    pinned = {root(r) for r in rows["trees"][:len(rows["trees"]) + len(young) - rows["stats"]["kept"]["tree"]]}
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
    if (int(lods) != 3 * int(trunks) or int(trunks) != counts["trees"] + counts["young"]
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
    edge = json.loads((work / "edge.json").read_text())
    fits = json.loads((work / "clearance.json").read_text())
    rows["trees"] = [r for r in rows["trees"] if root(r) not in spots["TREE"]]
    edge["young"] = [r for r in edge["young"] if root(r) not in spots["TREE"]]
    rows["stones"] = [r for r in rows["stones"] if r[0] == "berry" or root(r) not in spots["STONE"]]
    fits["trees"] = [r for r in fits["trees"] if root([None, *r[:2]]) not in spots["TREE"]]
    fits["stones"] = [r for r in fits["stones"] if root([None, *r[:2]]) not in spots["STONE"]]
    counts = rows["stats"]["selected"]
    counts.update(trees=len(rows["trees"]), young=len(edge["young"]))
    gone = rows["stats"]["fit"].setdefault("crossed", dict(trees=0, stones=0))
    gone["trees"] += len(spots["TREE"])
    gone["stones"] += len(spots["STONE"])
    write(work, "siting.json", rows)
    write(work, "edge.json", edge)
    write(work, "clearance.json", fits)


def stage(folder, m):
    """빈 표로 시작한다. 앞서 만든 결과를 다음 후보에 되먹이지 않는다."""
    art = folder / "game" / "art"
    (art / m).mkdir(exist_ok=True)
    scene = (PROJECT / "art" / "g" / "ground.tscn").read_text()
    (art / m / "ground.tscn").write_text(scene.replace('"summer"', f'"{SEASON[m]}"'))
    (art / "shared" / "groves" / f"{m}.json").write_text("[]\n")
    (art / m / "clearance.json").write_text('{"stones":[],"trees":[]}\n')


def build(folder, m):
    art = folder / "game" / "art"
    work = folder / m
    work.mkdir(exist_ok=True)
    stage(folder, m)
    godot(folder, HERE / "plan.gd", m, work)

    def place():
        shutil.copyfile(work / "siting.json", art / m / "siting.json")
        for kind in ("edge", "groves"):
            shutil.copyfile(work / f"{kind}.json", art / "shared" / kind / f"{m}.json")

    place()
    light_field(folder, m, work)
    fit(work, bend(folder, m, survey(folder, m, "candidates")))
    prune(work, crossings(folder, m, "candidates"))
    # 부딪힘을 피해 기울인 나무가 새로 넘을 수 있다. 넘는 것이 없을 때까지 빼고 다시 잰다.
    for _ in range(4):
        counts = tally(work)
        place()
        shutil.copyfile(work / "clearance.json", art / m / "clearance.json")
        line = settled(folder, m)
        crossed = crossings(folder, m, "final")
        if not crossed:
            break
        prune(work, crossed)
    else:
        raise RuntimeError(f"{m}: protected space is still crossed, see {work / 'final-sight.txt'}")
    light_field(folder, m, work)
    print("BUILT", m, line, counts, flush=True)


def publish(folder, m):
    """검사를 통과한 결과만 원본에 넣는다."""
    art = folder / "game" / "art"
    for name in PRODUCTS:
        goal = PROJECT / "art" / m / name
        goal.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(art / m / name, goal)
    for kind in ("edge", "groves"):
        shutil.copyfile(art / "shared" / kind / f"{m}.json", PROJECT / "art" / "shared" / kind / f"{m}.json")
    print("PUBLISHED", m, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="원본 밖의 작업 폴더. 다시 쓰면 바뀐 파일만 옮긴다")
    parser.add_argument("--check", action="store_true", help="배치를 새로 만들지 않고 원본에 든 결과를 그대로 검사한다")
    parser.add_argument("--publish", action="store_true", help="검사를 통과한 맵의 결과를 원본에 넣는다")
    parser.add_argument("maps", choices=list(SEASON), nargs="+")
    args = parser.parse_args()
    folder = args.out.resolve()
    if folder.is_relative_to(PROJECT):
        parser.error("--out must be outside the project")
    if args.check and args.publish:
        parser.error("--check only reads the project")
    (folder / "game").mkdir(parents=True, exist_ok=True)
    refresh(folder)
    tools(folder)
    for m in dict.fromkeys(args.maps):
        if args.check:
            (folder / m).mkdir(exist_ok=True)
            line = settled(folder, m, "shared")
            crossed = crossings(folder, m, "shared")
            if crossed:
                raise RuntimeError(f"{m}: {crossed}")
            print("CHECKED", m, line, flush=True)
            continue
        build(folder, m)
        if args.publish:
            publish(folder, m)


if __name__ == "__main__":
    main()
