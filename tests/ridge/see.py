"""맵 데이터에 적은 시선 계약(beats의 see와 hide)을 아무 사본에나 돌려 어긋난 줄만 뽑는다.

판정은 tests/sight.gd 그대로다. tests/sight.py는 이 저장소만 재므로, 고르는 중인 사본과 기준 사본을 같은 자로 재려고 따로 두었다.
눈높이 1.6 m에서 표적까지 실제 충돌체로 쏜 시선이고, 게임 카메라의 화면이 아니다.

python3 -B tests/ridge/run.py tests/ridge/see.py --source 전=GAME --source 후=. --maps a b c --out DIR
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

TESTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TESTS))
from check import freeze  # noqa: E402


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--source', action='append', metavar='이름=폴더', help='기본은 이 사본')
    p.add_argument('--maps', nargs='+', default=['a', 'b', 'c'])
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--log', action='store_true', help='시선마다의 줄을 out에 남긴다')
    a = p.parse_args()
    out, bad = a.out.resolve(), 0
    for text in a.source or ['후=' + str(TESTS.parent)]:
        name, _, source = text.partition('=')
        root = out / name
        if root.exists():
            shutil.rmtree(root)
        root.mkdir(parents=True)
        game = freeze(Path(source).resolve(), root)
        for field in a.maps:
            home = root / field
            home.mkdir()
            env = dict(os.environ, HOME=str(home), QA_MAP=field, QA_OUT=str(root), XDG_CACHE_HOME=str(home / 'cache'),
                       XDG_DATA_HOME=str(home / 'data'), XDG_CONFIG_HOME=str(home / 'config'))
            done = subprocess.run(['godot', '--path', str(game), '--headless', '--fixed-fps', '60', '--script', str(TESTS / 'sight.gd')],
                                  env=env, timeout=600, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            lines = done.stdout.splitlines()
            total = [line for line in lines if line.startswith('SIGHT total=')]
            ok = bool(total) and not done.returncode and 'ERROR' not in done.stdout
            bad += not ok
            print(name, field, 'PASS' if ok else 'FAIL', *total, flush=True)
            for line in lines:
                if 'ERROR' in line:
                    print('   ', line[:300])
            book = root / f'{field}-sight.json'
            for row in json.loads(book.read_text())['records'] if book.is_file() else []:
                if not row['matched']:
                    hit = row['contract']
                    print(f"    {row['beat']} {row['target']} 적은 뜻 {row['desired']}, 막는 것 {hit.get('collider', '없음') or '땅'}, 표적까지 남은 거리 {hit['gap']:.1f} m")
            if a.log:
                (root / f'{field}.log').write_text(done.stdout)
            shutil.rmtree(home)
        shutil.rmtree(game)
    raise SystemExit(1 if bad else 0)


if __name__ == '__main__':
    main()
