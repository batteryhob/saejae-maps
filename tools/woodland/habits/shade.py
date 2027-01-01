"""나무의 수형이나 자리가 바뀐 데만 접지 음영(contact.res)과 수관 채색(wash.res)을 다시 굽는다.

python3 -B tools/woodland/habits/shade.py --before <고치기 전 판> --game <고친 판> --out <새 폴더> [맵들]

두 판은 가져오기를 마친 프로젝트의 사본이고 읽기만 한다. --before는 지금의 음영을 구운 판이다. 두 판의 숲을 게임에서 뽑아 같은 식으로 굽고,
둘이 다른 화소만 --before의 음영에 옮긴다. 물길과 건물 둘레처럼 나무와 무관한 데는 그대로 남는다. 결과는 --out/art 아래에 프로젝트와 같은 경로로 놓인다.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
WOODLAND = HERE.parent
RUNTIME = WOODLAND / "placement/runtime"


def godot(project, script, *args):
    run = subprocess.run(["godot", "--headless", "--path", str(project), "--fixed-fps", "60", "--script", str(script), "--", *map(str, args)],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if run.returncode or "ERROR:" in run.stdout:
        sys.exit("%s 실패\n%s" % (script.name, run.stdout))


def bake(project, m, work):
    """숲을 게임에서 뽑아 접지 음영을 굽고 채색을 그린다. J~O는 해질녘과 눈의 수관을 아는 표본기를 쓴다."""
    work.mkdir(parents=True)
    godot(project, (WOODLAND / "j_o" if m in "jklmno" else RUNTIME) / "survey.gd", m, work / "trees.bin", work / "contact.res")
    (work / "trees.bin").unlink()
    size = subprocess.run([sys.executable, "-B", RUNTIME / "bake.py", m, work], check=True, stdout=subprocess.PIPE, text=True).stdout
    w, h = map(int, size.split())
    return np.fromfile(work / "pixels.rgba", "u1").reshape(h, w, 4)


def read(path):
    size = np.fromfile(path, "<u4", 3)
    return size, np.fromfile(path, "u1", offset=12).reshape(size[1], size[0], -1)


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--before", type=Path, required=True)
    p.add_argument("--game", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("maps", nargs="?", default="abcdefghijklmno")
    args = p.parse_args()
    before, game, out = args.before.resolve(), args.game.resolve(), args.out.resolve()
    for m in args.maps:
        work = out / "work" / m
        drawn = [bake(before, m, work / "before"), bake(game, m, work / "game")]
        home = {"contact": "art/%s/contact.res" % m, "wash": "art/d/site/wash.res" if m == "d" else "art/%s/wash.res" % m}
        source = {"then": work / "before/contact.res", "now": work / "game/contact.res", "contact": "res://" + home["contact"], "wash": "res://" + home["wash"]}
        (work / "read.json").write_text(json.dumps([["read", str(path), str(work / name)] for name, path in source.items()]))
        godot(before, HERE / "shade.gd", work / "read.json")
        pair = {"contact": (read(work / "then")[1], read(work / "now")[1]), "wash": drawn}
        save = []
        for name, (then, now) in pair.items():
            size, old = read(work / name)
            new = np.where(then == now, old, now)
            (work / name).write_bytes(size.tobytes() + new.tobytes())
            (out / home[name]).parent.mkdir(parents=True, exist_ok=True)
            # D의 채색만 축소본 없이 쓴다
            save.append(["write", str(work / name), str(out / home[name]), name.capitalize(), (m, name) != ("d", "wash")])
            print(m.upper(), name, "바뀐 화소 %.2f%%" % (100 * (new != old).any(axis=2).mean()), flush=True)
        (work / "write.json").write_text(json.dumps(save))
        godot(before, HERE / "shade.gd", work / "write.json")


if __name__ == "__main__":
    main()
