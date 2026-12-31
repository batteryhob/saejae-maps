"""저장소 밖에 나온 측정 기록을 docs/rework로 옮겨 적는다. python3 -B tests/rework/bring.py 원본=이름 ..."""
from pathlib import Path
import shutil
import sys

DOCS = Path(__file__).resolve().parents[2] / 'docs/rework'
for pair in sys.argv[1:]:
    source, _, name = pair.partition('=')
    shutil.copyfile(source, DOCS / name)
    print(name, (DOCS / name).stat().st_size)
