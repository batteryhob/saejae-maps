"""Check authored lines of sight, leaving the player's save and project alone."""

import os
from pathlib import Path
import subprocess
import tempfile

from check import freeze


def main():
    here = Path(__file__).resolve().parent
    dest = Path(tempfile.mkdtemp(prefix='saejae-sight-'))
    print(dest, flush=True)
    game = freeze(here.parent, dest)
    errors = 0
    for field in 'abc':
        home = dest / field
        home.mkdir()
        env = dict(os.environ, HOME=str(home), QA_MAP=field, QA_OUT=str(dest),
                   XDG_CACHE_HOME=str(home / 'cache'), XDG_DATA_HOME=str(home / 'data'),
                   XDG_CONFIG_HOME=str(home / 'config'))
        result = subprocess.run(['godot', '--path', str(game), '--headless', '--fixed-fps', '60',
                                 '--script', str(here / 'sight.gd')], env=env, timeout=300,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        (home / 'engine.log').write_text(result.stdout)
        checks = [line for line in result.stdout.splitlines() if line.startswith('SIGHT total=')]
        passed = bool(checks) and result.returncode == 0 and 'ERROR:' not in result.stdout
        print(field, 'PASS' if passed else 'FAIL', *checks, flush=True)
        errors += int(not passed)
    return int(errors > 0)


if __name__ == '__main__':
    raise SystemExit(main())
