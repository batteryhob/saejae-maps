"""E와 F의 재검수에서 쓰는 패드 입력 계획을 적는다. 문에서 시작해 끝까지 한 번에 이어지는 입력만 있다.

걷는 규칙과 벽을 타는 입력은 tests/rework/build.py의 Route 그대로다. 여기서 더한 것은 셋이다.
eye       ahead면 걷는 동안 가는 쪽을, back이면 지나온 쪽을 보게 오른쪽 스틱도 민다. eye.py로 돌릴 때만 먹고 몸이 가는 자리는 같다
press     떨어진 자리에서 벼랑을 마주 보고 달리기, 뛰기, 구르기로 되오르려 한다. 그 뒤 35틱을 가만히 서서 디딘 바닥을 적는다
onward    턱에 놓인 것을 줍고 그 턱에서 이어 오른다

python3 -B tests/spur/run.py tests/spur/plans.py --survey ../work/spur/now --maps e f
"""
import argparse
import json
from math import atan2, cos, degrees, hypot, radians, sin
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
import build  # noqa: E402

AHEAD = dict(eye='ahead')


class Route(build.Route):
    into = HERE  # 계획과 볼 자리를 적을 폴더
    tilted = -8.0  # 땅에 내려선 카메라의 처음 높이

    def walked(self, x, z, way, extra):
        """걸음이 끝난 자리. 가는 쪽을 보며 걸었으면 카메라도 그쪽을 본다."""
        if extra.get('eye') and way is not None:
            self.yaw = way + (180 if extra['eye'] == 'back' else 0)
        self.x, self.z = x, z
        return self

    def floor(self, key, a=0.0, b=1.0, **extra):
        super().floor(key, a, b, **extra)
        (x, _, z), way = self.on(key, b)
        return self.walked(x, z, way + (180 if a > b else 0), extra)

    def go(self, x, y, z, r=0.32, run=True, **extra):
        super().go(x, y, z, r, run, **extra)
        return self.walked(x, z, degrees(atan2(self.x - x, self.z - z)) if hypot(self.x - x, self.z - z) > 1 else None, extra)

    def left(self, wall, u, behind):
        """벽을 떠나 선 자리. 벽을 타면 게임이 시점을 수평으로 되돌린다."""
        self.x, _, self.z, _ = self.spot(wall, u, behind)
        self.tilted = 0.0
        return self

    def climb(self, wall, ways, look=True, rim=True):
        super().climb(wall, ways, look, rim)
        return self.left(wall, self.ledge(wall, ways[-1])[0], 1.2 if rim else -1.5)

    def descend(self, wall, u, rests):
        super().descend(wall, u, rests)
        return self.left(wall, u, -1.5)

    def top(self, wall, key):
        super().top(wall, key)
        return self.left(wall, self.ledge(wall, key)[0], 1.2)

    def onward(self, wall, last, ways):
        """턱 last에 선 채로 ways의 턱을 지나 꼭대기까지 오른다. 오르는 입력은 climb과 같다."""
        up, u, steps = {'move_forward': 1.0}, self.ledge(wall, last)[0], []
        self.face(self.spot(wall, u, 0)[3])
        for key in ways:
            to = self.ledge(wall, key)[0]
            steps += [dict(name=f'grip-{key}', ticks=170, hold=up, until='climb'),
                      dict(name=f'aim-{key}', ticks=round(abs(to - u) / build.SIDE), hold={'move_right' if to > u else 'move_left': 0.92, 'move_forward': 0.392}, expect='climb'),
                      dict(name=key, ticks=1120, hold=up, until='ground'), dict(name=f'rest-{key}', ticks=181, expect='ground')]
            u = to
        steps += [dict(name='grip-rim', ticks=170, hold=up, until='climb'), dict(name='rim', ticks=1120, hold=up, until='ground'),
                  dict(name='rest-rim', ticks=181, expect='ground')]
        self.steps.append(dict(op='climb', wall=wall, steps=steps, limit=12000))
        self.yaw = self.spot(wall, u, 0)[3]
        return self.hold(f'{wall}_rim', ticks=23, state='ground').left(wall, u, 1.2)

    def tilt(self, pitch):
        """오른쪽 스틱으로 시점의 높이만 바꾼다. 초당 110도이고 가감속에 1.8틱이 더 든다."""
        turn = pitch - self.tilted
        if abs(turn) > 2:
            self.hold(ticks=round(abs(turn) / (110 / 60) + 1.8), hold={'look_up' if turn > 0 else 'look_down': 1.0}).hold(ticks=10)
        self.tilted = pitch
        return self

    def look(self, tag, yaw, pitches=(-8, -32), ticks=14):
        """멈춰 서서 한 방향을 높이마다 보고 표본을 남긴 뒤 시점의 높이를 되돌린다."""
        self.face(yaw)
        for pitch in pitches:
            self.tilt(pitch).hold(f'{tag}_{abs(round(pitch))}', ticks=ticks)
        return self.tilt(pitches[0])

    def toward(self, x, z):
        """선 자리에서 (x, z)를 보는 방위"""
        return degrees(atan2(self.x - x, self.z - z))

    def on(self, key, t, off=0.0):
        """길 key를 t만큼 간 자리에서 왼쪽으로 off m 나간 자리와 그 자리의 진행 방위. off가 음수면 오른쪽이다."""
        trace, marks = self.book['floors'][key]['trace'], [0.0]
        for a, b in zip(trace, trace[1:]):
            marks.append(marks[-1] + hypot(b[0] - a[0], b[2] - a[2]))
        want = t * marks[-1]
        k = next((n for n in range(1, len(marks)) if marks[n] >= want), len(marks) - 1)
        a, b = trace[k - 1], trace[k]
        part = (want - marks[k - 1]) / max(marks[k] - marks[k - 1], 1e-6)
        dx, dz = (b[0] - a[0]) / (marks[k] - marks[k - 1]), (b[2] - a[2]) / (marks[k] - marks[k - 1])
        x, y, z = (a[n] + (b[n] - a[n]) * part for n in range(3))
        return (x + dz * off, y, z - dx * off), degrees(atan2(-dx, -dz))

    def over(self, key, t, out):
        """길 key의 t에서 왼쪽 가장자리보다 out m 바깥. 폭은 길을 따라 달라지므로 가운데가 아니라 가장자리에서 잰다."""
        rows = self.book['floors'][key]['rows']
        want = t * rows[-1][3]
        a, b = next(p for p in zip(rows, rows[1:]) if p[1][3] >= want or p[1] is rows[-1])
        return self.on(key, t, a[4] + (b[4] - a[4]) * (want - a[3]) / (b[3] - a[3]) + out)

    def fall(self, at, tag, run=False, **extra):
        """가장자리 너머의 at으로 곧장 나가 떨어진다. at은 아래 바닥의 자리다."""
        return self.go(*at, r=0.5, run=run, **extra).hold(tag, ticks=35)

    def press(self, tag, yaw):
        """벼랑을 마주 보고 달리기, 뛰기, 구르기, 옆으로 훑으며 뛰기로 되오르려 한다. 그 뒤 35틱을 쉰다. 디딘 바닥은 기록에서 읽는다."""
        self.face(yaw).hold(f'{tag}_face', ticks=6)
        run = {'move_forward': 1.0, 'run': 1.0}
        self.hold(ticks=90, hold=run).hold(f'{tag}_run', ticks=35, state='ground')
        for _ in range(4):
            self.hold(ticks=2, hold=dict(run, jump=1.0)).hold(ticks=50, hold=run)
        self.hold(f'{tag}_jump', ticks=35, state='ground')
        for _ in range(2):
            self.hold(ticks=2, hold={'move_forward': 1.0, 'dodge': 1.0}).hold(ticks=50, hold={'move_forward': 1.0})
        for turn in ('move_left', 'move_right'):  # 벼랑에 붙은 채 옆으로 훑으며 뛴다
            for _ in range(3):
                self.hold(ticks=2, hold={'move_forward': 0.7, turn: 0.7, 'run': 1.0, 'jump': 1.0})
                self.hold(ticks=46, hold={'move_forward': 0.7, turn: 0.7, 'run': 1.0})
        return self.hold(f'{tag}_rest', ticks=35, state='ground')

    def save(self, name, collect=False, **extra):
        run = dict(start='map', map=self.book['id'], entry=self.entry, steps=self.steps, portals=[], no_prayer=True, no_collection=not collect)
        run.update(extra)
        path = self.into / 'plans' / f'{name}.json'
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({'runs': [run]}, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
        print(path.name, len(self.steps))


def door_f(book):
    return Route(book, 'EF', (-50, 94)).hold('f_entry', ticks=24)


def yard_f(book):  # 본길로 첫 터까지
    return door_f(book).floor('f_f1', .08, 1, **AHEAD).go(0, 30, -138, **AHEAD).hold('f_arena1')


def upper_f(book):  # 걷는 고리로 성문 앞 터까지
    return yard_f(book).floor('f_f5').floor('f_f6').hold('f_pass').floor('f_f4').go(-180, 126.8, -288).hold('f_arena2')


def plans_f(book):
    if 'f_f26' in book['floors']:  # 고치기 전 지형에는 약초 턱으로 오르는 길이 없다
        lookout(book)
    drygully(book)
    gorge(book)


def gorge(book):
    """다리 밑 골. 비탈로 내려가 물이 빠지는 틈까지 가서 밀어 보고, 거슬러 물이 드는 틈과 돌 2를 보고, 온 비탈로 돌아온다."""
    at = Route(book, 'EF', (0, 0))
    joint, bridge = at.near('f_f9', -135.6, -339.8), at.near('f_f9', -188, -330)
    notch, stop = at.near('f_f9', -81, -358), at.near('f_f9', -66, -360)
    r = upper_f(book).floor('f_f12', 0, 1, **AHEAD).hold('g_floor')
    r.look('g_floor_west', r.toward(-188, -330), (-8,)).look('g_floor_east', r.toward(-90, -357), (-8,))
    r.floor('f_f9', joint, bridge, **AHEAD).hold('g_bridge').floor('f_f9', bridge, 1, **AHEAD).hold('g_end')
    r.go(-221.4, 115, -336.6, run=False, **AHEAD).look('g_out', r.toward(-229, -334), (-8, -24)).press('g_out', r.yaw)
    r.go(-214.6, 116.1, -332.4, run=False, **AHEAD).floor('f_f9', 1, joint, **AHEAD).hold('g_back').floor('f_f9', joint, notch, **AHEAD)
    r.look('g_source', r.toward(-76.4, -371), (-8, 16)).face(r.toward(-66, -360)).floor('f_f9', notch, stop, **AHEAD)
    r.go(-61, 122, -362, **AHEAD).go(-53, 122.6, -362, **AHEAD).hold('g_stone').go(-61, 122, -362, **AHEAD).go(-67, 122, -360, **AHEAD)
    r.floor('f_f9', stop, joint, **AHEAD).floor('f_f12', 1, 0, **AHEAD).go(-180, 126.8, -288, **AHEAD).hold('g_home').save('f-gorge')


def lookout(book):
    """망바위와 볕골. 약초를 보고, 내려가서, 줍고, 돌아온다."""
    at = Route(book, 'EF', (0, 0))
    bend, wall6, fork = at.near('f_f5', 99, -133), at.near('f_f5', 76, -126), at.near('f_f1', -37, -27)
    brow, foot, gate = at.near('f_f23', 73.5, -64), at.near('f_f21', 99, -55.5), at.near('f_f21', 93, -34)

    def view(r):  # 첫 터에서 벽을 올라 망바위의 코 끝까지 간다. 걸어온 쪽 그대로 본 뒤 고개를 숙여 골바닥을 본다
        r.floor('f_f5', 0, wall6, **AHEAD).climb('f_w6', ['p1']).hold('f_top')
        r.floor('f_f23', 1, .5, **AHEAD).hold('f_mid').floor('f_f23', .5, 0, **AHEAD).go(81.7, 61.5, -45.9, r=0.25, run=False, **AHEAD)
        return r.hold('f_nose').tilt(-24).hold('f_nose_24').tilt(-8).hold('f_nose_8')

    def down(r):  # 벽마루에서 한 번 더 보고 내려간다. 목을 지나 표지 바위를 찾아 산자락 길로 오른다
        r.floor('f_f23', 0, brow, **AHEAD).descend('f_w5', 8, 1).floor('f_f21', foot, gate, **AHEAD).hold('f_neck')
        return r.floor('f_f26', 0, .55, **AHEAD).hold('f_climb').floor('f_f26', .55, 1, **AHEAD).use('f_herb4').hold('f_herb')

    def rejoin(r):  # 산자락 길을 내려와 고개를 넘어 고리의 첫 굽이에서 합친다
        r.floor('f_f26', 1, 0, **AHEAD).floor('f_f21', gate, 1, **AHEAD).hold('f_pass').floor('f_f22', **AHEAD).hold('f_join')
        return r.floor('f_f5', bend, 0, **AHEAD).go(0, 30, -138, **AHEAD).hold('f_home')

    # 망바위에서 보고 내려가 약초를 줍고, 고개를 넘어 첫 터로 돌아온다
    rejoin(down(view(yard_f(book)))).save('f-view', collect=True)

    # 같은 사람이 약초를 줍고 온 길로 되돌아간다. 볕골 쪽 벽을 다시 올라 고리 쪽 벽으로 내려온다
    r = down(view(yard_f(book))).floor('f_f26', 1, 0, **AHEAD).floor('f_f21', gate, foot, **AHEAD)
    r.climb('f_w5', ['p1']).floor('f_f23', brow, 1, **AHEAD).hold('f_top_back').descend('f_w6', 9, 1).floor('f_f5', wall6, 0, **AHEAD)
    r.go(0, 30, -138, **AHEAD).hold('f_home').save('f-view-back', collect=True)

    # 망바위를 모르고 여우 뒤의 바위틈으로 볕골에 든 사람. 표지 바위만 보고 올라가 약초를 줍고 고개로 나온다
    r = door_f(book).floor('f_f1', .08, fork, **AHEAD).floor('f_f7', **AHEAD).use('f_fox1', pins=['f_stone1', 'f_stone2']).floor('f_f20', **AHEAD).hold('f_sunny_mouth')
    r.floor('f_f21', .05, gate, **AHEAD).hold('f_neck').floor('f_f26', 0, 1, **AHEAD).use('f_herb4').hold('f_herb')
    rejoin(r).save('f-sunny', collect=True)


def drygully(book):
    """마른골. 어귀에서 살피고, 돌아서고, 네 자리에서 떨어지고, 서로 다른 길로 벗어난다."""
    at = Route(book, 'EF', (0, 0))
    lip, back = at.near('f_f11', -80, 6.4), at.near('f_f1', -43, 82.5)  # back은 문 앞 13 m. 문까지 걸으면 E로 넘어간다

    def gully():
        return upper_f(book).floor('f_f11', 0, .04, **AHEAD).hold('dry_mouth').floor('f_f11', .04, lip, **AHEAD).hold('dry_lip')

    def corner():  # 골을 나와 턱이 시작하는 모서리에 선다. 가는 쪽 그대로 본 뒤 되오를 길과 벼랑 밑을 차례로 돌아본다
        r = gully().floor('f_f11', lip, 1, **AHEAD).hold('dry_corner')
        way = r.on('f_f19', .3)[1]
        return r.look('dry_corner_up', r.toward(-45, -22), (-8,)).look('dry_corner_ahead', way).look('dry_corner_along', way - 15).face(way)

    def rim(r, t, tag):  # 턱 위의 t에서 멈춰 앞을 보고, 왼쪽 아래를 본다
        spot, yaw = r.on('f_f19', t)
        r.go(*spot, r=0.3, **AHEAD)
        r.yaw = yaw
        r.hold(f'{tag}_ahead', ticks=14).look(f'{tag}_down', yaw + 60)
        return r.face(yaw)

    def level(x, z):  # 들머리 바닥의 고도
        return min((hypot(p[0] - x, p[2] - z), p[1]) for p in book['floors']['f_f1']['trace'])[1]

    def land(r, t, tag):  # 턱의 t에서 왼쪽으로 걸어 나가 떨어진 뒤 벼랑에 붙어 되오르려 한다. 가장자리에서 3.7 m쯤에 내려앉는다
        (x, _, z), yaw = r.over('f_f19', t, 4.4)
        return r.fall((x, level(x, z), z), f'{tag}_land').press(tag, yaw - 90)

    # 끝까지 가서 내려다보고 돌아선다. 마른 골을 되올라 성문 앞 터에 선다
    r = rim(rim(corner(), .3, 'dry_in'), .5, 'dry_mid').floor('f_f19', .5, 1, **AHEAD)
    r.hold('dry_end').look('dry_end_down', r.yaw + 60).floor('f_f19', 1, 0, **AHEAD).hold('dry_turned').floor('f_f11', 1, 0, **AHEAD)
    r.go(-180, 126.8, -288, **AHEAD).hold('dry_home').save('f-dry-turn')

    # 턱이 꺾이는 줄 모르고 골에서 그대로 달려 나간 사람. 들머리에 떨어져 들어온 문으로 나간다
    r = gully()
    (x, _, z), yaw = r.on('f_f11', 1)
    x, z = x - 10.5 * sin(radians(yaw)), z - 10.5 * cos(radians(yaw))
    r.fall((x, level(x, z), z), 'dry_fall_land', run=True, **AHEAD).press('dry_fall', yaw + 180)
    r.floor('f_f1', at.near('f_f1', -56, 20), back, **AHEAD).hold('dry_out').save('f-dry-fall-ef')

    # 턱의 가운데서 걸어 나가 떨어진 뒤 본길로 처음부터 다시 오른다
    r = land(rim(corner(), .45, 'dry_mid'), .45, 'dry_fall')
    r.floor('f_f1', at.near('f_f1', -51.5, 26.1), 1, **AHEAD).go(0, 30, -138, **AHEAD).hold('dry_first').floor('f_f5', **AHEAD).floor('f_f6', **AHEAD)
    r.floor('f_f4', **AHEAD).go(-180, 126.8, -288, **AHEAD).hold('dry_again').save('f-dry-fall-main')

    # 턱의 끝에서 떨어진 뒤 안골로 질러 오른다
    r = corner().floor('f_f19', 0, .92, **AHEAD)
    r = land(r.hold('dry_end'), .92, 'dry_fall').floor('f_f1', at.near('f_f1', -44, 32.7), at.near('f_f1', -58, -6), **AHEAD).hold('dry_mouth_inner')
    r.floor('f_f13', **AHEAD).go(-76, 46.4, -126, **AHEAD).hold('dry_basin').floor('f_f14', **AHEAD).climb('f_w4', ['p1', 'p2', 'p3'])
    r.floor('f_f15', **AHEAD).floor('f_f4', **AHEAD).go(-180, 126.8, -288, **AHEAD).hold('dry_again').save('f-dry-fall-inner')

    # 굽이의 안부에서 단을 내려다보고 뛰어내린 뒤, 벼랑에 붙어 보고 품으로 나온다
    r = upper_f(book).floor('f_f11', 0, .575, **AHEAD).hold('saddle_fork').floor('f_f17', .1, .93, **AHEAD)
    r.hold('saddle_lip').tilt(-32).hold('saddle_lip_32', ticks=14).tilt(-8)
    r.fall((-111, 52.6, -116), 'saddle_land').press('saddle', r.yaw + 180)
    r.go(-108, 52.7, -128, **AHEAD).use('f_gotgam3').go(-107, 52.8, -136, **AHEAD).floor('f_f18', 1, 0, **AHEAD).go(-76, 46.4, -126, **AHEAD).hold('saddle_basin')
    r.floor('f_f13', 1, 0, **AHEAD).floor('f_f1', at.near('f_f1', -58, -6), back, **AHEAD).hold('saddle_out').save('f-saddle-fall', collect=True)


def plans_e(book):
    at = Route(book, 'DE', (0, 0), 28.0)
    rail, bend, down = at.near('e_f3', -42.4, -79), at.near('e_f3', -41, -88), at.near('e_f14', 52, -132)
    before, past = at.near('e_f16', -17, 178), at.near('e_f16', -47, 177)

    def low():
        return Route(book, 'DE', (72, 268), 28.0).hold('e_entry', ticks=26).floor('e_f1', .17, .82, **AHEAD)

    # 큰 벽의 가운데 줄에서 산삼 턱을 들러 꼭대기로 나간다. 난간에서 돌과 세 번째 터를 찾고, 너럭과 내려가는 길을 지나 거기까지 간다.
    # 돌아올 때는 터벽과 너럭, 난간을 거꾸로 지나 큰 벽을 내려간다
    r = low().floor('e_f1', .82, 1, **AHEAD).go(10, 33.6, 134, **AHEAD).floor('e_f2', **AHEAD).go(-100, 61.65, 27, **AHEAD).hold('e_arena2')
    r.climb('e_w1', ['p6', 'p7', 'p16'], rim=False).use('e_loot1', r=1.3).hold('e_sansam').onward('e_w1', 'p16', ['p9', 'p10'])
    r.look('e_top_out', r.yaw + 180, (0, -24)).go(-111, 159, -25.5, **AHEAD).go(-103, 159, -32, **AHEAD).hold('e_top_way')
    r.floor('e_f3', 0, rail, **AHEAD).hold('e_rail_in').tilt(-8).go(-37.8, 163.3, -78, run=False)
    r.look('e_rail_stone', r.toward(24.5, -27.3)).look('e_rail_a3', r.toward(67, -103.75)).look('e_rail_maru', r.toward(-1, -119), (-8,))
    r.floor('e_f3', rail, bend, **AHEAD).floor('e_f13', 0, .55, **AHEAD).hold('e_maru_way').floor('e_f13', .55, 1, **AHEAD).go(10, 147.8, -113, **AHEAD).hold('e_maru')
    r.floor('e_f14', 0, down, **AHEAD).look('e_down_a3', r.toward(67, -103.75), (-8, -24)).floor('e_f14', down, 1, **AHEAD).go(67, 126, -108, **AHEAD).hold('e_arena3')
    r.climb('e_w6', ['p1']).go(20, 147.4, -112, **AHEAD).hold('e_maru_back').floor('e_f13', 1, 0, **AHEAD).go(-41, 164, -88, **AHEAD).floor('e_f3', bend, rail, **AHEAD).hold('e_rail_back')
    r.floor('e_f3', rail, 0, **AHEAD).go(-103, 159, -32, **AHEAD).go(-111, 159, -25.5, **AHEAD).hold('e_top_back').descend('e_w1', 44, 3)
    r.go(-102, 62, 12, **AHEAD).hold('e_arena2_back').save('e-wall', collect=True)

    # 서편 골의 어깨바위를 돌아 층층 턱을 올라 두 보상을 줍고 산허리길로 두 번째 터에 내려선다. 거기서 같은 길로 문까지 돌아온다
    r = low().hold('e_gully_fork').floor('e_f16', 0, before, **AHEAD).hold('e_rock8_in').floor('e_f16', before, past, **AHEAD).hold('e_rock8_by')
    r.floor('e_f16', past, 1, **AHEAD).go(-101, 43.6, 171, **AHEAD).hold('e_basin')
    r.climb('e_w4', ['p1']).use('e_loot6', r=1.3).hold('e_loot6').look('e_loot6_back', degrees(atan2(-143 + 129, 188.5 - 181)), (0,))
    r.climb('e_w5', ['p1'], rim=False).use('e_loot7', r=1.3).hold('e_loot7').top('e_w5', 'p1').go(-168, 76.6, 168, **AHEAD).hold('e_tier2')
    r.floor('e_f18', **AHEAD).hold('e_shelf_end').floor('e_f17', .8, 1, **AHEAD).go(-108, 62, 22, **AHEAD).hold('e_arena2')
    r.go(-112, 62, 26, **AHEAD).floor('e_f17', .97, .81, **AHEAD).floor('e_f18', 1, 0, **AHEAD).go(-168, 76.6, 174, **AHEAD).hold('e_tier2_back')
    r.descend('e_w5', 24, 1).hold('e_tier1_back').descend('e_w4', 11, 1).go(-101, 43.6, 171, **AHEAD).hold('e_basin_back')
    r.floor('e_f16', 1, past, **AHEAD).hold('e_rock8_out').floor('e_f16', past, 0, **AHEAD).hold('e_gully_out').floor('e_f1', .8, .17, **AHEAD).hold('e_home')
    r.save('e-tiers', collect=True)


def along(at, key, a, b, step):
    """길 key의 a에서 b까지 step m마다 한 자리. 고도는 조사 격자에서 읽는다."""
    trace = at.book['floors'][key]['trace']
    count = max(1, round((b - a) * sum(hypot(q[0] - p[0], q[2] - p[2]) for p, q in zip(trace, trace[1:])) / step))
    out = []
    for n in range(count + 1):
        (x, _, z), _ = at.on(key, a + (b - a) * n / count)
        out.append([round(x, 2), None, round(z, 2)])
    return out


def spots(*rows):
    return dict(lift=0.5, at=[[x, None, z] for x, z in rows])


def perch(at, wall, key):
    """벽의 턱 윗면 앞쪽"""
    u, y = at.ledge(wall, key)
    x, _, z, _ = at.spot(wall, u, -1.6)
    return dict(lift=0, at=[[round(x, 2), round(y + 0.5, 2), round(z, 2)]])


def loot(at, key):
    row = at.book['props'][key]
    if 'on' in row:
        return perch(at, *row['on'].rsplit('_', 1))
    x, y, z = row['pos']
    return dict(lift=0, at=[[x, round(y + 0.35, 2), z]])


def crest(at, key):
    x, y, z, _ = at.book['solids'][key]['at'][0]
    return dict(lift=0, at=[[x, round(y + at.book['solids'][key]['size'][1], 2), z]])


def goals_f(book):
    """watch.gd가 틱마다 볼 자리. 고도를 비운 자리는 조사 격자의 땅에서 0.5 m 올린다."""
    at = Route(book, 'EF', (0, 0))
    mouth, bend = at.near('f_f1', -58, -6), at.near('f_f1', -36, 42)
    # 실제로 내려앉은 두 줄. 떨어뜨려 잰 첫 접촉점이 걸음은 가장자리에서 3.7 m, 달리기는 5.9 m 바깥이었다(foot.py)
    strip = [at.over('f_f19', .05 + .15 * n, out)[0] for n in range(7) for out in (3.7, 5.9)]
    return {
        '약초': loot(at, 'f_herb4'),
        '표지 바위': crest(at, 'f_rock7'),
        '약초 길': dict(lift=0.4, at=along(at, 'f_f26', .1, .9, 6) if 'f_f26' in book['floors'] else []),
        '볕골 바닥': dict(lift=0.5, at=along(at, 'f_f21', .02, .98, 12)),
        '볕골 벽 발치': spots((84.5, -57), (88.5, -64), (94, -72)),
        '볕골 고개': spots((119.6, -75.1), (129.2, -85.2), (134.4, -98.1)),
        '착지면': dict(lift=0.3, at=[[round(x, 2), None, round(z, 2)] for x, _, z in strip]),
        '아래 길 남쪽': dict(lift=0.5, at=along(at, 'f_f1', at.near('f_f1', -50, 94), bend, 9)),
        '다시 오를 길': dict(lift=0.5, at=along(at, 'f_f1', mouth, at.near('f_f1', -20, -50), 8)),
        '안골 어귀': spots((-59.5, -11), (-62, -20)),
        '돌아설 길': dict(lift=0.5, at=along(at, 'f_f11', at.near('f_f11', -97, 7), 1, 5)),
        '바위턱': dict(lift=0.5, at=along(at, 'f_f19', 0, 1, 6)),
        '단': dict(spots((-111, -116), (-108, -125), (-106, -133), (-104, -118), (-112, -122)), lift=0.3),
        '품': spots((-90, -122), (-76, -128), (-66, -120), (-84, -138), (-70, -140)),
        '물이 드는 틈': dict(lift=0.3, at=along(at, 'f_f24', 0, .06, 3) if 'f_f24' in book['floors'] else [[-77.5, None, -365], [-77.2, None, -368]]),
        '물길': dict(lift=0.2, at=along(at, 'f_f24' if 'f_f24' in book['floors'] else 'f_f9', .1, 1, 14)),
        '물이 빠지는 틈': dict(lift=0.6, at=[[-224, None, -335.4], [-226, None, -335]]),
        '다리 밑 마른 길': dict(lift=0.5, at=along(at, 'f_f9', .1, 1, 14)),
        '돌 2': dict(lift=0, at=[[-50, 123.6, -360.5]]),
        '맵 끝': dict(lift=1, at=[[-294, None, -270], [-289, None, -273], [-285, None, -276.5]]),
    }


def goals_e(book):
    """산삼 턱까지의 줄, 꼭대기의 길, 돌과 터, 층층 턱의 보상과 돌아갈 길"""
    at = Route(book, 'DE', (0, 0), 28.0)

    def edge(wall, *us):  # 벽마루
        return dict(lift=0, at=[[round(x, 2), round(y + 0.4, 2), round(z, 2)] for x, y, z, _ in (at.spot(wall, u, 0.6) for u in us)])
    return {
        '산삼 턱 p16': loot(at, 'e_loot1'), '턱 p7': perch(at, 'e_w1', 'p7'), '턱 p9': perch(at, 'e_w1', 'p9'), '턱 p10': perch(at, 'e_w1', 'p10'),
        '큰 벽 꼭대기': edge('e_w1', 14, 54, 69),
        '돌': loot(at, 'e_stone1'), '선돌': crest(at, 'e_rock7'),
        '난간': spots((-46, -62), (-42.4, -79), (-40, -90)),
        '너럭길': dict(lift=0.5, at=along(at, 'e_f13', 0, 1, 9)),
        '너럭': spots((4, -112), (10, -106), (16, -112), (24, -106), (28, -116)),
        '내려갈 길': dict(lift=0.5, at=along(at, 'e_f14', 0, 1, 10)),
        '세 번째 터': spots((67, -103.75), (58, -96), (76, -96), (76, -112), (58, -112)),
        '두 번째 터': spots((-102, 10), (-112, 20), (-90, 20), (-88, 0), (-110, -4)),
        '어깨바위': crest(at, 'e_rock8'), '서편 골': dict(lift=0.5, at=along(at, 'e_f16', 0, 1, 12)),
        '다락터': spots((-101, 171), (-112, 162), (-112, 182), (-88, 162), (-88, 182)),
        '층층 벽마루': dict(lift=0, at=edge('e_w4', 11, 26)['at'] + edge('e_w5', 9.5, 24)['at']),
        '곶감': loot(at, 'e_loot6'), '약초': loot(at, 'e_loot7'),
        '아래 턱에서 내려갈 자리': edge('e_w4', 8, 11, 14),
        '산허리길': dict(lift=0.5, at=along(at, 'e_f18', 0, 1, 12)),
    }


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--survey', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--maps', nargs='+', required=True)
    p.add_argument('--into', type=Path, default=HERE, help='고치기 전 지형의 계획은 저장소 밖에 따로 적는다')
    args = p.parse_args()
    Route.into = args.into
    for key in args.maps:
        book = json.loads((args.survey / f'{key}.json').read_text())
        globals()['plans_' + key](book)
        see = globals()['goals_' + key](book)
        path = args.into / 'watch' / f'{key}.json'
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(see, ensure_ascii=False) + '\n', encoding='utf-8')
        print(path.name, {k: len(v['at']) for k, v in see.items()})


if __name__ == '__main__':
    main()
