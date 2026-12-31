#!/usr/bin/env python3
"""Build a fresh isolated review project, or replay the discrete assignment from recorded candidates."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import time

from young import drop_young
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / ".agents/skills/saejae-level-review/scripts"))
from runtime_files import copy_game

TOOLS = Path(__file__).resolve().parent
MAPS = 'abcdef'
PLANS = Path('game/art/shared/groves')
PYTHON = Path(sys.executable).absolute()


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(*cmd, cwd='.', output=None, stdin=None, timeout=None):
    """Preserve diagnostics and don't commit a stage if its process fails."""
    print('  ', ' '.join(map(str, cmd)), flush=True)
    src = Path(stdin).open('rb') if stdin else None
    target = Path(output).open('wb') if output else None
    try:
        sp.run(cmd, check=True, cwd=cwd, stdin=src, stdout=target, timeout=timeout)
    finally:
        if target:
            target.close()
        if src:
            src.close()


def godot(script, *args, log):
    command = [GODOT, '--headless', '--path', Path('game').resolve()]
    if script is None:
        command += ['--import']
    else:
        command += ['--fixed-fps', '60', '--script', TOOLS/script, '--', *args]
    print('  Godot', script or 'import', *args, flush=True)
    with log.open('wb') as stream:
        result = sp.run(command, stdout=stream, stderr=sp.STDOUT, timeout=TIMEOUT)
    text = log.read_text(errors='replace')
    if result.returncode or 'ERROR:' in text:
        print(text[-4000:], file=sys.stderr)
        raise RuntimeError(f'Godot failed, see {log}')
    return text


def prepare(source):
    print('Copying source project into an isolated directory', flush=True)
    copy_game(source, Path("game"))
    PLANS.mkdir(parents=True, exist_ok=True)
    for m in MAPS:
        (PLANS/f'{m}.json').write_text('[]\n')
        print(f'  [{m}] Scaled-down trees left out of edge.young:', drop_young(Path('game'), m), flush=True)
    godot(None, log=Path('import.log'))
    dimensions = godot('dimensions.gd', log=Path('dims.log'))
    if 'pine0 [' not in dimensions:
        raise RuntimeError('Missing tree dimensions in dims.log')
    godot('runtime/roots.gd', Path('runtime/roots.json').resolve(), log=Path('runtime/roots.log'))
    run(PYTHON, TOOLS/'fit/setup.py')
    flags = ['-std=c++17', '-O3', '-ffp-contract=off']
    run(CXX, *flags, '-I', 'fit', '-I', TOOLS/'solver', TOOLS/'fit/check.cpp', '-o', 'fit/check')
    run(CXX, *flags, TOOLS/'solver/solve.cpp', '-o', 'fit/verify')


def baseline(m):
    print(f'[{m}] Collecting unshifted poses and terrain', flush=True)
    path = Path('baseline')/m
    log = godot('runtime/survey.gd', m, path.with_suffix('.bin').resolve(), log=path.with_suffix('.log'))
    if f'CLEARANCE {m} ' not in log:
        raise RuntimeError(f'No baseline for {m}')
    run('./fit/check', m, '--list', output=f'fit/{m}.csv')
    grid = Path('land')/m
    log = godot('land/bake.gd', m, grid.resolve(), log=grid.with_suffix('.log'))
    if f'END {m} ' not in log:
        raise RuntimeError(f'No land grid for {m}')
    run(PYTHON, TOOLS/'land/npz.py', m, cwd='land')


def approve(m, second=False):
    candidates = Path('crowded' if second else 'candidates')
    masks = Path('crowded' if second else 'land')
    proposed = candidates/f'{m}.txt'
    snapshot = masks/f'{m}.snapshot'
    shutil.copyfile(proposed, snapshot)
    text = godot('land/check_rows.gd', m, snapshot.resolve(), (masks/f'{m}.allow').resolve(),
                 (masks/f'{m}.denied').resolve(), log=masks/f'{m}.filter.log')
    if f'VALIDATED {m} ' not in text or sha(snapshot)!=sha(proposed):
        raise RuntimeError(f'Land check incomplete for {m}')
    run('./fit/check', m, stdin=candidates/f'{m}.test', output=candidates/f'{m}.fit')


def replay_inputs(source):
    files = ['dims.log']
    for m in MAPS:
        files += [f'fit/{m}.csv', f'land/{m}.npz', f'land/{m}.allow',
                  f'candidates/{m}.rank', f'candidates/{m}.fit']
    files += ['crowded/d.rank', 'crowded/d.fit', 'crowded/d.allow']
    for name in files:
        shutil.copyfile(source/name, name)
    PLANS.mkdir(parents=True)


def plan(replay):
    for m in MAPS:
        if not replay:
            baseline(m)
            run(PYTHON, TOOLS/'groves.py', m)
            approve(m)
        run(PYTHON, TOOLS/'select_groves.py', m, '--write')
    # Never use the final D overlay for the first pass.
    shutil.copyfile(PLANS/'d.json', 'crowded/first.json')
    shutil.copyfile('candidates/d.metrics', 'crowded/first.metrics')
    if not replay:
        run(PYTHON, TOOLS/'crowded.py', 'd')
        approve('d', second=True)
    run(PYTHON, TOOLS/'crowded.py', 'd', '--select')
    shutil.copyfile('crowded/second.json', PLANS/'d.json')
    shutil.copyfile('crowded/second.metrics', 'candidates/d.metrics')
    run(PYTHON, TOOLS/'fit/spacing.py', cwd='fit', output='final/spacing.log')
    print(Path('final/spacing.log').read_text(), flush=True)


