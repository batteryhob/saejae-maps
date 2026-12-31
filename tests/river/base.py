"""비교할 두 판이 말한 그대로인지 확인한다. 공개 기준은 c999ca3, 직전 후보는 ../review/six5/game이다.

기준판은 ../review/control/game을 쓰되, 여섯 맵의 자료를 git에 있는 c999ca3의 것과 한 글자씩 대조한다.
다른 사본에는 쓰지 않는다. 결과는 표준 출력에만 적는다.

python3 -B tests/river/base.py
"""
import hashlib
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
REVIEW = ROOT.parent / 'review'
CONTROL, SIX5 = REVIEW / 'control/game', REVIEW / 'six5/game'
RUNTIME = ('project.godot', 'main.tscn', 'maps', 'src', 'fonts', 'art', 'pieces')


def files(root):
    out = {}
    for name in RUNTIME:
        p = root / name
        for f in [p] if p.is_file() else sorted(p.rglob('*')) if p.is_dir() else []:
            if f.is_file() and '.godot' not in f.parts:
                out[str(f.relative_to(root))] = hashlib.sha256(f.read_bytes()).hexdigest()
    return out


def show(commit, path):
    return subprocess.run(['git', 'show', f'{commit}:{path}'], cwd=ROOT, stdout=subprocess.PIPE, check=True).stdout


def main():
    here, control, six = files(ROOT), files(CONTROL), files(SIX5)
    for name in sorted(control):
        same = hashlib.sha256(show('c999ca3', name)).hexdigest() == control[name]
        if not same or name.endswith('_data.gd'):
            print('기준', name, 'c999ca3과 같음' if same else 'c999ca3과 다름')
    print('기준판에만', sorted(set(control) - set(here)), '이 사본에만', sorted(set(here) - set(control)))
    print('기준판과 다른 파일', [k for k in sorted(here) if k in control and here[k] != control[k]])
    print('직전 후보와 다른 파일', [k for k in sorted(set(here) | set(six)) if here.get(k) != six.get(k)])


if __name__ == '__main__':
    main()
