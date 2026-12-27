"""가상 화면을 열고 그 안에서 기존 검사 도구를 돌린다. 도구와 인자는 손대지 않는다.

python3 -B tests/rework/display.py tests/reaudit/cameras/run.py --source . --out OUT
"""
import os
import subprocess
import sys

from view import Screen

with Screen() as name:
    env = dict(os.environ, DISPLAY=name, LIBGL_ALWAYS_SOFTWARE='1')
    env.setdefault('LP_NUM_THREADS', '1')
    env.pop('WAYLAND_DISPLAY', None)
    raise SystemExit(subprocess.run([sys.executable, '-B', *sys.argv[1:]], env=env).returncode)
