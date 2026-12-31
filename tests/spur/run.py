"""이 사본의 검사를 작업 폴더 안에서만 돌린다. 임시 파일, 엔진의 사용자 폴더, 화면 잠금이 모두 work/<사본 이름> 아래에 남는다.

river/이름.py는 물길 사본의 측정 도구다. 합친 저장소면 tests/river에서, 그 전에는 나란한 ../river/tests/river에서 읽기만 한다.
그 도구가 함께 쓰는 tests/rework의 모듈은 이 사본의 것을 먼저 올려 두므로 다른 사본의 코드가 섞이지 않는다.

python3 -B tests/spur/run.py tests/rework/quick.py --out ../work/spur/now --maps e f
python3 -B tests/spur/run.py river/water.py ends --out ../work/spur/now --map f
"""
import importlib
import os
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT.parent / 'work' / ROOT.name
REWORK = ROOT / 'tests/rework'
RIVER = next((p for p in (ROOT / 'tests/river', ROOT.parent / 'river/tests/river') if p.is_dir()), None)
SHARED = ('quick', 'peek', 'view', 'replay', 'build')  # 물길 도구가 tests/rework에서 가져다 쓰는 모듈


def settle():
    """엔진과 파이썬이 쓰는 자리를 작업 폴더로 돌린다."""
    for name in ('tmp', 'home'):
        (WORK / name).mkdir(parents=True, exist_ok=True)
    os.environ.update(TMPDIR=str(WORK / 'tmp'), HOME=str(WORK / 'home'), PYTHONDONTWRITEBYTECODE='1')
    for name in ('DATA', 'CACHE', 'CONFIG', 'STATE'):
        os.environ[f'XDG_{name}_HOME'] = str(WORK / 'home' / name.lower())


def river(name=None):
    """물길 도구를 찾는다. 이름을 주면 그 모듈을 올려 준다."""
    if RIVER is None:
        raise SystemExit('물길 도구가 없다. tests/river나 ../river/tests/river가 있어야 한다')
    sys.path[:0] = [str(RIVER), str(REWORK)]
    for key in SHARED:
        if key not in sys.modules:
            spot = importlib.util.spec_from_file_location(key, REWORK / f'{key}.py')
            sys.modules[key] = module = importlib.util.module_from_spec(spot)
            spot.loader.exec_module(module)
    return importlib.import_module(name) if name else RIVER


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    settle()
    text, *rest = sys.argv[1:]
    script = river() / text.partition('/')[2] if text.startswith('river/') else Path(text).resolve()
    if not script.is_file():
        raise SystemExit(f'없는 도구다: {text}')
    os.chdir(ROOT)
    sys.argv = [str(script), *rest]
    sys.path.insert(0, str(script.parent))
    runpy.run_path(str(script), run_name='__main__')


if __name__ == '__main__':
    main()
