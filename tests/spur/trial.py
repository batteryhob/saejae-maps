"""큰 수관과 암반을 세운 검사 사본을 저장소 밖에 만든다. 작업 중인 맵 데이터에는 아무것도 더하지 않는다.

세울 것은 trial/이름.json에 [{"id": "e_try_…", "kind": "pine|boulder", "size": [x, y, z], "at": [[x, y, z, yaw], …], "note": "…"}]로 적는다.
pine은 밑동에서 높이의 절반까지가 줄기이고 그 위가 수관이다. 게임과 같은 도형이라 줄기와 바위는 몸과 카메라를 막고 수관은 막지 않는다.

python3 -B tests/spur/run.py tests/spur/trial.py e-heavy --out ../work/spur/e-heavy
"""
import argparse
import json
from pathlib import Path
import shutil
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
from quick import clone  # noqa: E402

ROOT = HERE.parents[1]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('name')
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    out, key = a.out.resolve(), a.name.partition('-')[0]
    if out.is_relative_to(ROOT):
        raise SystemExit('사본은 저장소 밖에 둔다')
    if out.exists():
        shutil.rmtree(out)
    clone(ROOT, out, import_assets=False)
    rows = json.loads((HERE / 'trial' / f'{a.name}.json').read_text())
    text = ''.join('\t\t{"id": "%s", "kind": "%s", "size": Vector3(%g, %g, %g), "at": %s},\n' % (
        r['id'], r['kind'], *r['size'], json.dumps(r['at'])) for r in rows)
    file, mark = out / 'maps' / f'{key}_data.gd', '\t"solids": [\n'
    data = file.read_text()
    if data.count(mark) != 1:
        raise SystemExit(f'{file.name}에서 solids의 첫 줄을 찾지 못했다')
    file.write_text(data.replace(mark, mark + text))
    print(out, len(rows))


if __name__ == '__main__':
    main()
