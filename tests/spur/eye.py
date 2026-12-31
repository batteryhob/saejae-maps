"""입력 계획을 패드로 재생하며 게임 카메라가 틱마다 본 것을 적고, 표본마다 게임 화면을 남긴다.

재생과 판정은 물길 도구 watch.py, watch.gd 그대로다. 입력기(qa-travel)와 계획은 이 사본의 것만 쓴다.
watch.gd는 자기 옆의 입력기를 물려받으므로 실행 폴더에 두 파일을 짝지어 놓고 돌린다. 쓴 파일의 SHA-256은 tools.json에 남는다.

run      spur/이름은 tests/spur/plans, 그 밖의 이름은 tests/rework/replay.py와 같다. 한 번에 엔진 하나만 돈다.
         --crown이면 수관과 암반이 가린 정도도 적는다(crown.gd). 그 기록이 있으면 read와 at은 수관에 절반 넘게 가린 자리를 가린 것으로 센다
read     묶음마다 처음 보인 자리와 구간
at       표본마다 카메라의 자리와 그 틱에 보인 자리의 수. 보임/화면 안에서 가림/전체 순서다
veil     --crown으로 돌린 기록에서 몸과 화면이 가장 많이 가린 때, 묶음마다 무엇이 몇 틱 가렸는지

python3 -B tests/spur/eye.py run spur/f-view --goals tests/spur/watch/f.json --survey ../work/spur/now --source . --out ../work/spur/eye --shots
python3 -B tests/spur/eye.py at ../work/spur/eye/spur-f-view --only 약초
"""
import argparse
from collections import Counter
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import run as shell  # noqa: E402

TRAVEL = shell.ROOT / 'tests/spring/qa-travel'
KIT = shell.WORK / 'kit'
GEAR = ('pad.gd', 'spring.gd', 'tail_sight.gd', 'transit.gd', 'adapter.gd', 'rock_audit.gd')
HALF = 0.5  # 이만큼 넘게 가리면 가린 것으로 센다


def load(plans=HERE / 'plans'):
    """물길 도구를 올리고 이 사본의 입력기와 계획을 물린다."""
    spot = importlib.util.spec_from_file_location('play', TRAVEL / 'play.py')
    sys.modules['play'] = play = importlib.util.module_from_spec(spot)
    spot.loader.exec_module(play)
    watch = shell.river('watch')
    elsewhere, plain = watch.find, watch.rows
    watch.find = lambda name: plans / f'{name[5:]}.json' if name.startswith('spur/') else elsewhere(name)
    watch.HERE, watch.TRAVEL = KIT / 'river', KIT / 'spring/qa-travel'

    def rows(folder):
        """수관까지 잰 기록이면 수관에 절반 넘게 가린 자리를 가림으로 바꿔 준다."""
        leaf, out = leaves(folder), plain(folder)
        for eye, *_ in out:
            for k, gone, *_ in leaf.get(eye[0], [0] * 5)[4] or []:
                if gone >= HALF and eye[8][k] == 2:
                    eye[8][k] = 1
        return out
    watch.rows = rows
    return watch


def leaves(folder):
    """틱 → [틱, 몸이 가린 정도, 수관의 비율, 바위의 비율, 가린 자리]. 수관을 재지 않은 기록이면 비어 있다."""
    path = Path(folder) / '000-map/leaf.jsonl'
    return {r[0]: r for r in map(json.loads, path.read_text().splitlines())} if path.is_file() else {}


