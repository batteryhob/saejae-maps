"""tests/rework/replay.py에 이 폴더의 계획(ridge/이름)을 더한 것. 입력기와 판정은 그대로다.

--jobs를 늘리지 않는다. Godot는 한 번에 하나만 돌린다.
python3 -B tests/ridge/run.py tests/ridge/replay.py "ridge/a-*" a/main rework/b-yard-west --out DIR --jobs 1 --samples
"""
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
import replay  # noqa: E402

before = replay.find


def find(name):
    head, _, tail = name.rpartition('/')
    return HERE / 'plans' / f'{tail}.json' if head == 'ridge' else before(name)


replay.find = find

if __name__ == '__main__':
    replay.main()
