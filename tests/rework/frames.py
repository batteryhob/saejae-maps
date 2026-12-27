"""tests/reaudit/cameras/run.py가 남긴 두 기록을 대조한다. 장면마다 화면 안에 들고 지형에 막히지 않은 표적이 어떻게 달라졌는지 적는다.

입력 계획이 같은지는 후보를 찍을 때 run.py --before가 확인하고, 여기서는 그 해시를 한 번 더 맞댄다.
고정 카메라 줄은 기준판의 카메라를 그대로 놓고 후보의 지형을 본 값이라 지형의 차이만 남는다.
표적의 이름은 plans.py의 TARGETS 그대로다. 화면은 새로 찍지 않는다.

python3 -B tests/rework/frames.py --before 기준 [기준 ...] --after 후보 [후보 ...] --out docs/rework/frames.json
"""
import argparse
import json
from math import dist
from pathlib import Path


def views(group):
    """실제 재생의 장면과 고정 카메라의 장면."""
    live = {v['label']: v for run in group['runs'].values() for v in run['views']}
    return live, {v['label']: v for v in group.get('fixed', [])}


def seen(view):
    return sorted(k for k, t in view['targets'].items() if t['framed_clear'])


def row(before, after):
    old, new = seen(before), seen(after)
    turn = abs((after['yaw_deg'] - before['yaw_deg'] + 180) % 360 - 180)
    return dict(before=old, after=new, gained=sorted(set(new) - set(old)), lost=sorted(set(old) - set(new)),
                camera_m=round(dist(before['origin'], after['origin']), 3), yaw_deg=round(turn, 2),
                pitch_deg=round(abs(after['pitch_deg'] - before['pitch_deg']), 2))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--before', type=Path, nargs='+', required=True)
    p.add_argument('--after', type=Path, nargs='+', required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    base, *more = [json.loads((folder / 'report.json').read_text()) for folder in a.before]
    for extra in more:
        if extra['errors'] or extra['runtime'] != base['runtime'] or extra['godot'] != base['godot']:
            raise SystemExit('기준 촬영끼리 게임이 다르거나 재생이 끝나지 않았다')
        for field, group in extra['fields'].items():
            base['fields'][field]['runs'].update(group['runs'])
            base['fields'][field]['fixed'] += group['fixed']
    result = dict(baseline=base['runtime'], candidate=None, godot=base['godot'], fields={})
    for folder in a.after:
        report = json.loads((folder / 'report.json').read_text())
        if report.get('errors') or report.get('baseline') != base['runtime'] or report['godot'] != base['godot']:
            raise SystemExit(f'{folder}: 기준이 다르거나 재생이 끝나지 않았다')
        if result['candidate'] not in (None, report['runtime']):
            raise SystemExit('후보의 지문이 서로 다르다')
        result['candidate'] = report['runtime']
        for field, now in report['fields'].items():
            was = base['fields'][field]
            for name, run in now['runs'].items():
                if run['plan'] != was['runs'][name]['plan']:
                    raise SystemExit(f'{field} {name}: 입력 계획이 다르다')
            old, old_fixed = views(was)
            new, new_fixed = views(now)
            group = result['fields'].setdefault(field, dict(play={}, fixed={}))
            for label, view in new.items():
                group['play'][label] = row(old[label], view)
            for label, view in new_fixed.items():
                group['fixed'][label] = row(old_fixed[label], view)
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    for field, group in sorted(result['fields'].items()):
        for kind in ('play', 'fixed'):
            rows = group[kind]
            moved = {k: v for k, v in rows.items() if v['gained'] or v['lost']}
            print(field, kind, len(rows), '장', '표적이 달라진 장면', len(moved))
            for label, v in moved.items():
                print('  ', label, '들어옴', ' '.join(v['gained']) or '-', '빠짐', ' '.join(v['lost']) or '-', f"카메라 {v['camera_m']} m")


if __name__ == '__main__':
    main()
