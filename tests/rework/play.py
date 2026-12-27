"""맵마다 정한 자리를 전후 두 사본에서 새로 찍어 플레이 시점 시트를 만든다. 자리, 방위, 부앙은 아래 표가 전부다.

사람을 그 자리에 세우고 게임의 뒤쪽 카메라가 잡는 그대로 찍는다(view.py). '검수' 줄은 새로 찍지 않고 tests/reaudit/cameras와 lipcam.py가
패드 입력을 재생하며 남긴 화면을 쓴다. 그림은 자르거나 고치지 않고 회색으로 줄여 놓기만 한다.

python3 -B tests/rework/play.py --before 기준사본 --after 후보사본 --frames cam-전 cam-후 --lip cam-lip --work DIR --out docs/rework [--maps e f]
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw

from quick import face
from view import Screen, shoot

INK, GRAY, PAPER = 30, 95, 247
CELL = 800, 450
TITLE = dict(a='A 감돌벼루', b='B 도래골', c='C 송곳니재', d='D 너럭여울', e='E 겹굽이벼랑', f='F 감투바위재')

# (종류, 설명, 자리...). 자리는 (x, z, 방위, 부앙[, 고도])다. 짝: 전후가 같은 자리. 옮김: 전과 후의 자리가 다르다. 새: 기준판에서 닿을 수 없던 자리.
# 검수: 검수자의 입력을 재생한 화면의 이름. 턱: 골의 끝이 옮겨져 목표점 하나를 바꾼 입력의 화면
SHEETS = dict(
    a=[
        ('옮김', 'H-27  곶감을 집는 자리에서 28° 숙인 화면. 곶감을 7 m 옮겼으므로 자리가 다르다. 후에는 두 마당과 불이 든다',
         (-14.5, -53.9, 0, -28), (-10.4, -59.6, 0, -28)),
        ('짝', 'H-25  등줄기길의 틈. 후에는 왼쪽 앞으로 내려가는 품길이 보인다', (54, -67.3, -68, -8)),
        ('짝', 'H-26  등줄기길 끝의 갈림. 후에는 왼쪽 바위 사이로 어깨 마당의 불이 보인다', (113, -163.6, 75, -8)),
        ('새', 'H-25  품길의 첫 다리. 마당은 아직 바위에 가린다', (80, -106.2, -57, -8)),
        ('새', 'H-25  품길의 굽이를 돌아선 화면. 어깨 마당과 불이 정면에 든다', (84, -122.2, 81, -8))],
    b=[
        ('짝', 'k51  벼랑턱에서 속마당으로 내려서는 너럭. 후에는 마당 끝의 산삼이 보인다', (-5.5, -221, -52, -8)),
        ('짝', 'k52  벼랑턱의 끝. 후에는 마당 끝과 동쪽 오름이 한 화면에 든다', (9.5, -232.3, -60, -8)),
        ('짝', 'k53  마당 북쪽 끝에서 돌아선 화면. 왼쪽부터 동쪽 오름, 벼랑턱, 서편', (4, -249, 180, -8)),
        ('짝', 'k53  마당에서 본 서편 출구. 후에는 바닥이 첫 굽이까지 이어진다', (2, -238, 85, -8)),
        ('검수', 'k53  검수자의 화면 b-exit-check. 둘째 돌을 들고 마당에서 왼쪽으로 돌아본다', 'b-exit-check')],
    c=[
        ('검수', 'C-53  검수자의 화면 c-hidden-fork. 여우를 보지 않고 갈림에 다가간다. 후에는 왼쪽에 서쪽 골과 등길이 열린다', 'c-hidden-fork'),
        ('짝', 'C-53  들머리의 갈림', (31, -160, 31, -8)),
        ('짝', 'C-53  골 어귀에서 돌아본 화면. 후에는 온 길과 아랫니턱이 보인다', (8, -187, -154, -8)),
        ('짝', 'C-52  골 어귀에서 본 등길', (9, -190, 31, -8)),
        ('짝', 'C-52  등길에 오른 화면. 후에는 왼쪽 바위 너머로 빠진 이 자리가 열린다', (2.6, -213, 37, -8)),
        ('짝', 'C-52  서쪽 골에서 등길 쪽. 후에는 바위 하나가 빠져 건너갈 수 있다', (-36, -213, -83, -8))],
    d=[
        ('검수', 'D-11  검수자의 화면 d-west-approach. 첫 여울로 다가간다. 후에는 왼쪽에 갈림목 바위 한 쌍과 지류가 든다', 'd-west-approach'),
        ('짝', 'D-12  들머리의 첫 굽이. 후에는 정면에 남쪽 물길로 드는 목이 열린다', (80, 229, 54, -8)),
        ('짝', 'D-13  너럭의 서쪽 입구. 후에는 건너편 물길 어귀의 오르막 끝에 약초가 선다', (-19, 52, -38, -8)),
        ('짝', 'D-14  너럭의 동쪽 입구. 후에는 서쪽 출구 너머로 허리벼랑이 보인다', (14, 48, 68, -8)),
        ('검수', 'D-14  검수자의 화면 d-west-north-check. 서편 길에서 둘째 여울 쪽을 본다. 후에는 왼쪽에 허리벼랑이 선다', 'd-west-north-check'),
        ('새', 'D-14  허리길의 모퉁이. 곶감과 막아선 바위, 그 너머 물벼랑', (-40, -51, -45, -8)),
        ('새', 'D-14  바위를 돌아선 화면. 물벼랑의 왼쪽 길이 마주 보인다', (-17, -74, -20, -8))],
    e=[
        ('짝', 'E-14  들머리의 갈림. 후에는 정면에 서편 골과 층층 벼랑이 열린다', (22, 172, 75, -8)),
        ('짝', 'E-12 E-13  벽을 오른 뒤 윗굽이. 후에는 달리는 방향 그대로 너럭과 마루 벽이 선다', (-37.8, -78, -20, -8)),
        ('짝', 'E-12  같은 자리에서 오른쪽으로 돌아 아래를 본다. 후에는 너럭 너머에 세 번째 전투터의 바닥이 이어진다', (-37.8, -78, -76, -20)),
        ('짝', 'E-17  세 번째 전투터에서 서쪽. 후에는 너럭으로 오르는 21 m 터벽이 선다', (70, -104, 95, 8)),
        ('짝', 'E-16  두 번째 전투터에서 남쪽. 후에는 다락터로 내려가는 산길 어귀가 있다', (-114, 24, -170, -8)),
        ('검수', 'E-18  검수자의 화면 e-ledge7-up. 7번 턱에서 올려봄. 후에는 오른쪽 위의 물 자국 끝이 산삼 턱이다', 'e-ledge7-up'),
        ('새', 'E-15 E-16  다락터. 앞에 두 층 벼랑, 오른쪽에 걷는 길', (-80, 170, 90, 0)),
        ('새', 'E-16  산허리길. 앞에 두 번째 전투터와 큰 벽', (-140, 98, -20, -8)),
        ('새', 'E-12  마루길. 선돌과 너럭, 오른쪽 아래에 전투터', (-22, -97.5, -60, -8)),
        ('새', 'E-12  너럭. 왼쪽은 마루 벽, 오른쪽은 전투터로 내려가는 비탈', (2, -108, -85, -4))],
    f=[
        ('턱', 'F-12  검수자의 화면 f-lip-ahead. 같은 입력으로 마른 골의 끝에 다가간다. 전에는 건너편의 밝은 턱 때문에 길이 이어지는 것처럼 보인다',
         'f-lip-ahead'),
        ('옮김', 'F-12  되돌릴 수 있는 자리의 기본 시점. 전은 뛰기 직전의 땅, 후는 바위턱 14 m라 자리가 다르다. 후에는 왼쪽 아래에 떨어질 길이 보인다',
         (-68.5, 11, -77, -8), (-66, 23.5, -150, -8)),
        ('짝', 'F-12  들머리에서 본 낙차 자리. 후에는 어두운 벼랑 위로 바위턱이 보인다', (-59.3, 4, -172, 0)),
        ('짝', 'F-13  들머리에서 본 북쪽. 후에는 안골의 어귀가 곧장 열리고 골 머리의 벽까지 보인다', (-57, 14, 20, 0)),
        ('짝', 'F-16  첫 터의 서쪽 둑. 후에는 안골로 드는 틈이 있다', (0, -138, 90, -8)),
        ('짝', 'F-18  여우 앞. 전에는 뒤가 막혔고 후에는 바위틈이 갈라져 있다', (14.5, -6.5, -115, -4)),
        ('짝', 'F-19  첫 터 한가운데에서 본 동쪽. 후에는 층진 벽과 소나무가 선다', (0, -138, -113, 0)),
        ('새', 'F-14  안골 품의 서쪽. 표적 뒤가 한 단 높은 자리다', (-70, -128, 90, -4)),
        ('새', 'F-13  협곡의 셋째 굽이. 다음 바닥과 큰 벽이 보인다', (-92, -190, -47, -8)),
        ('새', 'F-15  골 머리의 벽. 어두운 홈의 양쪽으로 오른다', (-74, -266, 0, 14)),
        ('새', 'F-17  마른 골의 안부. 아래에 안골 품이 보인다', (-128, -100.5, -45, -10)),
        ('새', 'F-18  볕골 어귀. 오른쪽 비탈이 물길보다 넓다', (62, 0.5, -87, -8)),
        ('새', 'F-18  골 한가운데에서 위쪽. 산자락 너머에 망바위 벽이 선다', (91, -20, 24, 14)),
        ('새', 'F-18  두 바위 사이의 틈. 안쪽에 약초가 있다', (90, -0.7, -137, -8)),
        ('새', 'F-19  망바위의 남쪽 코에서 24° 숙인 화면. 발아래로 볕골이 굽는다', (77.2, -45.2, -151, -24)),
        ('새', 'F-19  망바위의 북쪽 끝. 큰 벽이 마주 선다', (64, -106, 10, -8))])


def cases(rows, when):
    """그 사본에서 찍을 자리만 고른다."""
    out = []
    for n, (kind, _, *spots) in enumerate(rows):
        at = dict(짝=spots[0], 옮김=spots[-1 if when else 0], 새=spots[0] if when else None).get(kind)
        if not at:
            continue
        case = dict(id=f'{n:02d}', x=at[0], z=at[1], yaw_deg=at[2], pitch_deg=at[3], targets=[])
        if len(at) > 4:
            case['y'] = at[4]
        out.append(case)
    return out


def page(title, pairs, news, out):
    """왼쪽이 전, 오른쪽이 후. 짝이 없는 화면은 아래에 두 장씩 모은다."""
    wide, tall = CELL
    gap, line, head = 16, 38, 84
    lone = (len(news) + 1) // 2
    sheet = Image.new('L', (gap * 3 + wide * 2, head + (tall + line + gap) * (len(pairs) + lone) + (50 if lone else 0)), PAPER)
    d = ImageDraw.Draw(sheet)

    def put(file, x, y):
        sheet.paste(Image.open(file).convert('L').resize(CELL, Image.LANCZOS), (x, y))
    d.text((gap, 30), f'{title}   플레이 시점 전후', fill=INK, font=face(28, True), anchor='lm')
    d.text((gap, 64), '왼쪽이 전(c999ca3), 오른쪽이 후. 따로 적지 않으면 같은 자리, 같은 방위, 같은 부앙에서 게임의 뒤쪽 카메라로 찍었다.',
           fill=GRAY, font=face(16), anchor='lm')
    y = head
    for text, *files in pairs:
        d.text((gap, y + line / 2), text, fill=INK, font=face(18, True), anchor='lm')
        for n, file in enumerate(files):
            put(file, gap + n * (wide + gap), y + line)
        y += line + tall + gap
    if lone:
        d.line([gap, y + 8, gap * 2 + wide * 2, y + 8], fill=170)
        d.text((gap, y + 30), '새로 난 자리. 기준판에서는 걸어 닿을 수 없어 짝이 없다', fill=GRAY, font=face(18), anchor='lm')
        y += 50
    for n, (text, file) in enumerate(news):
        x = gap + n % 2 * (wide + gap)
        d.text((x, y + line / 2), text, fill=INK, font=face(18, True), anchor='lm')
        put(file, x, y + line)
        if n % 2:
            y += line + tall + gap
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, optimize=True)
    print(out, sheet.size, out.stat().st_size)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--before', type=Path, required=True, help='기준 사본')
    p.add_argument('--after', type=Path, required=True, help='후보 사본')
    p.add_argument('--frames', type=Path, nargs=2, required=True, metavar=('전', '후'), help='tests/reaudit/cameras/run.py의 --out')
    p.add_argument('--lip', type=Path, required=True, help='lipcam.py의 --out')
    p.add_argument('--work', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--maps', nargs='+', default=list('abcdef'), choices=list('abcdef'))
    a = p.parse_args()
    work = a.work.resolve()
    for key in a.maps:
        rows = SHEETS[key]
        with Screen() as display:
            for when, source in enumerate((a.before, a.after)):
                for spot in shoot(source.resolve(), key, cases(rows, when), work / f'{when}', display):
                    if not spot['on_floor'] or spot['drift_m'] > 0.6:
                        raise SystemExit(f"{key} {spot['id']} {'후' if when else '전'}: 정한 자리에 서지 못했다 {spot['player']}")
            # 다음 맵이 같은 이름을 쓰므로 맵 이름을 붙여 둔다
            for when in (0, 1):
                for file in (work / f'{when}').glob('[0-9][0-9].png'):
                    file.replace(file.with_name(f'{key}-{file.name}'))
        pairs, news = [], []
        for n, (kind, text, *spots) in enumerate(rows):
            shots = [work / f'{when}' / f'{key}-{n:02d}.png' for when in (0, 1)]
            if kind == '새':
                news.append((text, shots[1]))
            elif kind in ('검수', '턱'):
                after = a.lip if kind == '턱' else a.frames[1]
                pairs.append((text, a.frames[0] / f'{spots[0]}.png', after / f'{spots[0]}.png'))
            else:
                pairs.append((text, *shots))
        page(TITLE[key], pairs, news, a.out / f'{key}-play.png')


if __name__ == '__main__':
    main()
