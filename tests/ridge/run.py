"""이 사본의 검사 도구를 작업 폴더 안에서 돌린다. 임시 파일과 엔진의 사용자 폴더가 밖으로 나가지 않게 한다.

작업 폴더는 이 사본과 나란한 work/<사본 이름>이다. 가상 화면의 소켓(/tmp/.X11-unix)만은 Xvfb가 정한 자리를 쓴다.

../river/tests/river/run.py에서 가져왔다.

python3 -B tests/ridge/run.py tests/rework/view.py --map a ...
"""
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT.parent / 'work' / ROOT.name


def env():
    out = dict(os.environ, TMPDIR=str(WORK / 'tmp'), HOME=str(WORK / 'home'), PYTHONDONTWRITEBYTECODE='1')
    for name in ('DATA', 'CACHE', 'CONFIG'):
        out[f'XDG_{name}_HOME'] = str(WORK / 'home' / name.lower())
    for name in ('tmp', 'home'):
        (WORK / name).mkdir(parents=True, exist_ok=True)
    return out


if __name__ == '__main__':
    raise SystemExit(subprocess.run([sys.executable, '-B', *sys.argv[1:]], cwd=ROOT, env=env()).returncode)
