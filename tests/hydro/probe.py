"""게임이 연 맵의 실제 지면을 점마다 묻는다(probe.gd). 원본은 읽기만 하고 사본에서 연다."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
from quick import clone  # noqa: E402


def godot(source, script, name, job, key, timeout=1800):
    """source를 옮긴 사본에서 script를 돌리고, 스크립트가 남긴 <job>.out의 줄들을 돌려준다."""
    with tempfile.TemporaryDirectory(prefix='hydro-') as folder:
        root = Path(folder)
        clone(source, root / 'game')
        path = root / 'job.json'
        path.write_text(json.dumps(job))
        env = dict(os.environ, HOME=str(root / 'home'), XDG_DATA_HOME=str(root / 'home/data'), XDG_CACHE_HOME=str(root / 'home/cache'),
                   XDG_CONFIG_HOME=str(root / 'home/config'), **{name: str(path)})
        (root / 'home').mkdir()
        done = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(root / 'game'), '--script', str(script), '--',
                               '--stage=' + ('1' if key in 'abc' else '2')], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        if done.returncode or f'{name}_DONE' not in done.stdout or 'ERROR' in done.stdout:
            raise SystemExit(done.stdout[-4000:])
        return [json.loads(line) for line in Path(str(path) + '.out').read_text().splitlines()], done.stdout


def ask(source, key, points):
    """점마다 [h, 레이 y, 법선 x, y, z, 바닥 id, 위를 가린 조각들]"""
    return godot(Path(source).resolve(), HERE / 'probe.gd', 'PROBE', dict(map=key, points=[[float(x), float(z)] for x, z in points]), key)[0]
