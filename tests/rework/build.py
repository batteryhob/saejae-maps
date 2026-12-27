"""새로 난 길을 도는 패드 입력 계획을 적는다. 결과는 plans/에 두고 tests/spring/qa-travel/play.py가 그대로 읽는다.

등반 입력은 봄 계획과 같은 규칙이다. 턱 사이는 스틱을 0.92/0.392로 기울여 옆으로 1.29 m/s, 위로 0.63 m/s 옮긴 뒤 곧장 오른다.
"""
import argparse
import json
from math import atan2, degrees, hypot
from pathlib import Path

HERE = Path(__file__).resolve().parent
SIDE = 1.4 * 0.92 / 60  # 틱마다 옆으로 가는 거리
ENTRY = {'EF': -29.0}  # 도착할 때 보는 방향


class Route:
    def __init__(self, book, entry, at, yaw=None):
        self.book, self.entry, self.steps = book, entry, []
        self.x, self.z = at
        self.yaw = ENTRY[entry] if yaw is None else yaw

    def hold(self, sample=None, ticks=20, hold=None, **want):
        step = dict(op='hold', ticks=ticks)
        if hold:
            step['hold'] = hold
        if sample:
            step['sample'] = sample
        if want:
            step['want'] = want
        self.steps.append(step)
        return self

    def floor(self, key, a=0.0, b=1.0, **extra):
        self.steps.append(dict(op='floor', id=key, **{'from': a, 'to': b}, **extra))
        return self

    def near(self, key, x, z):
        """길 위에서 (x, z)에 가장 가까운 자리를 길이의 비율로 준다."""
        trace, run, best = self.book['floors'][key]['trace'], 0.0, (1e9, 0.0)
        marks = [0.0]
        for a, b in zip(trace, trace[1:]):
            marks.append(marks[-1] + hypot(b[0] - a[0], b[2] - a[2]))
        for p, run in zip(trace, marks):
            best = min(best, (hypot(p[0] - x, p[2] - z), run / marks[-1]))
        return round(best[1], 3)

    def go(self, x, y, z, r=0.32, run=True, **extra):
        self.steps.append(dict(op='go', at=[round(x, 2), round(y, 2), round(z, 2)], r=r, run=run, **extra))
        return self

    def use(self, key, r=1.15, **want):
        step = dict(op='use', id=key, run=False, r=r)
        if want:
            step['want'] = want
        self.steps.append(step)
        return self

    def add(self, *steps):
        self.steps += steps
        return self

    def face(self, yaw):
        """오른쪽 스틱을 끝까지 민 틱 수로 시점을 돌린다. 카메라의 가감속 때문에 1.8틱이 더 든다."""
        turn = (yaw - self.yaw + 180) % 360 - 180
        if abs(turn) > 4:
            self.hold(ticks=max(2, round(abs(turn) / (170 / 60) + 1.8)), hold={'look_left' if turn > 0 else 'look_right': 1.0})
            self.hold(ticks=12)
        self.yaw = yaw
        return self

    def spot(self, wall, u, behind):
        """벽선에서 u만큼 간 자리와 벽을 마주 보는 방향. behind가 음수면 벽 앞이다."""
        line, left = self.book['walls'][wall]['line'], u
        for a, b in zip(line, line[1:]):
            long = hypot(b[0] - a[0], b[1] - a[1])
            if left <= long or b is line[-1]:
                dx, dz = (b[0] - a[0]) / long, (b[1] - a[1]) / long
                t = left / long
                foot, top = a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
                return (a[0] + dx * left + dz * behind, foot if behind <= 0 else top, a[1] + dz * left - dx * behind,
                        degrees(atan2(-dz, dx)))
            left -= long

    def ledge(self, wall, key):
        for rid, u, y in self.book['walls'][wall]['relief']:
            if rid == f'{wall}_{key}':
                return u, y

    def climb(self, wall, ways, look=True, rim=True):
        """첫 턱 밑에서 붙어 ways의 턱마다 쉬고, rim이면 꼭대기까지 오른다."""
        u, _ = self.ledge(wall, ways[0])
        x, y, z, yaw = self.spot(wall, u, -2.4)
        self.go(x, y, z, r=0.1, run=False).hold(ticks=16).face(yaw).hold(f'{wall}_base')
        if look:
            self.hold(ticks=37, hold={'look_up': 1.0}).hold(f'{wall}_up', ticks=24)
            self.hold(ticks=36, hold={'look_down': 1.0}).hold(ticks=23)
        steps, last = [], u
        for n, key in enumerate(ways):
            u, _ = self.ledge(wall, key)
            steps.append(dict(name=f'grip-{key}', ticks=170, hold={'move_forward': 1.0}, until='climb'))
            if abs(u - last) > 0.4:
                steps.append(dict(name=f'aim-{key}', ticks=round(abs(u - last) / SIDE),
                                  hold={'move_right' if u > last else 'move_left': 0.92, 'move_forward': 0.392}, expect='climb'))
            steps.append(dict(name=key, ticks=1120, hold={'move_forward': 1.0}, until='ground'))
            steps.append(dict(name=f'rest-{key}', ticks=181, expect='ground'))
            last = u
        if rim:
            steps += [dict(name='grip-rim', ticks=170, hold={'move_forward': 1.0}, until='climb'),
                      dict(name='rim', ticks=1120, hold={'move_forward': 1.0}, until='ground'),
                      dict(name='rest-rim', ticks=181, expect='ground')]
        self.steps.append(dict(op='climb', wall=wall, steps=steps, limit=12000))
        self.yaw = self.spot(wall, last, 0)[3]
        self.hold(f'{wall}_rim' if rim else f'{wall}_{ways[-1]}', ticks=23, state='ground')
        return self

    def top(self, wall, key):
        """턱에 선 채로 마지막 구간을 올라 꼭대기에 선다."""
        self.face(self.spot(wall, self.ledge(wall, key)[0], 0)[3])
        steps = [dict(name='grip-rim', ticks=170, hold={'move_forward': 1.0}, until='climb'),
                 dict(name='rim', ticks=1120, hold={'move_forward': 1.0}, until='ground'),
                 dict(name='rest-rim', ticks=181, expect='ground')]
        self.steps.append(dict(op='climb', wall=wall, steps=steps, limit=6000))
        return self.hold(f'{wall}_rim', ticks=23, state='ground')

    def descend(self, wall, u, rests):
        """꼭대기에서 바깥을 보고 내려서 rests의 턱 수만큼 쉬며 발치까지 내려간다."""
        x, y, z, yaw = self.spot(wall, u, 2.2)
        self.go(x, y, z, r=0.1, run=False).hold(ticks=19).face(yaw + 180).hold(f'{wall}_brow')
        steps = [dict(name='turn-over', ticks=190, hold={'move_forward': 1.0}, until='climb'),
                 dict(name='settle', ticks=52, expect='climb')]
        for n in range(rests):
            steps += [dict(name=f'down-{n + 1}', ticks=1400, hold={'move_back': 1.0}, until='ground'),
                      dict(name=f'recover-{n + 1}', ticks=183, expect='ground'),
                      dict(name=f'over-{n + 1}', ticks=180, hold={'move_back': 1.0}, until='climb')]
        steps += [dict(name='down-foot', ticks=1600, hold={'move_back': 1.0}, until='ground'),
                  dict(name='base', ticks=180, expect='ground')]
        self.steps.append(dict(op='climb', wall=wall, steps=steps, limit=9000))
        self.yaw = yaw
        return self.hold(f'{wall}_below', state='ground')

    def save(self, name, collect=False, **extra):
        run = dict(start='map', map=self.book['id'], entry=self.entry, steps=self.steps, portals=[], no_prayer=True,
                   no_collection=not collect)
        run.update(extra)
        path = HERE / 'plans' / f'{name}.json'
        path.parent.mkdir(exist_ok=True)
        path.write_text(json.dumps({'runs': [run]}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(path.name, len(self.steps))


def borrow(name, last):
    """tests/plans에 있는 계획의 앞부분. 벽을 오르는 입력을 다시 쓰지 않으려고 빌린다."""
    return json.loads((HERE.parent / 'plans' / f'{name}.json').read_text())['runs'][0]['steps'][:last]


def plans_a(book):
    def climbed(name, last, at):  # 큰벼루를 오르는 기존 입력. 뒤는 여기서 잇는다
        r = Route(book, 'start', at, 50.0)
        return r.add(*borrow(name, last))

    def leave(r, a):  # 고갯길을 올라 문을 넘는다
        r.floor('a_f16', a, .98).floor('a_f22', 0, .62)
        return r.add(dict(op='portal', id='AB', to='b')).hold(ticks=25)

    col = Route(book, 'start', (0, 0), 0.0)
    fork, foot = col.near('a_f15', 55.6, -68.4), col.near('a_f16', 49.6, -138.2)
    gate, west = col.near('a_f16', 38, -141), col.near('a_f15', -9, -57)

    def yard(r):  # 품길로 내려가 어깨 마당 한가운데까지
        r.floor('a_f27').hold('a_hollow_foot')
        return r.go(30, 36.7, -141.5).go(20, 36.5, -141).hold('a_arena3', ticks=26)

    # 왼쪽으로 오른 사람이 곶감을 줍고 품길로 어깨 마당과 장인을 들러 문으로 간다
    r = climbed('high-left', 7, (-5, -48)).hold('a_rim', ticks=20).use('a_loot4', r=0.9)
    r.floor('a_f15', west, fork).hold('a_col')
    yard(r).go(33.5, 36.2, -132).floor('a_f12', 1, 0).use('a_artisan', r=0.85, pieces=dict(a_artisan='met')).go(27, 29.5, -107)
    r.floor('a_f12', .05, 1).go(30, 36.8, -141.5)
    leave(r, gate).save('a-hollow-artisan', collect=True, portals=['a>AB>b'])

    # 같은 사람이 품길로 어깨 마당만 지나 문으로 간다
    r = climbed('high-left', 7, (-5, -48)).floor('a_f15', .97, fork).hold('a_col')
    leave(yard(r).go(30, 36.8, -141.5), gate).save('a-hollow-yard', portals=['a>AB>b'])

    # 거꾸로. 문에서 내려온 사람이 품길을 올라 정상의 곶감을 줍고 등줄기길로 되돌아온다
    r = Route(book, 'AB', (224, -267), 123.0).hold('a_entry', ticks=26).floor('a_f22', .62, 0).floor('a_f16', .98, foot)
    r.floor('a_f27', 1, 0).hold('a_col').floor('a_f15', fork, west).use('a_loot4', r=0.9).hold('a_rim_loot')
    r.floor('a_f15', west, 0).hold('a_junction').save('a-hollow-up', collect=True)

    # 아래 길로 온 사람이 어깨 마당에서 품길로 올라갔다가 되돌아선다
    r = Route(book, 'AB', (224, -267), 123.0).hold('a_entry', ticks=26).floor('a_f22', .62, 0).floor('a_f16', .98, gate)
    r.go(20, 36.5, -141).hold('a_arena3', ticks=26).go(38, 37, -141).floor('a_f16', gate, foot).floor('a_f27', 1, 0).hold('a_col')
    r.floor('a_f27', 0, 1).hold('a_hollow_foot').go(20, 36.5, -141).hold('a_arena3', ticks=26).save('a-hollow-turn')


def plans_b(book):
    slow = dict(run=False)

    def carried():  # 여우를 찾고 누운골 끝에서 둘째 돌을 드는 기존 입력
        return Route(book, 'AB', (2.2, 24), -13.0).add(*borrow('b-return', 14))

    def ledge(r):  # 돌을 든 채 등길, 너럭, 벼랑턱을 지나 속마당 끝의 산삼까지
        r.floor('b_f13', 1, 0, **slow).floor('b_f15', 0, 1, **slow).add(dict(op='bridge', id='b_l1', run=False))
        r.floor('b_f16', 0, 1, **slow).hold('b_ledge_end').go(3.8, 36.5, -252, run=False).use('b_loot5', carried='b_stone2')
        return r.go(3.8, 36.5, -246, run=False).hold('b_yard', carried='b_stone2')

    def stack(r, a):
        r.floor('b_f8', a, .82).go(143.3, 93.7, -436.2)
        return r.use('b_plinth', r=.85, stacked=1, carried='')

    mid = Route(book, 'AB', (0, 0), 0.0).near('b_f4', 4, -237.7)
    # 동쪽 가지로 나가 산등 길로 간다. 다음은 서쪽 가지로 나가 건널섬과 합수머리를 지난다
    r = ledge(carried()).floor('b_f4', mid, 1).hold('b_east').floor('b_f3', .624, .796).floor('b_f17')
    stack(r, .3715).save('b-yard-east', collect=True)
    r = ledge(carried()).floor('b_f4', mid, 0).hold('b_west').floor('b_f2', .5675, 1)
    stack(r, 0).save('b-yard-west', collect=True)

    # 돌 없이 건널섬에서 맞틈으로 들어가 산삼을 줍고, 벼랑턱을 거꾸로 올라 누운골 끝으로 나온다
    r = Route(book, 'AB', (2.2, 24), -13.0).hold(ticks=25).floor('b_f1', .15, 1).floor('b_f2', 0, .5675).floor('b_f4', 0, mid)
    r.hold('b_yard').go(3.8, 36.5, -252).use('b_loot5').go(3.8, 36.5, -246).hold('b_yard_back').go(10, 36.6, -233)
    r.floor('b_f16', 1, 0, **slow).add(dict(op='bridge', id='b_l1', run=False, reverse=True)).floor('b_f15', 1, 0, **slow)
    r.hold('b_ridge_back').save('b-yard-back', collect=True)


def plans_c(book):
    at = Route(book, 'BC', (0, 0), 0.0)
    slab, notch, fork = at.near('c_f2', -39, -213), at.near('c_f4', -3, -222.5), at.near('c_f1', 26, -147.5)

    def start():
        return Route(book, 'BC', (0, 0), 0.0).hold('c_entry', ticks=25).floor('c_f1', .052, fork).hold('c_fork')

    def across(r, back=False):  # 빠진 이 자리. 서쪽 골에서 등길로 건넌다. back이면 등길에서 서쪽 골로 건넌다
        line = [(-28, 37.6, -213.5), (-12, 36.6, -216.5)]
        for p in reversed(line) if back else line:
            r.go(*p)
        return r

    # 어귀 비탈로 들어 등길을 오르다 빠진 이 자리에서 싸움터로 건너간다. 싸운 뒤 되짚어 등길로 올라 마당벽을 탄다
    r = start().floor('c_f26').hold('c_q').floor('c_f4', .04, notch).hold('c_notch')
    across(r, True).floor('c_f2', slab, 1).go(-47, 46.8, -250).hold('c_arena3', ticks=26)
    across(r.floor('c_f2', 1, slab)).floor('c_f4', notch, .97).go(-14, 73.5, -322).hold('c_yard')
    r.climb('c_w3', ['p1']).floor('c_f6').floor('c_f5', at.near('c_f5', 26, -328.5), .97).hold('c_pass').save('c-gap-yard')

    # 갈래와 서쪽 골로 싸움터에 간 사람이 등길 쪽으로 건너 어귀 비탈로 들머리까지 돌아간다
    r = start().floor('c_f1', fork, .73).floor('c_f24').floor('c_f2', .15, 1).go(-47, 46.8, -250).hold('c_arena3', ticks=26)
    across(r.floor('c_f2', 1, slab)).hold('c_notch').floor('c_f4', notch, .04).hold('c_q_back')
    r.floor('c_f26', 1, 0).floor('c_f1', fork, .052).hold('c_entry_back').save('c-gap-home')

    # 관문까지 간 사람이 서쪽 골을 내려온다. 싸움터를 지나 빠진 이 자리로 건너고 같은 어귀로 나온다
    r = start().floor('c_f1', fork, .73).floor('c_f24').floor('c_f2', .15, 1).floor('c_f3').floor('c_f13', .06, .95).hold('c_gate')
    r.floor('c_f13', .95, .06).hold('c_pass_back').floor('c_f3', 1, 0).go(-47, 46.8, -250).hold('c_arena3', ticks=26)
    across(r.floor('c_f2', 1, slab)).hold('c_notch').floor('c_f4', notch, .04).hold('c_q_back')
    r.floor('c_f26', 1, 0).floor('c_f1', fork, .052).hold('c_entry_back').save('c-west-home')


def plans_d(book):
    at = Route(book, 'start', (0, 0), 38.0)
    bend, ford, fork = at.near('d_f1', 63, 216.5), at.near('d_f1', 8, 142), at.near('d_f1', -27, 124)
    mouth, cross, gully = at.near('d_s2', 4, 232), at.near('d_s2', 8, 142), at.near('d_s2', -26, 186)
    den, hang, lane = at.near('d_f8', -90, 156), at.near('d_f5', -84, 104), at.near('d_f5', -63, 107)
    north, foot, brow = at.near('d_f1', -44, 96), at.near('d_f2', -32, 2), at.near('d_f13', -49.5, -28)
    corner, before, past = at.near('d_f13', -38, -53), at.near('d_f13', -31, -60.5), at.near('d_f13', -15.5, -78)

    def start():
        return Route(book, 'start', (0, 0), 38.0).hold('d_entry', ticks=24)

    def neck(r):  # 물굽이 목으로 들어 아랫물길 끝의 약초를 줍는다
        r.floor('d_f1', .02, bend).hold('d_bend').floor('d_f12').hold('d_neck')
        return r.floor('d_s2', mouth, .953).use('d_loot3')

    def yard(r):  # 너럭 한가운데
        return r.go(-5, 28.9, 30).hold('d_yard')

    # 약초에서 물길을 거슬러 여우골에서 여우를 찾고, 지류로 올라 갈림목 바위 북쪽으로 본길에 든다
    r = neck(start()).floor('d_s2', .978, gully).floor('d_f8', 0, den).use('d_fox1', pins=['d_midboss', 'd_stone1'])
    r.hold('d_fox').floor('d_f8', den, 1).hold('d_trib').floor('d_f5', hang, 1).hold('d_fork_north').floor('d_f1', north, 1)
    yard(r).save('d-neck-fox', collect=True)

    # 약초에서 첫 여울까지 거슬러 동편 물길로 너럭에 들고, 물길 어귀의 약초를 지나 소로 오른다
    r = neck(start()).floor('d_s2', .978, cross).hold('d_ford').floor('d_s2', cross, 0).go(7, 29, 39).hold('d_yard_east')
    r.floor('d_s1', 1, .759).use('d_loot6').floor('d_s1', .725, 0).hold('d_pool').save('d-neck-ford', collect=True)

    # 거꾸로. 본길로 여울까지 간 사람이 물길을 내려 목으로 나와 들머리로 돌아간다
    r = start().floor('d_f1', .02, ford).hold('d_ford').floor('d_s2', cross, .953).use('d_loot3').floor('d_s2', .978, mouth)
    r.floor('d_f12', 1, 0).hold('d_bend_back').floor('d_f1', bend, .02).hold('d_entry_back').save('d-neck-back', collect=True)

    # 여울을 건너 갈림목 바위 남쪽으로 돌아 지류를 오른다. 고개 싸움터에서 내려와 바위 북쪽으로 되돌아온다
    r = start().floor('d_f1', .02, ford).hold('d_ford').floor('d_f1', ford, fork).hold('d_fork_south')
    r.go(-38, 23, 122.5).go(-52, 25.4, 119).go(-60, 26.8, 108).floor('d_f5', lane, 0).go(-153, 84.1, -46).hold('d_arena2')
    r.floor('d_f5', 0, 1).hold('d_fork_north').floor('d_f1', north, ford).hold('d_ford_back').save('d-fork')

    def shelf(r):  # 허리벼랑 꼭대기에서 곶감을 줍고 무너진 바위를 골 쪽으로 돌아 소 앞마당까지
        r.go(-52, 52, -19).go(-52, 52, -25).floor('d_f13', brow, corner).use('d_loot8').hold('d_corner')
        r.floor('d_f13', corner, before).go(-21.3, 50.7, -63.8).go(-17, 50.4, -70.5).hold('d_round').floor('d_f13', past, 1)
        return r.go(-4, 48.4, -113).hold('d_pool')

    def west():
        return yard(start().floor('d_f1', .02, 1)).go(-17, 29.5, 22).floor('d_f2', 0, foot).hold('d_wall4_foot')

    # 너럭 서쪽 출구에서 허리벼랑을 올라 허리길로 소에 든다. 다음은 오른쪽 턱으로 오르는 같은 길이다
    shelf(west().climb('d_w4', ['p1'])).save('d-shelf-left', collect=True)
    shelf(west().climb('d_w4', ['p2'], look=False)).save('d-shelf-right', collect=True)

    # 거꾸로. 물길로 소에 오른 사람이 허리길로 내려와 허리벼랑을 내린다
    r = start().floor('d_f1', .02, ford).floor('d_s2', cross, 0).go(7, 29, 39).floor('d_s1', 1, 0).go(-4, 48.4, -113).hold('d_pool')
    r.floor('d_f13', 1, past).go(-17, 50.4, -70.5).go(-21.3, 50.7, -63.8).hold('d_round_back').floor('d_f13', before, brow)
    r.go(-52, 52, -25).go(-52, 52, -19).descend('d_w4', 9, 1).floor('d_f2', foot, 0)
    yard(r).save('d-shelf-down')


def plans_f(book):
    def start():
        return Route(book, 'EF', (-50, 94)).hold('f_entry', ticks=24)

    def basin(r):  # 들머리 어귀에서 안골 품까지
        return r.floor('f_f1', .08, .475).hold('f_mouth').floor('f_f13').go(-76, 46.4, -126).hold('f_basin')

    def pass_on(r):  # 안부에서 고갯목을 지나 치마 앞까지
        return r.floor('f_f15').hold('f_pass').floor('f_f4', 0, .226).hold('f_skirt_here', ticks=23, focus='f_skirt')

    r = basin(start())
    r.floor('f_f14').hold('f_head').climb('f_w4', ['p1', 'p2', 'p3'])
    pass_on(r).save('f-valley-left')

    r = basin(start())
    r.floor('f_f14').hold('f_head').climb('f_w4', ['p4', 'p5', 'p6'])
    pass_on(r).save('f-valley-right')

    # 오른쪽 줄에서 홈 가까이의 약초를 줍고, 거기서 다시 올라 꼭대기로 나간다
    r = basin(start())
    r.go(-88, 47.6, -139).floor('f_f18').go(-105, 52.6, -121).hold('f_terrace').use('f_gotgam3')
    r.floor('f_f18', 1, 0).go(-76, 46.4, -132).floor('f_f14').climb('f_w4', ['p4', 'p7'], look=False, rim=False)
    r.use('f_herb3', r=1.3)
    r.save('f-valley-loot', collect=True)

    # 첫 터에서 틈으로 들어가 품을 보고 들머리로 나온다. 다음은 거꾸로다
    r = start().floor('f_f1', .08, 1).go(0, 30, -138).hold('f_arena1').go(-19, 30.1, -139.5)
    r.floor('f_f16').hold('f_slot_out').go(-76, 46.4, -126).hold('f_basin').floor('f_f13', 1, 0).floor('f_f1', .47, .081)
    r.hold('f_back_ef').save('f-slot-in')
    r = basin(start()).floor('f_f16', 1, 0).go(0, 30, -138).hold('f_arena1').save('f-slot-out')

    # 위에서 내려오는 길. 고갯목에서 안부로 되돌아 벽을 내려가고 품과 어귀를 지나 들머리로 간다
    walk = start().floor('f_f1', .08, 1).go(0, 30, -138).floor('f_f5').floor('f_f6').hold('f_pass')
    walk.floor('f_f15', 1, 0).descend('f_w4', 32, 2).go(-76, 110.2, -268).floor('f_f14', 1, 0).go(-76, 46.4, -126)
    walk.hold('f_basin').floor('f_f13', 1, 0).floor('f_f1', .47, .081).hold('f_back_ef').save('f-valley-down')

    def upper():  # 걷는 고리로 성문 앞 터까지
        r = start().floor('f_f1', .08, 1).go(0, 30, -138).hold('f_arena1').floor('f_f5').floor('f_f6').hold('f_pass')
        return r.floor('f_f4').go(-180, 126.8, -288).hold('f_arena2')

    # 마른 골의 안부에서 단으로 뛰어내려 곶감을 줍고 품과 어귀를 지나 들머리로 나온다
    r = upper().floor('f_f11', 0, .575).hold('f_saddle_fork').floor('f_f17', .1, .97).hold('f_saddle_lip')
    r.go(-111, 52.6, -116).hold('f_terrace').use('f_gotgam3').floor('f_f18', 1, 0).go(-76, 46.4, -126).hold('f_basin')
    r.floor('f_f13', 1, 0).floor('f_f1', .47, .081).hold('f_back_ef').save('f-saddle', collect=True)

    # 바위턱 끝까지 갔다가 되돌아선다. 다음은 같은 자리에서 뛰어내린다
    r = upper().floor('f_f11').hold('f_ledge_in').floor('f_f19').hold('f_ledge_end')
    r.floor('f_f19', 1, 0).floor('f_f11', 1, 0).go(-180, 126.8, -288).hold('f_back_p2').save('f-ledge-turn')
    r = upper().floor('f_f11').hold('f_ledge_in').floor('f_f19').hold('f_ledge_end').go(-41, 9.8, 38.5)
    r.hold('f_landed').floor('f_f1', .29, .081).hold('f_back_ef').save('f-ledge-drop')

    at = Route(book, 'EF', (0, 0))
    fork, bend = at.near('f_f1', -37, -27), at.near('f_f5', 99, -133)
    south, neck, brow = at.near('f_f21', 74.6, -2.6), at.near('f_f21', 97.2, -51.5), at.near('f_f23', 73.5, -64)

    def sunny():  # 여우 골 끝의 바위틈으로 볕골 어귀까지
        r = start().floor('f_f1', .08, fork).hold('f_fox_fork').floor('f_f7').use('f_fox1', pins=['f_stone1', 'f_stone2'])
        return r.floor('f_f20').hold('f_sunny_mouth')

    def home(r):  # 고리의 첫 굽이에서 첫 터까지
        return r.floor('f_f5', bend, 0).go(0, 30, -138).hold('f_arena1')

    def first():  # 본길로 첫 터까지
        return start().floor('f_f1', .08, 1).go(0, 30, -138).hold('f_arena1')

    # 여우를 찾은 사람이 바위틈으로 볕골에 들어 바위 뒤의 약초를 줍고, 비탈을 따라 고개로 올라 첫 터로 내려온다
    r = sunny().floor('f_f21', .05, south).go(85.5, 35.2, -5.5).go(92, 37.2, 1.5).go(97, 39.8, 6.8).use('f_herb4').hold('f_herb')
    r.go(105.5, 43.8, 8).go(108, 44.5, 1).go(109, 44, -14).go(106, 43.5, -27).go(98, 42.5, -33).go(93, 44.5, -43).floor('f_f21', neck, 1)
    home(r.hold('f_sunny_pass').floor('f_f22')).save('f-sunny-up', collect=True)

    # 첫 터에서 고개를 넘어 볕골을 내려오고 여우 골로 나와 들머리로 돌아간다
    r = first().floor('f_f5', 0, bend).hold('f_loop_bend').floor('f_f22', 1, 0).hold('f_sunny_pass').floor('f_f21', 1, .05)
    r.floor('f_f20', 1, 0).floor('f_f7', .93, 0).floor('f_f1', fork, .081).hold('f_back_ef').save('f-sunny-down')

    # 첫 터에서 보이는 벽을 올라 망바위에 서고, 볕골 쪽 벽으로 내려가 고개로 돌아온다
    r = first().floor('f_f5', 0, at.near('f_f5', 76, -126)).climb('f_w6', ['p1']).floor('f_f23', 1, .03).hold('f_nose')
    r.floor('f_f23', .03, brow).descend('f_w5', 8, 1).hold('f_sunny_mid').floor('f_f21', neck, 1).hold('f_sunny_pass')
    home(r.floor('f_f22')).save('f-lookout-out')

    # 볕골에서 망바위로 올라 고리 쪽 벽으로 내려간다. 첫 터까지 가장 짧은 줄이다
    r = sunny().floor('f_f21', .05, neck).climb('f_w5', ['p2']).floor('f_f23', brow, 1).hold('f_lookout_north')
    r.descend('f_w6', 9, 1).floor('f_f5', at.near('f_f5', 76, -126), 0).go(0, 30, -138).hold('f_arena1').save('f-lookout-in')

    # 벽의 오른쪽 줄. 젖은 자리에서 왼쪽 턱으로 넘어간다
    r = first().floor('f_f5', 0, at.near('f_f5', 60, -124.5)).climb('f_w6', ['p2', 'p3'], look=False).hold('f_lookout')
    r.save('f-lookout-right')

    # 안골 품의 차는 돌
    for target, name in (('f_dummy5', 'f-rock-3'), ('f_dummy6', 'f-rock-3-far')):
        r = start().floor('f_f1', .08, .475).floor('f_f13').go(-74.8, 45.4, -114).hold('f_basin_in', ticks=18)
        r.add(dict(op='rock_suite', id='f_kickrock3', target=target, map='f', limit=6500),
              {'op': 'assert', 'want': dict(map='f', state='ground', pieces=dict(f_kickrock3='set', f_dummy5='idle', f_dummy6='idle'))})
        r.save(name, minimum=dict(kickrock=5))


def plans_e(book):
    right = ['p11', 'p12', 'p13', 'p14', 'p15']  # 기존 e/main과 같은 줄

    def low():
        return Route(book, 'DE', (72, 268), 28.0).hold('e_entry', ticks=26).floor('e_f1', .17, .82)

    def high():
        return Route(book, 'EF', (-24, -246), -169.0).hold('e_top', ticks=26).floor('e_f8', .556, 0)

    def turn1(r):
        return r.floor('e_f1', .82, 1).go(10, 33.6, 134)

    def turn2(r):
        return turn1(r).floor('e_f2').go(-100, 61.65, 27).hold('e_arena2')

    def overlook(r):  # 벽 꼭대기에서 윗굽이의 쉬는 자리까지
        return r.floor('e_f3', 0, .36).hold('e_overlook')

    def leave(r):  # 기도굴 터에서 EF 어귀까지
        return r.go(-17.5, 178.6, -194).hold('e_prayer_yard').floor('e_f8', 0, .564).hold('e_ef')

    # 벽을 오른 사람이 새 길로 세 번째 전투터에 간다
    r = overlook(turn2(low()).climb('e_w1', right))
    r.floor('e_f13').go(10, 147.8, -113).hold('e_maru').floor('e_f14').go(67, 126, -108).hold('e_arena3').save('e-maru-a3')

    # 너럭에서 벽을 하나 더 올라 기도굴 뒤로 내려선다
    r = overlook(turn2(low()).climb('e_w1', right, look=False)).floor('e_f13').climb('e_w3', ['p1']).floor('e_f15', .22, 1)
    leave(r).save('e-maru-up')

    # 거꾸로. 기도굴에서 벽 둘을 내려가 세 번째 전투터에 선다
    r = high().go(-14, 178.4, -188).floor('e_f15', 1, .24).descend('e_w3', 9, 1).go(10, 147.8, -114).hold('e_maru')
    r.descend('e_w6', 13, 1).go(67, 126, -104).hold('e_arena3').save('e-maru-down')

    # 걷는 길로 온 사람이 세 번째 전투터에서 벽 둘을 골라 오른다
    r = turn1(low()).floor('e_f9', 1, 0).go(67, 126, -104).hold('e_arena3').climb('e_w6', ['p1'])
    r.climb('e_w3', ['p2']).use('e_loot5', r=1.3).floor('e_f15', .12, 1)
    leave(r).save('e-a3-up', collect=True)

    # 너럭에서 윗굽이로 되짚어 본길에 돌아온다
    r = high().go(-18, 178.5, -192).floor('e_f4', 0, .955).floor('e_f14', .96, 0).go(10, 147.8, -113).hold('e_maru')
    r.floor('e_f13', 1, 0).go(-41, 164, -88).hold('e_overlook_back').floor('e_f3', .43, 1).go(-19, 178.5, -192)
    r.hold('e_prayer_yard').save('e-maru-back')

    # 서편 골을 걸어 두 번째 전투터에 간다. 다음은 거꾸로다
    r = low().hold('e_west_fork').floor('e_f16').go(-101, 43.6, 171).hold('e_basin').floor('e_f17').go(-108, 62, 22)
    r.hold('e_arena2').save('e-west-walk')
    r = turn2(low()).go(-112, 62, 26).floor('e_f17', .97, 0).go(-101, 43.6, 171).hold('e_basin').floor('e_f16', 1, 0)
    r.floor('e_f1', .8, .17).hold('e_back_de').save('e-west-back')

    # 층층 턱을 올라 두 보상을 줍고 산허리길로 두 번째 전투터에 내려선다
    r = low().floor('e_f16').go(-108, 43.7, 171).hold('e_basin').climb('e_w4', ['p1']).use('e_loot6', r=1.3).hold('e_tier1')
    r.climb('e_w5', ['p1'], rim=False).use('e_loot7', r=1.3).top('e_w5', 'p1').go(-168, 76.6, 168).hold('e_tier2')
    r.floor('e_f18').hold('e_shelf_end').floor('e_f17', .8, 1).go(-108, 62, 22).hold('e_arena2').save('e-tiers-up', collect=True)

    # 산허리길로 올라가 턱 둘을 내려온다
    r = turn2(low()).go(-112, 62, 26).floor('e_f17', .97, .81).floor('e_f18', 1, 0).go(-168, 76.6, 174).hold('e_tier2')
    r.descend('e_w5', 24, 1).hold('e_tier1').descend('e_w4', 11, 1).go(-101, 43.6, 171).hold('e_basin').floor('e_f16', 1, 0)
    r.floor('e_f1', .8, .17).hold('e_back_de').save('e-tiers-down')

    # 돌을 든 채 터벽과 마루 벽을 올라 받침대에 쌓는다
    r = high().go(-18, 178.5, -192).floor('e_f4').go(68, 126, -104).floor('e_f6', 1, .28).floor('e_f12', 0, .84)
    r.use('e_stone1', carried='e_stone1', stacked=0).floor('e_f12', .93, 0).floor('e_f6', .28, 1).go(66, 126, -104)
    r.climb('e_w6', ['p1'], look=False).climb('e_w3', ['p1'], look=False).floor('e_f15', .22, 1).go(-18.5, 178.4, -187)
    r.use('e_plinth', carried='', stacked=1).hold('e_stacked').save('e-carry-maru', collect=True)

    # 새 전투터의 차는 돌
    for target, name in (('e_dummy7', 'e-rock-4'), ('e_dummy8', 'e-rock-4-far')):
        r = low().floor('e_f16').go(-86.5, 43.4, 170.6).hold('e_basin_in', ticks=18)
        r.add(dict(op='rock_suite', id='e_kick4', target=target, map='e', limit=6500),
              {'op': 'assert', 'want': dict(map='e', state='ground', pieces=dict(e_kick4='set', e_dummy7='idle', e_dummy8='idle'))})
        r.save(name, minimum=dict(kickrock=5))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--survey', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--maps', nargs='+', required=True)
    args = p.parse_args()
    for key in args.maps:
        globals()['plans_' + key](json.loads((args.survey / f'{key}.json').read_text()))


if __name__ == '__main__':
    main()
