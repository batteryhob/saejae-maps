"""tests/rework/replay.py에 이 폴더의 계획(river/이름)을 더한 것. 입력기와 판정은 그대로다.

python3 -B tests/river/run.py tests/river/replay.py "river/d-*" d/main rework/d-fork --out DIR --samples
"""
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
import replay  # noqa: E402

before = replay.find


def find(name):
    head, _, tail = name.rpartition('/')
    return HERE / 'plans' / f'{tail}.json' if head == 'river' else before(name)


replay.find = find

if __name__ == '__main__':
    replay.main()
