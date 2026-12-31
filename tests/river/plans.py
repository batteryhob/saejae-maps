"""물길을 고친 자리를 도는 패드 입력 계획. 결과는 plans/에 두고 replay.py가 읽는다.

입력을 적는 방법은 tests/rework/build.py와 같다. 이전 계획은 그대로 두고 새 이름으로 적는다.

d-bank-dry    첫 여울에서 지류의 마른 길로 고개 싸움터까지 왕복
d-bank-wade   지류의 물 안으로 수원까지. 옛 정지 자리에서 버틴 뒤 나온다
d-bank-cross  지류의 마른 길과 물 사이를 여섯 번 넘나든다
d-bank-fox    여우골로 들어 지류, 합수목, 너럭으로
d-bank-hollow 고개 싸움터에서 내려와 여우골로
d-east-dry    동쪽 물가로 물벼랑 발치까지 왕복. 물을 건너지 않는다
d-fords       여울 아홉 곳을 모두 건넌다
d-pool        물벼랑 발치의 소로 들어 16방향으로 밀고 앞마당으로 나온다
d-south       남쪽 어귀의 바위까지 물 안으로 갔다가 돌아온다
d-south-jump  그 바위를 뛰어넘으려고 40번 달려 뛴다. 넘으면 돌아오지 못해 실패한다
d-head        본류의 수원까지 갔다가 물벼랑 위로 돌아온다. DE에서 걸어 내려간다
d-yard        너럭에서 차고 구른 뒤 들어온 길과 출구를 찾고, 동쪽 물가로 나갔다가 거꾸로 들어온다
d-rim         물벼랑을 오르자마자 돌아서서 내려온 골과 능선의 첫 굽이를 찾고 고갯길로 걸어 돌아온다
d-pace-*      시작에서 합수목까지 걷기(walk), 달리기(run), 돌아보며 달리기(look)
              앞의 셋은 걷는 동안 시점도 돌린다(eye). watch.py로 돌려야 하고 replay.py에서는 시점이 돌지 않는다
d-straight-*  동쪽 물가에서 스틱 하나로 40초를 달린다. 합격을 가리지 않고 어디서 서는지 읽는다
d-nook-low    아랫골의 막힌 자리마다 16방향으로 밀고 돌아온다
d-nook-high   물벼랑 위의 막힌 자리마다 16방향으로 밀고 돌아온다
d-nook-mid    동쪽 물가의 바위 코 두 곳에서 16방향으로 밀고, 비탈로 12번 뛰어오른 뒤 돌아온다
d-fork-y      rework/d-fork에서 5단계의 높이만 실제 땅에 맞춘 것. 6단계에서 d_boulder5에 막히는 것을 남긴다
d-fork-out    d-fork-y가 막힐 때까지의 스틱을 틱 그대로 다시 넣고, 그 자리에서 빠져나와 갔다가 돌아온다. --stuck이 있어야 적는다

python3 -B tests/river/plans.py --survey SURVEY --maps d --stuck DIR/river-d-fork-y
"""
import argparse
import gzip
import json
from math import atan2, cos, degrees, hypot, radians, sin
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
import build  # noqa: E402
from water import Site  # noqa: E402

PLANS = HERE / 'plans'


