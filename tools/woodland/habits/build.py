"""나무 수형을 지어 살피고, 시키면 프로젝트에 굽는다. 짓는 법은 README.md에 있다.

python3 -B tools/woodland/habits/build.py --out /tmp/habits                     전부 짓고 살피기만 한다
python3 -B tools/woodland/habits/build.py --out /tmp/habits --into . gold_3      한 수형을 굽고 원경의 뿌리까지 단다
"""
import argparse
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import check  # noqa: E402
from forms import FORMS  # noqa: E402


def godot(project, script, *args):
    run = subprocess.run(["godot", "--headless", "--path", str(project), "--script", str(script), "--", *map(str, args)],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(run.stdout.strip())
    if run.returncode or "ERROR:" in run.stdout:
        sys.exit("%s 실패" % script.name)


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("names", nargs="*", help="수형 이름. 비우면 전부다")
    p.add_argument("--out", type=Path, required=True, help="굽기 전의 그물을 둘 폴더. 저장소 밖에 둔다")
    p.add_argument("--into", type=Path, help="여기 프로젝트의 art에 굽는다")
    args = p.parse_args()
    known = ["%s_%d" % k for k in FORMS]
    names = args.names or known
    if set(names) - set(known):
        p.error("모르는 수형 " + " ".join(set(names) - set(known)))
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / ".gdignore").touch()
    faults = []
    for (kind, form), build in FORMS.items():
        if "%s_%d" % (kind, form) not in names:
            continue
        skins = check.study(kind, form, build, lambda where, what: faults.append("%s %s" % (where, what)))
        for lod, skin in enumerate(skins):
            skin.write(args.out / ("%s_%d_%d.bin" % (kind, lod, form)))
        print("%-9s%d 삼각형" % (kind, form), " ".join("%d+%d" % skin.triangles() for skin in skins))
    print("\n".join(sorted(set(faults)) + ["어긋난 곳 %d" % len(faults)]), flush=True)
    if faults:
        return 1
    # 뿌리의 목과 그물 검사는 모든 수형이 함께 쓰는 도구에 맡긴다. 그쪽의 check.py가 여기 것과 이름이 같아 따로 부른다
    for tool in "necks.py", "check.py":
        if subprocess.run([sys.executable, "-B", HERE.parent / "trees" / tool, args.out, *names]).returncode:
            return 1
    if args.into:
        godot(args.into, HERE / "pack.gd", args.out.resolve(), *names)
        godot(args.into, HERE.parent / "far_roots.gd", *names)
    return 0


if __name__ == "__main__":
    sys.exit(main())
