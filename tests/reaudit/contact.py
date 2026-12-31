"""Reproduce the two S1 short losses of ground contact. Instrument a temporary test driver."""
from contextlib import redirect_stdout
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / '.agents/skills/saejae-level-review/scripts'))
from runtime_files import copy_game


def main():
    report = {}
    base = (ROOT / 'tests/network.gd').read_text()
    assert base.count('for k in 6:\n') >= 1 and base.count('air += 1') == 1
    with tempfile.TemporaryDirectory() as name:
        work = Path(name)
        game = work / 'game'
        copy_game(ROOT, game)
        with redirect_stdout(sys.stderr):  # Keep stdout a single JSON document.
            runpy.run_path(str(ROOT / 'tests/spring/qa-travel/play.py'))['import_copy'](game)
        for key, mode, segment in [('a','floor','a_f16'), ('c','joins','c_f21~c_f18')]:
            report[key] = {}
            for wait in (6, 30):
                script = work / 'test.gd'
                text = base.replace('for k in 6:\n', f'for k in {wait}:\n', 1)
                text = text.replace('air += 1', '''air += 1
				print("PROBE ", JSON.stringify([direction, n, str(a.global_position)]))''')
                script.write_text(text)
                profile = work / (key+str(wait))
                profile.mkdir()
                out = profile / 'rows.jsonl'
                env = dict(os.environ, HOME=str(profile), FIELD=key, MODE=mode, ONLY=segment,
                           XDG_CONFIG_HOME=str(profile/'config'), XDG_CACHE_HOME=str(profile/'cache'),
                           XDG_DATA_HOME=str(profile/'data'), CARRY='yes', REPORT=str(out))
                proc = subprocess.run(['godot','--headless','--fixed-fps','60','--path',str(game),
                                       '--script',str(script)], env=env, capture_output=True,
                                      text=True, timeout=300, check=True)
                rows = [json.loads(line) for line in out.read_text().splitlines()]
                air = [json.loads(l[6:]) for l in proc.stdout.splitlines() if l.startswith("PROBE ")]
                if ('ERROR:' in proc.stdout+proc.stderr or len(rows) != 2 or
                        not all(row['id'] == segment and row['ok'] and not row['lost'] for row in rows)
                        or sum(row['air'] for row in rows) != len(air)):
                    raise RuntimeError(f"Probe failure {key} {wait}")
                report[key][wait] = dict(segment=segment, rows=rows, airborne=air)
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
