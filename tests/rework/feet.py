"""replay.py의 기록으로 접지 지도를 만든다. 격자와 검증, 그림은 tests/reaudit/coverage의 것을 그대로 쓰고 새로 주행하지 않는다.

replay.py는 자리를 아끼려고 입력마다 복사한 실행본을 지운다. 검증기는 그 사본의 지문까지 맞대므로 같은 파일을 하드 링크로 되돌려 놓고 넘긴다.
지문이 하나라도 다르면 검증기가 멈춘다.

python3 -B tests/rework/feet.py --source COPY --survey docs/rework/space.json --replays DIR [DIR ...] --work NEW --out docs/rework
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
TOOL = ROOT / 'tests/reaudit/coverage'


def link(src, dst):
    dst.parent.mkdir(parents=True, exist_ok=True)
    try:
        os.link(src, dst)
    except OSError:
        shutil.copyfile(src, dst)


def rebuild(run, dest, source):
    """기록과 그때의 실행본을 한 폴더로 모은다."""
    for path in run.rglob('*'):
        if path.is_file():
            link(path, dest / path.relative_to(run))
    for name in json.loads((run / 'manifest.json').read_text())['sha256']:
        if name.startswith('project/'):
            link(source / name.removeprefix('project/'), dest / name)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, required=True)
    p.add_argument('--survey', type=Path, required=True)
    p.add_argument('--replays', type=Path, nargs='+', required=True)
    p.add_argument('--work', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    source, survey, work = a.source.resolve(), a.survey.resolve(), a.work.resolve()
    work.mkdir(parents=True)
    count = 0
    for root in a.replays:
        done = {row['name'].replace('/', '-') for row in json.loads((root / 'summary.json').read_text()) if row['exit'] == 0}
        for run in sorted(root.glob('*/20*')):
            if run.parent.name in done:
                rebuild(run, work / 'runs' / run.parent.name / run.name, source)
                count += 1
    print('기록', count, flush=True)
    base = [sys.executable, '-B']
    common = ['--source', str(source), '--survey', str(survey)]
    subprocess.run([*base, str(TOOL / 'grid.py'), *common, '--out', str(work / 'bins')], check=True)
    subprocess.run([*base, str(TOOL / 'overlay.py'), *common, '--grid', str(work / 'bins'), '--out', str(work / 'cover'), str(work / 'runs')], check=True)
    a.out.mkdir(parents=True, exist_ok=True)
    for name in ('coverage.json', 'coverage.png'):
        shutil.copyfile(work / 'cover' / name, a.out / name)
    shutil.rmtree(work / 'runs')


if __name__ == '__main__':
    main()