def compare(expected):
    failures = []
    hashes = {}
    for m in MAPS:
        output = PLANS/f'{m}.json'
        reference = expected/f'{m}.json'
        same = output.read_bytes() == reference.read_bytes()
        hashes[m] = {'sha256': sha(output), 'moves': len(json.loads(output.read_text())),
                     'reference_sha256': sha(reference), 'identical': same}
        if not same:
            failures.append(m)
    Path('final/comparison.json').write_text(json.dumps(hashes, indent=2)+'\n')
    if failures:
        raise RuntimeError('Different plan files: '+', '.join(failures))
    print('IDENTICAL plans', *MAPS, flush=True)


def bake(m):
    root = Path('runtime')
    work = root/f'build-{m}'
    work.mkdir()
    dest = root/f'{m}.bin'
    contact = work/'contact.res'
    wash = work/'wash.res'
    logs = godot('runtime/survey.gd', m, dest.resolve(), contact.resolve(), log=root/f'{m}.log')
    for prefix in ['RELOCATED ', f'ADULT_CONTACT {m} ', f'CLEARANCE {m} ', f'CONTACT {m} ']:
        if prefix not in logs:
            raise RuntimeError(f'Missing {prefix} in runtime/{m}.log')
    run(PYTHON, TOOLS/'runtime/bake.py', m, work, output=work/'dimensions')
    width,height = (work/'dimensions').read_text().split()
    args = ['no-mips'] if m=='d' else []
    godot('runtime/wash.gd', (work/'pixels.rgba').resolve(), width, height, wash.resolve(),
          *args, log=work/'wash.log')
    art = Path('game/art')/m
    where = art/'site' if m=='d' else art
    contact.replace(art/'contact.res')
    wash.replace(where/'wash.res')
    (root/f'{m}.done').touch()
    report = Path('final')/f'{m}.report'
    run('./fit/verify', dest, output=report)
    lines = report.read_text().splitlines()
    if len(lines)!=1 or not lines[0].startswith('COUNT '):
        raise RuntimeError(f'Clearance failed for {m}, see {report}')
    report.with_suffix('.sha256').write_text(sha(dest)+'\n')
    report.with_suffix('.done').write_text('0\n')
    print(f'[{m}]',lines[0],flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('--game', type=Path, help='Godot project containing project.godot')
    source.add_argument('--replay', type=Path, help='prior output directory with recorded candidate checks')
    parser.add_argument('--out', type=Path, required=True, help='new output directory')
    parser.add_argument('--compare', action='store_true', help='require byte-identical plans to those in --game')
    parser.add_argument('--godot', default=os.environ.get('GODOT', 'godot'), help='Godot executable')
    parser.add_argument('--timeout', type=int, default=1800, help='timeout per Godot invocation, seconds')
    args = parser.parse_args()
    src = (args.game or args.replay).resolve(strict=True)
    out = args.out.resolve()
    if args.game and out.is_relative_to(src):
        parser.error('Choose an output path outside the input project')
    global GODOT, CXX, TIMEOUT
    if args.game:
        if not (src/'project.godot').is_file():
            parser.error('--game must contain project.godot')
        GODOT = shutil.which(args.godot)
        CXX = shutil.which(os.environ.get('CXX', 'g++'))
        if not GODOT or not CXX:
            parser.error('Godot and a C++17 compiler are required')
        GODOT, CXX, TIMEOUT = Path(GODOT).resolve(), Path(CXX).absolute(), args.timeout
    if not __debug__:
        parser.error('Do not disable assertions (-O)')
    out.mkdir(parents=True, exist_ok=False)
    os.chdir(out)
    print('Run directory:',out,flush=True)
    for name in ['baseline','land','fit','candidates','crowded','runtime','final','home']:
        Path(name).mkdir()
    shutil.copyfile(TOOLS/'route.json','route.json')
    for key in ['XDG_CONFIG_HOME','XDG_CACHE_HOME','XDG_DATA_HOME','XDG_STATE_HOME','PYTHONOPTIMIZE']:
        os.environ.pop(key,None)
    os.environ.update(HOME=str(out/'home'),OPENBLAS_NUM_THREADS='1',OMP_NUM_THREADS='1',
                      MKL_NUM_THREADS='1',PYTHONDONTWRITEBYTECODE='1',GODOT_SILENCE_ROOT_WARNING='1')
    started = time.monotonic()
    if args.replay:
        replay_inputs(src)
    else:
        prepare(src)
    plan(bool(args.replay))
    if args.replay or args.compare:
        compare(src/PLANS if args.replay else src/'art/shared/groves')
    if args.game:
        for m in MAPS:
            bake(m)
        run(PYTHON, TOOLS/'runtime/match.py', *MAPS, output='final/match.log')
        run(PYTHON, TOOLS/'fit/summary.py', cwd='fit')
    Path('final/SUCCESS').write_text('replay\n' if args.replay else 'generation\n')
    print(f'Finished in {time.monotonic()-started:.1f} seconds',flush=True)


if __name__ == '__main__':
    main()
