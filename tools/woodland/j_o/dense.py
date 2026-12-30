"""J–O의 숲을 다시 만든다. 온전한 크기의 성목과 억새, 마른풀을 사본에 심고, 부딪힘과 시선 검사를 통과한 결과만 남긴다.

  python3 -B tools/woodland/j_o/dense.py --out <저장소 밖 폴더> k             만들고 검사한다. 원본은 읽기만 한다
  python3 -B tools/woodland/j_o/dense.py --out <저장소 밖 폴더> --publish k   통과한 맵을 원본에 넣는다

원본에 쓰는 것은 맵마다 여섯 파일이다.
  art/<맵>/       siting.json  clearance.json  contact.res  wash.res
  art/shared/     edge/<맵>.json  groves/<맵>.json
지면 장면(ground.tscn), 계절(art/shared/season), 관목(art/shared/shrubs)은 다른 담당의 것이라 쓰지 않는다.
옮기는 법과 재검사는 같은 폴더의 README.md에 있다.
"""
# 앞서 심은 성목은 adults.json, 새 군락의 짜임은 groves.gd, 놓는 일은 dense.gd가 맡는다. 돌과 붉은 열매는 원본의 표를 그대로 쓴다.
# 검사와 굽기는 build.py의 것을 고치지 않고 부른다. 줄인 성목(young)은 비우고 관목은 심지 않는다.
import argparse
from pathlib import Path
import shutil

import build
from build import HERE, MAPS, PLACEMENT, PROJECT, bend, crossings, fit, godot, light_field, prune, settled, survey, tally

LEDGERS = ("siting.json", "clearance.json", "contact.res", "wash.res")  # ground.tscn에는 계절 담당의 노드가 있다. 여기에 더하지 않는다


def compiled(folder):
    """검사기의 원본이 그대로면 앞서 만든 실행 파일을 쓴다."""
    sources = [*(PLACEMENT / "solver").glob("*.[ch]pp"), HERE / "sight.cpp", HERE / "lean.cpp"]
    made = [folder / name for name in ("solve", "sight", "lean")]
    if not all(p.exists() for p in made) or min(p.stat().st_mtime for p in made) < max(p.stat().st_mtime for p in sources):
        build.tools(folder)


def place(folder, m):
    work, art = folder / m, folder / "game" / "art"
    shutil.copyfile(work / "siting.json", art / m / "siting.json")
    for kind in ("edge", "groves"):
        shutil.copyfile(work / f"{kind}.json", art / "shared" / kind / f"{m}.json")


def plan(folder, m):
    """돌은 사본의 siting.json에서 읽힌다. 앞선 맞춤이 새 나무에 먹히지 않게 그 표만 비운다."""
    art = folder / "game" / "art"
    (folder / m).mkdir(exist_ok=True)
    (art / "shared" / "groves" / f"{m}.json").write_text("[]\n")
    (art / m / "clearance.json").write_text('{"stones":[],"trees":[]}\n')
    godot(folder, HERE / "dense.gd", m, folder / m)


def grow(folder, m):
    work, art = folder / m, folder / "game" / "art" / m
    plan(folder, m)
    place(folder, m)
    light_field(folder, m, work)
    fit(work, bend(folder, m, survey(folder, m, "candidates")))
    prune(work, crossings(folder, m, "candidates"))
    # 부딪힘을 피해 기울인 나무가 새로 넘을 수 있다. 넘는 것이 없을 때까지 빼고 다시 잰다.
    for _ in range(4):
        counts = tally(work)
        place(folder, m)
        shutil.copyfile(work / "clearance.json", art / "clearance.json")
        line = settled(folder, m)
        crossed = crossings(folder, m, "final")
        if not crossed:
            break
        prune(work, crossed)
    else:
        raise RuntimeError(f"{m}: protected space is still crossed, see {work / 'final-sight.txt'}")
    light_field(folder, m, work)
    print("GROWN", m, line, counts, flush=True)


def publish(folder, m):
    art = folder / "game" / "art"
    for name in LEDGERS:
        shutil.copyfile(art / m / name, PROJECT / "art" / m / name)
    for kind in ("edge", "groves"):
        shutil.copyfile(art / "shared" / kind / f"{m}.json", PROJECT / "art" / "shared" / kind / f"{m}.json")
    print("PUBLISHED", m, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path, required=True, help="원본 밖의 작업 폴더. 다시 쓰면 바뀐 파일만 옮긴다")
    parser.add_argument("--plan", action="store_true", help="심기만 하고 맞춤, 검사, 굽기는 하지 않는다")
    parser.add_argument("--publish", action="store_true", help="검사를 통과한 맵의 여섯 파일을 원본에 넣는다")
    parser.add_argument("maps", choices=list(MAPS), nargs="+")
    args = parser.parse_args()
    folder = args.out.resolve()
    if folder.is_relative_to(PROJECT):
        parser.error("--out must be outside the project")
    if args.plan and args.publish:
        parser.error("--plan leaves the tables unchecked")
    (folder / "game").mkdir(parents=True, exist_ok=True)
    build.refresh(folder)
    if not args.plan:
        compiled(folder)
    for m in dict.fromkeys(args.maps):
        if args.plan:
            plan(folder, m)
            continue
        grow(folder, m)
        if args.publish:
            publish(folder, m)


if __name__ == "__main__":
    main()
