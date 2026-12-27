"""저장소에 넣을 파일만 빈 폴더로 옮기고, 빈 프로필에서 새로 임포트한 뒤 첫 화면부터 들어가 본다. 절차는 tests/README.md의 '빈 프로필에서 새로 시작'이다.

python3 -B tests/rework/clean.py [--source .]
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, default=ROOT)
    source = p.parse_args().source.resolve()
    names = subprocess.run(['git', 'ls-files', '-co', '--exclude-standard', '-z'], cwd=source, check=True, text=True,
                           stdout=subprocess.PIPE).stdout.split('\0')
    bad = 0
    with tempfile.TemporaryDirectory() as room:
        game = Path(room) / 'game'
        count = 0
        for name in filter(None, names):
            if (source / name).is_file():
                (game / name).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(source / name, game / name)
                count += 1
        assert not (game / '.godot').exists()
        print(count, 'files copied')
        first = str(game / 'tests/first_launch.gd')
        # 이름, 저장 폴더, 인자. 임포트가 끝난 뒤 스테이지마다 새 프로필로 연다
        steps = [('editor import', 'import', ['--editor', '--import']),
                 ('title', 'title', ['--fixed-fps', '60', '--quit-after', '140']),
                 ('stage 1 from the title', 'one', ['--fixed-fps', '60', '--script', first]),
                 ('stage 2 from the title', 'two', ['--fixed-fps', '60', '--script', first, '--', 'd/start', '--stage=2'])]
        for title, profile, extra in steps:
            home = Path(room) / profile
            home.mkdir()
            env = dict(os.environ, HOME=str(home), TMPDIR=str(home), **{f'XDG_{k}_HOME': str(home / k) for k in ('CACHE', 'CONFIG', 'DATA')})
            run = subprocess.run(['godot', '--headless', '--path', str(game), *extra], env=env, text=True, timeout=900,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            errors = [line for line in run.stdout.splitlines() if 'ERROR' in line or line.startswith('E ')]
            passed = [line for line in run.stdout.splitlines() if 'FIRST_LAUNCH' in line]
            ok = run.returncode == 0 and not errors and (bool(passed) or 'stage' not in title)
            bad += not ok
            print('PASS' if ok else 'FAIL', title, 'exit', run.returncode, *passed, *errors[:5])
    raise SystemExit(bad)


if __name__ == '__main__':
    main()