def pack(out, crown):
    """watch.gd와 입력기를 실행 폴더에 짝지어 놓고 지문을 적는다."""
    if KIT.exists():
        shutil.rmtree(KIT)
    (KIT / 'river').mkdir(parents=True)
    (KIT / 'spring/qa-travel').mkdir(parents=True)
    shutil.copyfile(shell.RIVER / 'watch.gd', KIT / ('river/watch_base.gd' if crown else 'river/watch.gd'))
    if crown:
        shutil.copyfile(HERE / 'crown.gd', KIT / 'river/watch.gd')
    for name in GEAR:
        shutil.copyfile(TRAVEL / name, KIT / 'spring/qa-travel' / name)
    prints = {str(p.relative_to(KIT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(KIT.rglob('*.gd'))}
    prints['river/watch.py'] = hashlib.sha256((shell.RIVER / 'watch.py').read_bytes()).hexdigest()
    (out / 'tools.json').write_text(json.dumps(prints, indent=1) + '\n')


def at(watch, folder, only):
    """표본마다 [이름, 틱, 간 거리, 몸, 바닥, yaw, pitch, {묶음: [보임, 가림, 전체]}]"""
    folder = Path(folder)
    names, leaf = json.loads((folder / 'names.json').read_text()), leaves(folder)
    seen = {r[0][0]: r for r in watch.rows(folder)}
    floors = {}
    for line in (folder / '000-map/frames.jsonl').read_text().splitlines():
        f = json.loads(line)
        if 'floor' in f:
            floors[f['tick']] = (f['floor'], round(f['stamina'], 1), f['focus'])
    out = []
    for tick, tag in watch.samples(folder):
        if tick not in seen:
            continue
        eye, pos, state, metres, _ = seen[tick]
        book = {}
        for name in dict.fromkeys(names):
            if only and name not in only:
                continue
            mine = [eye[8][k] for k, n in enumerate(names) if n == name]
            book[name] = [mine.count(2), mine.count(1), len(mine)]
        row = dict(tag=tag, tick=tick, seconds=round(tick / 60, 2), metres=round(metres, 1), pos=[round(v, 2) for v in pos], state=state,
                   floor=floors[tick][0], stamina=floors[tick][1], focus=floors[tick][2],
                   eye=eye[2:5], yaw=eye[5], pitch=eye[6], arm=eye[1], see=book)
        if leaf:
            page = next(leaf[t] for t in range(tick, tick - 12, -1) if t in leaf and leaf[t][2] is not None)
            row['veil'] = dict(body=leaf[tick][1], crown=page[2], rock=page[3])
        out.append(row)
    return out


def veil(watch, folder):
    """몸이 절반 넘게 가린 구간, 화면이 가장 많이 가린 때, 묶음마다 무엇이 몇 틱 가렸는지"""
    names, leaf = json.loads((Path(folder) / 'names.json').read_text()), leaves(folder)
    where = {r[0][0]: r for r in watch.rows(folder)}
    ticks = [t for t in sorted(leaf) if t in where]
    lost = [t for t in ticks if leaf[t][1] >= HALF]
    runs = []
    for t in lost:
        if runs and t - runs[-1][1] <= 6:
            runs[-1][1] = t
        else:
            runs.append([t, t])
    page = [t for t in ticks if leaf[t][2] is not None]
    peak = {name: max(page, key=lambda t: leaf[t][n]) for name, n in (('crown', 2), ('rock', 3))}
    blame = {}
    for t in ticks:
        for name, who in {(names[k], leafy if gone >= HALF else rock) for k, gone, leafy, rock in leaf[t][4]}:
            if who:
                blame.setdefault(name, Counter())[who] += 1

    def spot(t):
        return dict(tick=t, pos=[round(v, 2) for v in where[t][1]], state=where[t][2], arm=where[t][0][1])
    return dict(ticks=len(ticks), body_ticks=len(lost), body_runs=[dict(ticks=r, at=spot(r[0])) for r in runs if r[1] - r[0] >= 6],
                crown_mean=round(sum(leaf[t][2] for t in page) / len(page), 3), over_third=sum(leaf[t][2] > 1 / 3 for t in page) * 6,
                crown_peak=dict(share=leaf[peak['crown']][2], **spot(peak['crown'])), rock_peak=dict(share=leaf[peak['rock']][3], **spot(peak['rock'])),
                hidden_by={k: dict(v.most_common()) for k, v in blame.items()})


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['run', 'read', 'at', 'veil'])
    p.add_argument('names', nargs='+')
    p.add_argument('--goals', type=Path)
    p.add_argument('--survey', type=Path, help='고도를 적지 않은 자리의 땅을 이 조사에서 읽는다')
    p.add_argument('--source', type=Path, default=shell.ROOT)
    p.add_argument('--out', type=Path)
    p.add_argument('--plans', type=Path, default=HERE / 'plans', help='spur/이름의 계획을 찾을 폴더. 고치기 전 지형을 돌릴 때 쓴다')
    p.add_argument('--shots', action='store_true', help='표본마다 게임 화면을 남긴다')
    p.add_argument('--crown', action='store_true', help='수관과 암반이 가린 정도도 적는다')
    p.add_argument('--timeout', type=int, default=3000)
    p.add_argument('--only', nargs='*')
    p.add_argument('--span', type=int, nargs=2)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    shell.settle()
    watch = load(a.plans)
    if a.what == 'run':
        goals, out = dict(see=json.loads(a.goals.read_text()), survey=a.survey.resolve()), a.out.resolve()
        out.mkdir(parents=True, exist_ok=True)
        pack(out, a.crown)

        def every(display=None):
            return max(watch.run(n, a.source.resolve(), goals, out, a.timeout, display) for n in a.names)
        if a.shots:
            with sys.modules['view'].Screen() as display:
                raise SystemExit(every(display))
        raise SystemExit(every())
    book = {}
    for folder in a.names:
        name = Path(folder).name
        if a.what == 'read':
            got = book[name] = watch.read(folder, a.only, a.span)
            print(f"{name}: {got['seconds']} s {got['metres']} m")
            for key, r in got['see'].items():
                f = r['first']
                print(f"  {key}: 보임 {r['visible']}틱, 화면 안에서 가림 {r['hidden']}틱" + (
                    f". 처음 {f['tick']}틱 ({f['pos'][0]}, {f['pos'][2]}) 여기까지 {f['metres']} m, {f['far']} m 앞. 구간 {r['runs'][:10]}" if f else ''))
            continue
        if a.what == 'veil':
            got = book[name] = veil(watch, folder)
            print(f"{name}: {got['ticks']}틱. 몸이 절반 넘게 가린 틱 {got['body_ticks']}, 수관이 화면의 1/3을 넘은 틱 {got['over_third']}, 평균 {got['crown_mean']:.1%}")
            for key, title in (('crown_peak', '수관'), ('rock_peak', '검사용 바위')):
                r = got[key]
                print(f"  {title}이(가) 화면을 가장 많이 가린 때 {r['share']:.1%} {r['tick']}틱 {r['pos']} {r['state']} 팔 {r['arm']:.2f}")
            for r in got['body_runs']:
                print(f"  몸이 가린 구간 {r['ticks']} {r['at']['pos']} {r['at']['state']}")
            for key, who in got['hidden_by'].items():
                print(f"  {key}을(를) 가린 것 {who}")
            continue
        got = book[name] = at(watch, folder, a.only)
        print(name)
        for s in got:
            see = ', '.join(f'{k} {v[0]}/{v[1]}/{v[2]}' for k, v in s['see'].items() if v[0] or v[1] or a.only) or '화면 안에 적은 자리 없음'
            more = f" 수관 {s['veil']['crown']:.0%} 바위 {s['veil']['rock']:.0%} 몸 {s['veil']['body']:.0%}" if 'veil' in s else ''
            print(f"  {s['tag']:<20} {s['seconds']:7.2f} s {s['metres']:7.1f} m ({s['pos'][0]}, {s['pos'][1]}, {s['pos'][2]}) {s['floor'] or '-':<6}"
                  f" 방위 {s['yaw']:.0f} 높이 {s['pitch']:.0f} 팔 {s['arm']:.1f}{more}  {see}")
    if a.json:
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
