"""물길 도구의 정북 평면, 단면, 종단, 사선도를 E와 F에 쓴다. 그리는 규칙은 cut.py와 relief.py 그대로다.

그 도구는 고도를 출발점에서 잰다. E와 F에는 출발점이 없으므로 맵 데이터의 y를 그대로 적는다.
게임 화면의 '출발점 기준'은 여기에 312 m를 더한 값이다(F. 한 스테이지를 이어 잰 값).

python3 -B tests/spur/run.py tests/spur/draw.py cut --spec tests/spur/cuts/f-gorge.json --survey 전=../work/spur/s0 --survey 후=../work/spur/now --out OUT.png
python3 -B tests/spur/run.py tests/spur/draw.py relief --spec tests/spur/cuts/f-relief.json --survey ../work/spur/now --run main=REPLAY --png OUT.png
"""
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run as shell  # noqa: E402


def survey(key):
    return json.loads((Path(sys.argv[sys.argv.index('--survey') + 1]) / f'{key}.json').read_text())


def main():
    shell.settle()
    if len(sys.argv) < 2 or sys.argv[1] not in ('plan', 'cut', 'long', 'relief'):
        raise SystemExit(__doc__)
    cut = shell.river('cut')
    cut.start_y = lambda site: 0.0
    if sys.argv[1] != 'relief':
        return cut.main()
    relief = shell.river('relief')
    relief.start_y = cut.start_y
    del sys.argv[1]
    spec = json.loads(Path(sys.argv[sys.argv.index('--spec') + 1]).read_text())
    if spec.get('dry') or not any(row.get('kind') == 'stream' for row in survey(spec['map'])['floors'].values()):  # 물길이 없는 맵과 칸의 범례에서 물을 뺀다
        relief.legend = lambda pen, x, y, items: cut.legend(pen, x, y, [v for v in items if v[0] != 'fill'])
    relief.main()


if __name__ == '__main__':
    main()
