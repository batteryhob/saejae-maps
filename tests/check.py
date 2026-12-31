"""Run Godot field checks in a fresh copy. Only QA output is written to the temp folder."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from play import game_tools

TESTS = Path(__file__).resolve().parent
CASES = {
    'schema': ('all',),
    'terrain': ('a', 'b', 'c'),
    'cap': ('a', 'b', 'c'),
}


def freeze(source, root, *, load_scenes=True):
    game = root / 'game'
    copy_project, import_copy = game_tools()
    copy_project(source, game)
    for name in CASES:
        path = TESTS / (name + '_spec.gd')
        shutil.copyfile(path, root / path.name)
    files = {str(f.relative_to(root)): hashlib.sha256(f.read_bytes()).hexdigest()
             for f in sorted(root.rglob('*')) if f.is_file()}
    info = {'godot': subprocess.check_output(['godot', '--version'], text=True).strip(),
            'utc': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'files': files}
    (root / 'manifest.json').write_text(json.dumps(info, indent=2))
    if load_scenes:  # sight.py and ridge/see.py instantiate full maps.
        import_copy(game, hashes=files)
    return game


def run(root, game, suite, letter):
    name = suite + '-' + letter
    profile = root / name
    profile.mkdir()
    env = dict(os.environ, HOME=str(profile), QA_MAP=letter,
               XDG_CACHE_HOME=str(profile / 'cache'), XDG_CONFIG_HOME=str(profile / 'config'),
               XDG_DATA_HOME=str(profile / 'data'))
    args = ['godot', '--headless', '--fixed-fps', '60', '--path', str(game),
            '--script', str(root / (suite + '_spec.gd'))]
    dest = root / (name + '.log')
    try:
        with dest.open('w') as stream:
            code = subprocess.run(args, env=env, cwd=game, stdout=stream, stderr=subprocess.STDOUT,
                                  timeout=300).returncode
    except subprocess.TimeoutExpired:
        code = -1
    log = dest.read_text(errors='replace')
    checks = [line for line in log.splitlines() if line.startswith(suite.upper() + '_UNIT ')]
    ok = code == 0 and checks and 'ERROR:' not in log and 'SCRIPT ERROR' not in log
    print(name, 'PASS' if ok else 'FAIL', *checks, flush=True)
    return bool(ok)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=TESTS.parent)
    parser.add_argument('--check', choices=CASES)
    args = parser.parse_args()
    root = Path(tempfile.mkdtemp(prefix='saejae-checks-'))
    print(root, flush=True)
    game = freeze(args.source.resolve(), root, load_scenes=False)
    results = {name + '-' + letter: run(root, game, name, letter)
               for name, letters in CASES.items() if not args.check or args.check == name
               for letter in letters}
    (root / 'results.json').write_text(json.dumps(results, indent=2))
    return int(not all(results.values()))


if __name__ == '__main__':
    sys.exit(main())