class Route(build.Route):
    def save(self, name, collect=False, **extra):
        run = dict(start='map', map=self.book['id'], entry=self.entry, steps=self.steps, portals=[], no_prayer=True,
                   no_collection=not collect)
        run.update(extra)
        path = PLANS / f'{name}.json'
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({'runs': [run]}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(path.name, len(self.steps))

    def along(self, key, a, b, side=0.0, every=6.0, run=True, r=0.6, sample=None):
        """바닥의 가운데 선에서 side만큼 왼쪽으로 비켜 a에서 b까지(길이의 비율) 점을 찍어 걷는다. 가운데가 막힌 물길에 쓴다."""
        trace, marks = self.book['floors'][key]['trace'], [0.0]
        for p, q in zip(trace, trace[1:]):
            marks.append(marks[-1] + hypot(q[0] - p[0], q[2] - p[2]))
        total, start, end = marks[-1], a * marks[-1], b * marks[-1]
        count = max(1, round(abs(end - start) / every))
        for k in range(count + 1):
            at = min(max(start + (end - start) * k / count, 0.0), total)
            n = next((i for i in range(1, len(marks)) if marks[i] >= at - 1e-9), len(marks) - 1)
            t = (at - marks[n - 1]) / ((marks[n] - marks[n - 1]) or 1.0)
            p, q = trace[n - 1], trace[n]
            long = hypot(q[0] - p[0], q[2] - p[2]) or 1.0
            left = ((q[2] - p[2]) / long, -(q[0] - p[0]) / long)
            self.go(p[0] + (q[0] - p[0]) * t + left[0] * side, p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t + left[1] * side,
                    r=r, run=run)
        return self.hold(sample) if sample else self

    def to(self, x, z, **extra):
        """땅의 높이를 격자에서 읽어 (x, z)로 간다."""
        return self.go(x, self.book['site'].height(x, z), z, **extra)

    def stick(self, bearing, ticks, run=True, sample=None, jump=False):
        """시점은 그대로 두고 bearing(시점과 같은 각도 규칙) 쪽으로 스틱만 민다. 시점은 self.yaw로 안다."""
        a = radians(bearing - self.yaw)
        x, y = -sin(a), cos(a)
        push = {('move_right' if x > 0 else 'move_left'): round(abs(x), 4), ('move_forward' if y > 0 else 'move_back'): round(abs(y), 4)}
        push = {k: v for k, v in push.items() if v > 0.001}
        return self.hold(sample, ticks=ticks, hold=dict(push, **({'run': 1.0} if run else {}), **({'jump': 1.0} if jump else {})))

    def leap(self, bearing, jumps=5, gap=24):
        """달리면서 뛰기를 되풀이한다."""
        for _ in range(jumps):
            self.stick(bearing, gap).stick(bearing, 3, jump=True)
        return self.stick(bearing, gap)

    def bearing(self, x0, z0, x1, z1):
        return degrees(atan2(-(x1 - x0), -(z1 - z0)))

    def sweep(self, name, x, z, ways=16, ticks=90, r=0.5):
        """막힌 자리의 가운데에서 여러 쪽으로 1.5초씩 달려 밀고, 그때마다 가운데로 걸어 돌아온다. 끼면 돌아오지 못해 실패한다."""
        self.to(x, z, r=r).hold(f'{name}_in', ticks=12)
        for k in range(ways):
            self.stick(360 / ways * k, ticks).to(x, z, r=r)
        return self.hold(f'{name}_out', ticks=12)


def spans(rows):
    """이어지는 같은 스틱을 묶는다."""
    out = []
    for hold in rows:
        if out and out[-1]['hold'] == hold:
            out[-1]['ticks'] += 1
        else:
            out.append(dict(op='hold', ticks=1, hold=hold))
    return out


def plans_d(book, stuck=None):
    at = Route(book, 'start', (0, 0), 38.0)
    ford, north = at.near('d_f1', 8, 142), at.near('d_f1', -44.5, 97.5)
    spring, hang = at.near('d_f5', -144.5, 10.5), at.near('d_f5', -84, 104)
    den, head = at.near('d_f8', -90, 156), at.near('d_s3', -148, 11)
    above = at.near('d_s3', -57, 112.4)
    low, nook = at.near('d_s2', 8, 142), at.near('d_s2', -26, 186)

    def start():
        return Route(book, 'start', (0, 0), 38.0).hold('d_entry', ticks=24)

    def yard(r):
        return r.go(-5, 28.9, 30).hold('d_yard')

    # 첫 여울에서 물길을 왼쪽에 끼고 걷다가 합수목에서 지류의 마른 길로 꺾어 고개 싸움터까지. 같은 길로 되돌아온다
    r = start().floor('d_f1', .02, ford).hold('d_ford').floor('d_f1', ford, north).hold('d_fork').floor('d_f5', 1, hang)
    r.hold('d_hang').floor('d_f5', hang, spring).hold('d_spring').floor('d_f5', spring, 0).go(-153, 84.1, -46).hold('d_arena2')
    r.floor('d_f5', 0, spring).hold('d_spring_back').floor('d_f5', spring, 1).hold('d_fork_back')
    r.floor('d_f1', north, ford).hold('d_ford_back').save('d-bank-dry')

    # 물 안으로만 거슬러 오른다. 여울에서 본류로 내려서 합류점에서 지류로 꺾고, 바위 사이를 지나 수원의 바위틈까지 갔다가 되돌아온다.
    # 샘(d_s3의 14%)에서는 옛 입력이 멈춘 쪽(북동쪽의 턱)을 3초 넘게 밀어 정지를 다시 내고, 스틱만으로 물러나 물가의 낮은 자리로 나온다
    r = start().floor('d_f1', .02, ford).hold('d_ford').along('d_s7', at.near('d_s7', 0, 142.7), at.near('d_s7', -9.5, 150.5), every=4.0, sample='d_mouth')
    r.along('d_s3', at.near('d_s3', -9, 148), above, every=4.0, sample='d_between').along('d_s3', above, head, sample='d_wade')
    r.along('d_s3', head, 0.015, every=4.0, sample='d_source').along('d_s3', 0.015, head, every=4.0, sample='d_spring_in')
    r.stick(r.bearing(-148.2, 11, -142.5, 5), 200, sample='d_spring_stop').stick(r.bearing(-146.6, 9.1, -149, 13), 40, run=False, sample='d_spring_away')
    r.to(-144.6, 11).floor('d_f5', spring, 0).go(-153, 84.1, -46).hold('d_arena2').save('d-bank-wade')

    # 마른 길과 물 사이를 여섯 번 넘나든다
    r = start().floor('d_f1', .02, ford).hold('d_ford')
    for n, (x, y, z, wx, wy, wz) in enumerate([
            (-16, 17.8, 130.8, -18.4, 17.3, 135.1), (-30.5, 19.8, 121, -33.5, 19.3, 123.6), (-52, 23.9, 103.5, -55, 23.6, 112.9),
            (-79, 32.7, 105.5, -79.5, 31.8, 108.6), (-111.8, 43.3, 88, -111, 41.8, 91.8), (-157.2, 58.4, 67.1, -161, 58, 67.2)]):
        r.go(x, y, z).go(wx, wy, wz).hold(f'd_wet{n + 1}', ticks=8).go(x, y, z).hold(f'd_dry{n + 1}', ticks=8)
    r.save('d-bank-cross')

    # 여우골에서 지류로 올라 합수목을 거쳐 너럭으로. 여우골 머리에서 물을 한 번 건넌다
    r = start().floor('d_f1', .02, ford).floor('d_s2', low, nook).floor('d_f8', 0, den)
    r.use('d_fox1', pins=['d_midboss', 'd_stone1']).hold('d_fox').floor('d_f8', den, 1).hold('d_sill')
    r.floor('d_f5', hang, 1).hold('d_fork').floor('d_f1', north, 1)
    yard(r).save('d-bank-fox', collect=True)

    # 거꾸로. 고개 싸움터에서 내려와 여우골로 빠진다
    r = start().floor('d_f1', .02, ford).floor('d_f1', ford, north).floor('d_f5', 1, 0).go(-153, 84.1, -46).hold('d_arena2')
    r.floor('d_f5', 0, hang).hold('d_hang').floor('d_f8', 1, den).use('d_fox1', pins=['d_midboss', 'd_stone1']).hold('d_fox')
    r.floor('d_f8', den, 0).floor('d_s2', nook, low).hold('d_ford_back')
    r.save('d-bank-hollow', collect=True)

    # 동쪽 물가. 여울을 건너지 않고 너럭 건너편과 약초 자리를 지나 소로 들어 물벼랑 발치까지. 같은 길로 내려온다
    east, shelf = at.near('d_s2', 22.9, 51.4), at.near('d_s1', 19.5, 5.5)
    r = start().floor('d_f1', .02, ford).hold('d_ford').floor('d_s2', low, east).hold('d_bank_mid').floor('d_f14', 1, 0).hold('d_bank_top')
    r.floor('d_s1', shelf, 0).to(-2, -122).to(-5, -136).hold('d_foot').to(-2, -122).floor('d_s1', 0, shelf).hold('d_bank_back')
    r.floor('d_f14', 0, 1).floor('d_s2', east, low).hold('d_ford_back').floor('d_f1', ford, .02).hold('d_entry_back').save('d-east-dry')

    # 여울 아홉 곳. 아랫물가에서 너럭과 소까지 한 번에 잇고, 여울마다 건넌 자리에서 표본을 남긴다
    r = start().floor('d_f1', .02, at.near('d_f1', 64, 216)).floor('d_f12', 0, .98).hold('d_herb_near')
    r.to(4.3, 236.2).to(2.4, 242.4).hold('d_x1_herb').to(4.3, 236.2).to(4, 231.5).floor('d_s2', at.near('d_s2', 4, 232), nook)
    r.floor('d_f8', 0, at.near('d_f8', -36, 187.3)).hold('d_x2_fox_mouth').floor('d_f8', at.near('d_f8', -36, 187.3), 1).hold('d_x3_fox_head')
    r.floor('d_f5', at.near('d_f5', -85.9, 102.6), 1).floor('d_f1', north, ford).hold('d_x4_first')
    r.floor('d_s2', low, 0).hold('d_x5_yard_south').to(8, 33).to(13, 37).floor('d_f6', 0, at.near('d_f6', 30, 39)).hold('d_x6_shelf')
    r.floor('d_f6', at.near('d_f6', 30, 39), 0).to(8, 26).floor('d_s1', 1, at.near('d_s1', 20, 0)).hold('d_x7_yard_north')
    r.floor('d_s1', at.near('d_s1', 20, 0), 0).to(-10, -112).to(-15, -107).floor('d_f13', 1, at.near('d_f13', -14, -95)).hold('d_x8_waist')
    r.floor('d_f13', at.near('d_f13', -14, -95), 1).to(-10, -112).to(-2, -109).floor('d_s1', 0, at.near('d_s1', -2, -60))
    r.floor('d_f2', 1, at.near('d_f2', -24, -44)).hold('d_x9_second').floor('d_f2', at.near('d_f2', -24, -44), 0)
    yard(r).save('d-fords', collect=True)

    # 물벼랑 발치의 소. 물길을 거슬러 소로 들어 벽 밑까지 가고, 열여섯 쪽으로 민 뒤 위를 보고 앞마당으로 걸어 나온다
    r = start().floor('d_f1', .02, ford).floor('d_s2', low, east).floor('d_f14', 1, 0).floor('d_s1', shelf, 0).to(-10, -112).to(-21, -114).hold('d_pool_edge')
    r.along('d_s5', at.near('d_s5', -25.5, -114.6), 0.1, every=4.0, sample='d_pool_reach').sweep('d_pool', -27.5, -139.5)
    r.face(20).hold(ticks=24, hold={'look_up': 1.0}).hold('d_pool_up').hold(ticks=24, hold={'look_down': 1.0})
    r.to(-14, -131).to(-5, -136).hold('d_foot').to(-2, -122).hold('d_pool_left').save('d-pool')

    # 남쪽 어귀. 시작에서 본류의 물 안으로 내려가 바위에 닿고, 돌아서서 걸어 나온다
    r = start().to(95, 252).along('d_s7', at.near('d_s7', 95, 252.3), at.near('d_s7', 96.5, 264), every=4.0, sample='d_south')
    r.face(180).hold('d_south_look').along('d_s7', at.near('d_s7', 96.5, 264), 1, every=4.0, sample='d_south_end').stick(180, 90, sample='d_south_push')
    r.face(0).hold('d_south_back').along('d_s7', 1, at.near('d_s7', 95, 252.3), every=4.0).to(95, 246).hold('d_entry_back').save('d-south')

    # 어귀의 바위를 뛰어넘어 보려는 사람. 골을 가로지르는 다섯 자리와 바위 앞 세 자리에서 다섯 쪽으로 달리며 뛰고, 그때마다 걸어 돌아온다.
    # 넘으면 3 m 턱 아래에서 못 올라오므로 돌아오는 단계가 실패한다
    r = start().to(95, 252).to(96.5, 262)
    for x, z in ((92.6, 265), (94.5, 265), (96.5, 265), (98.4, 265), (100.2, 265), (95.6, 269), (96.5, 270), (97.4, 269)):
        for bearing in (150, 165, 180, 195, 210):
            r.to(96.5, 262, r=1.0).to(x, z, r=0.5).leap(bearing)
    r.to(96.5, 262, r=1.0).to(95, 252).to(95, 246).hold('d_entry_back').save('d-south-jump')

    # 본류의 수원. DE에서 걸어 내려와 고개로 오르는 길을 물길로 바꿔 타고 바위틈까지. 물 안으로 내려와 물벼랑 위에서 끝난다
    def summit():
        r = Route(book, 'DE', (0, 0), 165.0).hold('d_exit', ticks=24).floor('d_f10', at.near('d_f10', 62, -375), 0).go(40, 139.6, -350)
        return r.floor('d_f9', 1, 0).to(1, -269).floor('d_f3', 1, 0).hold('d_brink')
    bend = at.near('d_f4', -48, -175)
    r = summit().floor('d_f4', 0, bend).hold('d_pass').to(-48.9, -170.5).along('d_s4', at.near('d_s4', -48.9, -170.5), 0.04, every=5.0, sample='d_head')
    r.along('d_s4', 0.04, 0.97, every=5.0, sample='d_lip').to(-20, -161).floor('d_f4', at.near('d_f4', -20, -164.5), 0).hold('d_brink_back').save('d-head')

    # 막힌 자리마다 열여섯 쪽으로 밀어 본다
    r = start().to(95, 252).sweep('d_choke', 96.5, 269.6).to(96.5, 262).to(95, 252).floor('d_f1', .02, ford)
    r.along('d_s7', at.near('d_s7', 0, 142.7), at.near('d_s7', -9.5, 150.5), every=4.0).sweep('d_meet', -9.4, 149)
    r.along('d_s3', at.near('d_s3', -9, 148), at.near('d_s3', -41, 117.4), every=4.0).sweep('d_under', -41, 118.4).along('d_s3', at.near('d_s3', -41, 117.4), at.near('d_s3', -47.6, 114.6), every=2.0)
    r.sweep('d_gap', -47.9, 114.4).along('d_s3', at.near('d_s3', -47.6, 114.6), at.near('d_s3', -80, 108.2), every=4.0).sweep('d_sill', -80, 108.2)
    r.along('d_s3', at.near('d_s3', -80, 108.2), 0.06, every=5.0).sweep('d_spring', -169.5, -0.4).save('d-nook-low')
    r = summit().floor('d_f4', 0, bend).to(-48.9, -170.5).along('d_s4', at.near('d_s4', -48.9, -170.5), 0.05, every=5.0).sweep('d_source', -83.4, -181.4)
    r.along('d_s4', 0.05, 0.6, every=5.0).sweep('d_rill', -55.4, -174.2).save('d-nook-high')

    # 동쪽 물가에서 물을 밀어낸 바위 코 두 곳(D-19). 물 안에서 열여섯 쪽으로 밀고, 코의 위아래에서 비탈로 뛰어올라 본다
    r = start().floor('d_f1', .02, ford).floor('d_s2', low, at.near('d_s2', 39, 92))
    for name, x, z in (('low', 35, 90), ('mid', 21.6, -26)):
        if name == 'mid':
            r.floor('d_s2', at.near('d_s2', 39, 92), east).floor('d_f14', 1, 0).floor('d_s1', shelf, at.near('d_s1', 24, -26))
        r.sweep(f'd_nose_{name}', x, z)
        for side in (-5, 5):
            for bearing in (60, 90, 120):
                r.to(x, z).to(x, z + side).leap(bearing).to(x, z + side, r=1.0)
        r.to(x, z).hold(f'd_nose_{name}_leapt')
    r.save('d-nook-mid')

    # 너럭에서 돌을 차고 세 번 구른 뒤, 선 자리에서 시점만 돌려 들어온 길과 다음 출구를 찾는다. 동쪽 물가로 나갔다가 거꾸로 들어온다
    r = start().floor('d_f1', .02, 1, eye='ahead').to(-13.2, 45.2, eye='ahead').hold('d_yard_in')
    r.to(-10.88, 42.88, r=0.2, run=False, eye='ahead').hold(ticks=18).add(dict(op='observe', id='d_kick1', approach=False)).hold('d_yard_feature')
    r.yaw = -45.0
    for way in ('move_right', 'move_left', 'move_left', 'move_back'):
        r.hold(ticks=1, hold={'dodge': 1.0, way: 1.0}).hold(ticks=36)
    r.hold('d_yard_dodge')
    for name, x, z in (('entry', -18, 50), ('west', -31, 4), ('north', 17, 8), ('shelf', 33, 39), ('south', 25, 59)):
        r.face(r.bearing(-15, 40, x, z)).hold(f'd_yard_{name}')
    r.to(8, 26, eye='ahead').floor('d_s1', 1, at.near('d_s1', 25, -15), eye='ahead').hold('d_yard_out')
    r.floor('d_s1', at.near('d_s1', 25, -15), 1, eye='ahead').to(-2, 32, eye='ahead').hold('d_yard_again')
    r.to(-13, 45, eye='ahead').floor('d_f1', 1, north, eye='ahead').hold('d_yard_home').save('d-yard')

    # 물벼랑을 오르자마자 돌아선다. 왼쪽으로 틀어 내려온 골을, 이어 서쪽 능선의 첫 굽이를 찾고 고갯길과 지류를 걸어 시작까지 돌아온다
    main = json.loads((HERE.parent / 'spring/qa-travel/plans/d/main.json').read_text())['runs'][0]['steps']
    rim = next(n for n, s in enumerate(main) if s.get('sample') == 'd_w1_rim')
    r = Route(book, 'start', (0, 0), 0.0).add(*main[:rim + 1])
    r.face(90).hold('d_rim_west').face(180).hold('d_rim_south').hold(ticks=14, hold={'look_down': 1.0}).hold('d_rim_down').hold(ticks=14, hold={'look_up': 1.0})
    r.face(r.bearing(-2.5, -150, -30, -168)).hold('d_rim_bend').to(-9, -160.5, eye='ahead')
    r.floor('d_f4', at.near('d_f4', -10, -161.5), at.near('d_f4', -48, -175), eye='ahead').hold('d_rim_ridge')
    r.floor('d_f4', at.near('d_f4', -48, -175), at.near('d_f4', -100, -206), eye='ahead').hold('d_rim_pass')
    r.floor('d_f4', at.near('d_f4', -100, -206), 1, eye='ahead').go(-153, 84.1, -46, eye='ahead').hold('d_rim_a2')
    r.floor('d_f5', 0, 1, eye='ahead').hold('d_rim_fork').floor('d_f1', north, ford, eye='ahead').hold('d_rim_ford')
    r.floor('d_f1', ford, .02, eye='ahead').hold('d_rim_home').save('d-rim')

    # 시작에서 합수목까지 같은 길을 걷기, 달리기, 돌아보며 달리기로 지난다. 시점은 가는 쪽을 따라 돌린다
    for name, run in (('walk', False), ('run', True)):
        start().floor('d_f1', .02, north, run=run, eye='ahead').hold('d_pace_end').save(f'd-pace-{name}')
    r, last = start(), .02
    for k, (x, z, x1, z1) in enumerate(((66, 188, 58.5, 178), (44, 161, 32, 154.7), (14, 145, 8, 142), (-9, 134.5, -20, 128.5), (-30, 119, -37, 108.5))):
        a, b = at.near('d_f1', x, z), at.near('d_f1', x1, z1)
        r.floor('d_f1', last, a, eye='ahead').floor('d_f1', a, b, eye='back').hold(f'd_look_back{k + 1}', ticks=10)
        last = b
    r.floor('d_f1', last, north, eye='ahead').hold('d_pace_end').save('d-pace-look')

    straight(book)

    # 옛 갈림 입력. 5단계의 높이(23)만 실제 땅에 맞춘다. 6단계에서 바위에 막히는 것이 맞다
    old = json.loads((HERE.parent / 'rework/plans/d-fork.json').read_text())
    steps = old['runs'][0]['steps']
    x, _, z = steps[5]['at']
    steps[5]['at'] = [x, round(book['site'].height(x, z), 2), z]
    (HERE / 'plans/d-fork-y.json').write_text(json.dumps(old, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    if stuck:
        fork_out(book, steps, stuck, north, ford)


def straight(book):
    """가운뎃골에서 스틱 하나로 40초를 달린다. 어디까지 가는지는 기록에서 읽는다. 세 판에 다 있는 바닥만 밟아 시작 자리로 가므로 판마다 적어 견준다."""
    at = Route(book, 'start', (0, 0), 38.0)
    ford, low = at.near('d_f1', 8, 142), at.near('d_s2', 8, 142)
    for name, x, z, bearing in (('south', 15.8, -53.2, -174), ('north', 34.9, 126, 6)):
        r = Route(book, 'start', (0, 0), 38.0).hold('d_entry', ticks=24).floor('d_f1', .02, ford)
        if name == 'south':
            r.floor('d_s2', low, 0).to(8, 33).floor('d_s1', 1, at.near('d_s1', x, z))
        else:
            r.floor('d_s2', low, at.near('d_s2', x, z))
        r.to(x, z).face(bearing).stick(bearing, 2400, sample=f'd_straight_{name}').save(f'd-straight-{name}')


def fork_out(book, steps, stuck, north, ford):
    """막힌 기록(stuck)의 6단계 스틱을 틱 그대로 옮긴 뒤 이어서 빠져나온다. 앞의 여섯 단계는 같은 조작이라 같은 틱에 같은 자리로 온다."""
    path = next(iter(sorted(stuck.rglob('frames.jsonl*'))))
    with (gzip.open(path, 'rt') if path.suffix == '.gz' else path.open()) as rows:
        frames = [json.loads(line) for line in rows]
    raw = [f for f in frames if f['step'] == 6]
    x, _, z = raw[-1]['pos']
    r = Route(book, 'start', (0, 0), raw[-1]['cam_yaw'])
    r.steps = [*steps[:6], *spans([f['hold'] for f in raw])]
    r.hold('d_rock_stop', ticks=20)
    # 바위 쪽으로 시점을 맞추고, 오른쪽으로 돌려 비탈 위의 길을 찾는다
    rock = book['solids']['d_boulder5']['at'][0]
    r.face(r.bearing(x, z, rock[0], rock[2])).hold('d_rock_look')
    r.face(-30).hold('d_rock_right')
    # 카메라를 보며 뒤로 물러났다가 바위의 동쪽을 돌아 오른다. 여기까지는 목표 자리를 모르는 원시 스틱이다
    r.stick(r.bearing(x, z, -38.6, 121.4), 62, run=False, sample='d_rock_away')
    r.stick(r.bearing(-38.6, 121.4, -36.4, 113.6), 70, sample='d_rock_past')
    r.stick(r.bearing(-36.4, 113.6, -44.5, 97.5), 110, sample='d_rock_path')
    r.floor('d_f1', r.near('d_f1', -42, 103), north).hold('d_fork_north').floor('d_f5', 1, 0).go(-153, 84.1, -46).hold('d_arena2')
    r.floor('d_f5', 0, 1).hold('d_fork_back').floor('d_f1', north, ford).hold('d_ford_back').save('d-fork-out')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--survey', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--maps', nargs='+', required=True)
    p.add_argument('--stuck', type=Path, help='d-fork-y를 돌린 replay.py의 결과 폴더')
    p.add_argument('--straight', type=Path, metavar='DIR', help='다른 판과 견줄 d-straight-*만 이 폴더에 적는다')
    args = p.parse_args()
    global PLANS
    PLANS = args.straight or PLANS
    for key in args.maps:
        book = json.loads((args.survey / f'{key}.json').read_text())
        book['site'] = Site(args.survey, key)
        if args.straight:
            straight(book)
        else:
            globals()['plans_' + key](book, args.stuck)


if __name__ == '__main__':
    main()
