"""남쪽 어귀의 걸친 바위에 몸을 대 보는 패드 입력 계획. 결과는 plans/에 두고 replay.py가 읽는다. 입력을 적는 방법은 tests/river/plans.py와 같다.

d-gap       틈 앞 다섯 자리에서 걷고 달리고 뛰고 구르며 남쪽으로 민다. 그때마다 걸어 돌아온다
d-gap-in    몸이 가장 깊이 드는 네 자리에서 16방향으로 1.5초씩 밀고 제자리로 걸어 돌아온다. 끼면 실패한다
넘어가면 3 m 턱 아래에서 못 올라오므로 돌아오는 단계가 실패한다.

python3 -B tests/river/run.py tests/outlet/routes.py --survey SURVEY
"""
import argparse
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE.parent / 'river'))
import plans  # noqa: E402
from water import Site  # noqa: E402

FRONT = (93.4, 94.8, 96.2, 97.7, 99.0)  # 틈 앞에서 밀어 볼 x. 97.7은 두 바위의 이음매 밑이다
DEEP = ((92.9, 268.9), (95.2, 269.6), (97.7, 270.2), (99.9, 268.9))  # 서쪽 비탈과 바위 사이, 큰 바위 밑, 이음매 밑, 동쪽 비탈과 바위 사이


class Route(plans.Route):
    def save(self, name):
        run = dict(start='map', map=self.book['id'], entry=self.entry, steps=self.steps, portals=[], no_prayer=True, no_collection=True)
        path = HERE / 'plans' / f'{name}.json'
        path.parent.mkdir(exist_ok=True)
        path.write_text(json.dumps({'runs': [run]}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(path.name, len(self.steps))

    def roll(self, bearing, gap=40):
        """그쪽으로 달리다 한 번 구른다."""
        self.stick(bearing, 14)
        self.steps.append(dict(op='hold', ticks=2, hold=dict(self.steps[-1]['hold'], dodge=1.0)))
        return self.stick(bearing, gap)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--survey', type=Path, required=True, help='quick.py의 --out')
    a = p.parse_args()
    book = json.loads((a.survey / 'd.json').read_text())
    book['site'] = Site(a.survey, 'd')

    def start():
        return Route(book, 'start', (0, 0), 38.0).hold('d_entry', ticks=24).to(95, 252).to(96.5, 262).face(180)

    r = start().hold('d_gap_look')
    for n, x in enumerate(FRONT):
        r.to(96.5, 262, r=1.0).to(x, 266.5, r=0.5).stick(180, 60, run=False).stick(180, 60, sample=f'd_gap_run{n + 1}')
        r.leap(180, jumps=4, gap=14).roll(180).roll(165).roll(195).hold(f'd_gap_push{n + 1}', ticks=12)
    r.to(96.5, 262, r=1.0).to(95, 252).to(95, 246).hold('d_entry_back').save('d-gap')

    r = start()
    for n, (x, z) in enumerate(DEEP):
        r.to(96.5, 262, r=1.0).to(96.5, 266, r=0.6).sweep(f'd_deep{n + 1}', x, z, r=0.6)
    r.to(96.5, 262, r=1.0).to(95, 252).to(95, 246).hold('d_entry_back').save('d-gap-in')


if __name__ == '__main__':
    main()
