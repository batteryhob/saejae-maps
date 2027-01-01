"""먼저 있던 나무 아홉 수종의 수형 0~2를 세 거리로 짓고, 시키면 프로젝트에 구워 검사까지 한다.

python3 -B tools/woodland/trees/build.py --out /tmp/trees [수종 …]                 짓고 검사한다
python3 -B tools/woodland/trees/build.py --out /tmp/trees --into ../사본 [수종 …]   검사한 뒤 사본의 art에 굽는다
걸린 곳이 있으면 1로 끝나고, 그때는 굽지 않는다.
"""
import argparse
import os
import struct
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

os.environ.setdefault('OPENBLAS_NUM_THREADS', '1')  # 작은 행렬뿐이라 나무마다 한 가닥이 빠르다
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import birch, check, flare, mountain, woodland  # noqa: E402

SPECIES = {kind: family for family in (woodland, mountain, birch) for kind in family.KINDS}


def make(job):
    """한 수형의 세 거리. 밑동은 세 거리가 같은 식에서 나오므로 함께 짓는다."""
    kind, form, out = job
    trees = [SPECIES[kind].Tree(kind, form, lod) for lod in range(3)]
    woods, _ = flare.spread(f'{kind}_{form}', [(tree.wood.points, tree.wood.order) for tree in trees], trees[0].spurs)
    for lod, (tree, (points, order)) in enumerate(zip(trees, woods)):
        tree.wood.points, tree.wood.order = points, order.ravel()
        with open(out / f'{kind}_{lod}_{form}.bin', 'wb') as file:
            file.write(struct.pack('<I', len(tree.surfaces)))
            for material, surface in tree.surfaces:
                surface.write(file, material)


def godot(project, script, *args):
    run = subprocess.run(['godot', '--headless', '--path', str(project), '--script', str(script), '--', *map(str, args)],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if run.returncode or 'ERROR:' in run.stdout:
        sys.exit(run.stdout + f'{script.name} 실패')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('kinds', nargs='*', help=' '.join(SPECIES))
    parser.add_argument('--out', type=Path, required=True, help='굽기 전의 그물을 둘 새 폴더. 저장소 밖에 둔다')
    parser.add_argument('--into', type=Path, help='여기 프로젝트의 art에 굽는다')
    args = parser.parse_args()
    kinds = args.kinds or list(SPECIES)
    if set(kinds) - set(SPECIES):
        parser.error('모르는 수종 ' + ' '.join(set(kinds) - set(SPECIES)))
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error(f'{out}이 비어 있지 않다')
    jobs = [(kind, form, out) for kind in kinds for form in range(3)]
    with ProcessPoolExecutor() as pool:  # 일하던 프로세스가 죽으면 기다리지 않고 오류로 멈춘다
        list(pool.map(make, jobs))
    if len(list(out.glob('*.bin'))) != 3 * len(jobs):
        sys.exit('짓지 못한 그물이 있다')
    print(f'{3 * len(jobs)}개를 지었다')
    if check.report(out) != 0:  # 걸린 곳이 있거나 잰 것이 없다
        return 1
    if not args.into:
        return 0
    godot(args.into, HERE / 'mesh.gd', 'pack', out)
    print('사본에 구웠다')
    return 0


if __name__ == '__main__':
    sys.exit(main())
