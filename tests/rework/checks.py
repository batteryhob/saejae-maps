"""기존 검사 도구를 얼린 사본 하나에 차례로 돌리고 종료 코드를 그대로 적는다. 도구, 기준, 인자는 손대지 않는다.

python3 -B tests/rework/checks.py --source COPY --out DIR --jobs 3 [--only 이름 …] [--record docs/rework/checks.json]
화면을 쓰는 검사는 한 번에 하나만 돌고, '혼자' 표시가 있는 검사는 다른 것이 다 끝난 뒤에 돈다. 실패해도 멈추지 않는다.
같은 폴더에 다시 돌리면 결과를 더해 적는다. COPY는 variant.py --tests로 만든다.
travel은 계획이 56개라 오래 걸린다. 중간에 끊기면 --only travel --keep으로 남은 계획만 이어 돌린다.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from threading import Lock
import time

ROOT = Path(__file__).resolve().parents[2]
PY = [sys.executable, '-B']
SCREEN = [*PY, 'tests/rework/display.py']
ITEM = [*SCREEN, 'tests/item_view.py', '--source', '{s}', '--tests', 'tests', '--out', '{o}']
SKILL = '.agents/skills/saejae-level-review/scripts'

# 이름, 무엇을 보나, 명령, 표시. {s}는 사본, {o}는 그 검사의 새 출력 폴더. '제자리'는 사본 안에서 돌린다는 뜻이다
CHECKS = [
    ('check', '1스테이지 구조·지면·벽 이음새와 잘못된 입력 93종', [*PY, 'tests/check.py', '--source', '{s}'], ''),
    ('sight-abc', '1스테이지 시선 계약', [*PY, 'tests/sight.py'], '제자리'),
    ('network-a', 'A의 모든 길과 이음매, 벽', [*PY, 'tests/network.py', '--source', '{s}', '--field', 'a'], ''),
    ('network-b', 'B의 모든 길과 이음매, 벽', [*PY, 'tests/network.py', '--source', '{s}', '--field', 'b'], ''),
    ('network-c', 'C의 모든 길과 이음매, 벽', [*PY, 'tests/network.py', '--source', '{s}', '--field', 'c'], ''),
    ('slope-b', 'B의 좁은 오르막 다섯 줄 왕복', [*PY, 'tests/network.py', '--source', '{s}', 'slope'], ''),
    ('ground-d', 'D의 모든 길과 이음매, 벽', [*PY, 'tests/spring/qa-ground/run.py', '--fields', 'd', '--part', 'ground', '--source', '{s}', '--out', '{o}'], ''),
    ('ground-e', 'E의 모든 길과 이음매, 벽', [*PY, 'tests/spring/qa-ground/run.py', '--fields', 'e', '--part', 'ground', '--source', '{s}', '--out', '{o}'], ''),
    ('ground-f', 'F의 모든 길과 이음매, 벽', [*PY, 'tests/spring/qa-ground/run.py', '--fields', 'f', '--part', 'ground', '--source', '{s}', '--out', '{o}'], ''),
    ('art-d', 'D 시선·수관·교체와 전투터', [*PY, 'tests/spring/qa-art/suite.py', '--field', 'd', '--part', 'all', '--source', '{s}', '--out', '{o}'], ''),
    ('art-e', 'E 시선·수관·교체와 전투터', [*PY, 'tests/spring/qa-art/suite.py', '--field', 'e', '--part', 'all', '--source', '{s}', '--out', '{o}'], ''),
    ('art-f', 'F 시선·수관·교체와 전투터', [*PY, 'tests/spring/qa-art/suite.py', '--field', 'f', '--part', 'all', '--source', '{s}', '--out', '{o}'], ''),
    ('fox', '1스테이지 여우와 안개, 지도', [*PY, 'tests/fox/check.py', '--project', '{s}'], ''),
    ('contract', '스테이지 경계와 저장', [*PY, 'tests/spring/qa-contract/run.py', '--source', '{s}'], ''),
    ('collision', '교체 조각의 충돌', [*PY, 'tests/collision/probe.py', '--project', '{s}'], ''),
    ('skin', '조각 교체 전후 바이트 대조', [*PY, 'tests/skin_check.py', '--source', '{s}'], ''),
    ('skin-adversarial', '규격 밖 조각을 넣은 바이트 대조', [*PY, 'tests/skin_check.py', '--source', '{s}', '--adversarial'], ''),
    ('cliff', '등반 접촉과 올려보기', [*PY, 'tests/cliff/run.py', '--source', '{s}', '--out', '{o}'], ''),
    ('gate-abc', '1스테이지 관문까지 다섯 입력', [*PY, 'tests/reaudit/first/check.py', '--out', '{o}'], '제자리'),
    ('gate-def', '2스테이지 관문까지 네 입력', [*PY, 'tests/reaudit/second/check.py', '--source', '{s}', '--out', '{o}'], ''),
    ('sightline-d', 'D의 물건 발견과 줍기', [*PY, 'tests/spring/qa-sightline/check.py', '--map', 'd', '--source', '{s}', '--out', '{o}'], ''),
    ('sightline-e', 'E의 물건 발견과 줍기', [*PY, 'tests/spring/qa-sightline/check.py', '--map', 'e', '--source', '{s}', '--out', '{o}'], ''),
    ('sightline-f', 'F의 물건 발견과 줍기', [*PY, 'tests/spring/qa-sightline/check.py', '--map', 'f', '--source', '{s}', '--out', '{o}'], ''),
    ('travel', '2스테이지 이동·저장·세 맵 관통', [*PY, 'tests/rework/travel.py', '--source', '{s}', '--out', '{o}'], ''),
    ('tail-pixels', '여우 꼬리의 화소', [*SCREEN, 'tests/tail_pixels.py', '{s}', '{o}', 'abc'], '화면'),
    ('item-b', 'B 곁길 보상의 화소', [*ITEM], '화면'),
    ('item-b-turns', '갈림에서 시점을 돌려 본 같은 보상의 화소', [*ITEM, '--turns'], '화면'),
    ('item-b-direct', '곧장 다가간 입력에서 같은 보상의 화소', [*ITEM, '--plan', 'tests/plans/direct-b.json'], '화면'),
    ('item-b-recovery', '줍기 전에 시점을 바꾼 같은 보상의 화소', [*ITEM, '--plan', 'tests/plans/reward-recovery-b.json', '--shots', 'reward', 'left', 'right', 'down'], '화면'),
    ('item-c-recovery', 'C 곁길 보상의 화소', [*ITEM, '--plan', 'tests/plans/reward-recovery-c.json', '--item', 'c_loot2', '--shots', 'top', 'reward', 'left', 'right', 'centre', 'near', 'lower'], '화면'),
    ('stage-tool', '승인 도구의 단위 시험', [*PY, f'{SKILL}/test_stage.py'], ''),
    ('stage-fixture', '승인 도구의 모의 시험', [*PY, f'{SKILL}/test_fixture.py'], ''),
    ('first-play', '후보의 지문으로 초행 관찰지를 만든다', [*PY, 'tests/first_play/test_observe.py', '--source', '.'], ''),
    ('clean-import', '저장소 파일만으로 새로 임포트하고 두 스테이지를 처음부터 연다', [*PY, 'tests/rework/clean.py'], ''),
    # 모닥불을 전제한 1스테이지 도구다. 2스테이지의 교체와 전투터는 art-d, art-e, art-f가 본다
    ('handoff', '1스테이지 조각 교체와 전투터', [*PY, 'tests/handoff/probe.py', '--source', '{s}', '--out', '{o}', '--fields', 'a', 'b', 'c'], '혼자'),
]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--jobs', type=int, default=3)
    p.add_argument('--only', nargs='+', choices=[c[0] for c in CHECKS])
    p.add_argument('--record', type=Path, help='경로를 뺀 요약을 여기에도 적는다')
    p.add_argument('--keep', action='store_true', help='지난 출력을 지우지 않는다. 끊긴 travel을 이어 돌릴 때만 쓴다')
    a = p.parse_args()
    source, out = a.source.resolve(), a.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    book, lock, screen = out / 'checks.json', Lock(), Lock()
    done = json.loads(book.read_text()) if book.exists() else {}

    def one(row):
        name, what, command, mark = row
        room = out / name
        if room.exists() and not a.keep:
            shutil.rmtree(room)
        full = [part.replace('{s}', str(source)).replace('{o}', str(room)) for part in command]
        where = source if mark == '제자리' else ROOT
        env = {k: v for k, v in os.environ.items() if k not in ('DISPLAY', 'WAYLAND_DISPLAY')}
        if mark == '화면':
            screen.acquire()
        began = time.monotonic()
        try:
            run = subprocess.run(full, cwd=where, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        finally:
            if mark == '화면':
                screen.release()
        (out / f'{name}.log').write_text(run.stdout, encoding='utf-8')
        plain = [Path(part).name if part.startswith('/') and 'python' in part else part.replace('{s}', 'COPY').replace('{o}', 'OUT') for part in command]
        with lock:
            done[name] = dict(what=what, command=' '.join(plain), exit=run.returncode, seconds=round(time.monotonic() - began))
            book.write_text(json.dumps(done, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
            print('PASS' if run.returncode == 0 else f'FAIL({run.returncode})', name, f'{done[name]["seconds"]} s', flush=True)

    rows = [c for c in CHECKS if not a.only or c[0] in a.only]
    with ThreadPoolExecutor(a.jobs) as pool:
        list(pool.map(one, [r for r in rows if r[3] != '혼자']))
    for row in rows:
        if row[3] == '혼자':
            one(row)
    if a.record:
        a.record.write_text(json.dumps({c[0]: {**done[c[0]], 'what': c[1]} for c in CHECKS if c[0] in done}, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    raise SystemExit(any(v['exit'] for v in done.values()))


if __name__ == '__main__':
    main()
