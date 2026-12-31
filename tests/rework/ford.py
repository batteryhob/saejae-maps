"""D의 두 여울을 같은 진행선(z 97, -14)에서 찍는다. tests/reaudit/cameras/README.md의 절차대로 그 도구의 사본에 lines.patch를 입혀 돌린다.

python3 -B tests/rework/display.py tests/rework/ford.py OUT --source COPY --tests tests --fixed --crowns [--before REF]
"""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

KIT = Path(__file__).resolve().parent.parent / 'reaudit/cameras'

if len(sys.argv) < 2 or sys.argv[1].startswith('-'):
    raise SystemExit(__doc__)
out, extra = str(Path(sys.argv[1]).resolve()), sys.argv[2:]
with tempfile.TemporaryDirectory() as room:
    kit = Path(room) / 'lines'
    shutil.copytree(KIT, kit, ignore=shutil.ignore_patterns('__pycache__'))
    subprocess.run(['patch', '-s', '-d', str(kit), '-p0', '-i', str(KIT / 'lines.patch')], check=True)
    for name, args in (('run.py', ['--out', out, '--fields', 'd', *extra]), ('verify.py', ['--out', out, '--fields', 'd']),
                       ('branches.py', ['--out', out, '--fields', 'd'])):
        subprocess.run([sys.executable, '-B', str(kit / name), *args], check=True)
