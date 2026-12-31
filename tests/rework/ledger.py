"""승인 도구(stage.py, experience.py)가 읽는 두 스테이지의 판정표에 후보를 잰 값과 증거 경로를 채운다.

판정은 모두 open, 초행은 unmeasured로 둔다. 판정과 검수자 이름은 검수자가 적는다. 수치는 docs/rework의 측정 파일에서 읽고 여기에는 글만 둔다.

python3 -B tests/rework/ledger.py
"""
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / '.agents/skills/saejae-level-review/scripts'))
import experience  # noqa: E402
import stage as tool  # noqa: E402

DOC = ROOT / 'docs/rework'
BEFORE = json.loads((ROOT / 'docs/reaudit/space.json').read_text())
AFTER = json.loads((DOC / 'space.json').read_text())
ROUTES = json.loads((DOC / 'routes.json').read_text())
GATES = json.loads((DOC / 'gates.json').read_text())
PEER = dict(d='a', e='b', f='c')
WORDS = dict(walkable_m2='추정 보행', off_main_m2='주동선 밖', off_main_gt6_m2='주동선 6 m 밖', core3_m2='3 m 안쪽', core6_m2='6 m 안쪽', walls='벽',
             ways='오르는 줄', floors_m='바닥 길이', off_main_floors_m='주동선 밖 바닥 길이', off_main_core6_m2='주동선 밖의 너른 자리', arenas='전투터', side='곁길')


def table(key):
    return f'docs/map-{key}-rework.md'


def picture(key, kind):
    return f'docs/rework/{key}-{kind}.png'


SPACE, WAYS, CHECKED, FRAMES, SEEN, EXIT, PACE, DETOURS = (f'docs/rework/{name}.json' for name in ('space', 'routes', 'checks', 'frames', 'seen', 'exit', 'gates', 'detours'))


def win(title):
    w = ROUTES['windows'][title]
    return f"{w['metres']:,.1f} m·{w['seconds']}초"


def pace(key, *cases):
    parts = []
    for case, label in cases:
        m, s = GATES['cases'][case]['maps'][key]['metres'], GATES['cases'][case]['maps'][key]['seconds']
        parts.append(f'{label} {m[1]:,.1f} m·{s[1]:.1f}초(기준 {m[0]:,.1f} m·{s[0]:.1f}초)')
    return ', '.join(parts) + '. 선택 수집은 모두 건너뛴 값이고 초행 시간이 아니다.'


def area(key):
    def pair(name):
        return ' → '.join(f"{side['fields'][key][name]:,.0f}" for side in (BEFORE, AFTER))
    return f"추정 보행 {pair('walkable_m2')} m², 주동선 밖 {pair('off_main_m2')} m², 6 m 밖 {pair('off_main_gt6_m2')} m²."


# 열 항목의 글. space와 pacing은 아래에서 수치로 만든다
TEXT = dict(
    a=dict(
        sources=('m60의 홀로 선 바위기둥과 m35의 비탈 끝에서 사라지는 길을 등줄기길 끝의 바위와 품길의 굽이에 옮겼다. 결정마다 본 자리와 달리한 점을 적었다.', [table('a')]),
        relief=('양옆이 산인 표본이 세 본길에서 94·87·83 %다. 높은 길만 90 %에서 내려왔다. 벽과 봉우리의 높이는 바꾸지 않았다.', [table('a'), picture('a', 'north')]),
        wayfinding=('등줄기길의 틈에서 품길이, 갈림의 바위 뒤로 어깨 마당의 불이 보인다. 곶감을 집으려 26°를 숙이면 윗마당이, 32°면 두 마당이 든다. 정상에서 기본 시점으로 서 있기만 하면 마당은 보이지 않는다.',
                    [picture('a', 'play'), SEEN, CHECKED]),
        traversal=('바닥, 이음매, 벽, 정상 구간을 돌을 든 실제 모터로 왕복했다. 품길을 내려가고 거슬러 오르고 중간에서 돌아서는 입력이 완주했다.', [CHECKED, WAYS]),
        encounters=('큰벼루를 오른 입력이 품길로 내려와 a_a3의 빈 원에 들었다. 등줄기길을 그대로 달리는 입력은 전투터를 하나도 밟지 않는다.', [WAYS]),
        discovery=('여우의 두 핀, 장인, 돌의 자리는 그대로다. 정상의 곶감만 7 m 옮겼고 종류와 수는 같다.', [table('a'), CHECKED]),
        art=('품길의 어귀와 홀로 선 바위 뒤 6 m 틈은 비워 두어야 단서가 남는다. 조각을 바꿔 끼우는 검사와 충돌 검사는 회색 상자에서 통과했다.', [CHECKED, table('a')]),
        exploration=('등줄기길의 틈에서 어깨 마당까지 {A 등줄기길의 틈에서 품길로 어깨 마당까지}. 장인에게 들렀다 마당으로 돌아오면 {A 어깨 마당에서 장인을 거쳐 마당으로}를 더 쓴다. 고르지 않아도 문에 닿는다.',
                     [WAYS, picture('a', 'play')])),
    b=dict(
        sources=('m53의 물길 안쪽에서 벌어지는 바위판, m62에서 사람들이 멈춰 선 통바위, m52의 끊기지 않는 흙길 바닥을 속마당의 품, 벼랑턱의 끝, 서편 길에 옮겼다.', [table('b')]),
        relief=('양옆이 산인 표본이 81 %로 기준과 같다. 능선과 맞틈은 건드리지 않았다.', [table('b'), picture('b', 'north')]),
        wayfinding=('벼랑턱을 내려서는 너럭에서 산삼이 정면에 보이고 맞틈의 두 어귀에서는 가린다. 마당에서 이어져 보이는 서편 길은 3~4 m에서 9~12 m로 늘었다. 기본 시점을 고정하고 들어서면 서편은 왼쪽 뒤라 돌아서야 보인다.',
                    [picture('b', 'play'), EXIT, SEEN]),
        traversal=('돌을 들고 모든 길과 이음매를 왕복했다. 다시 시작해야 나오던 구덩이 (98.8, -167.9)와 열여섯 방향 가운데 둘만 나오던 (133.3, -428.7)을 메웠다.', [CHECKED, table('b')]),
        encounters=('전투터 둘의 자리와 빈 원은 그대로다. 두 곳 모두 실제 입력이 밟았다.', [WAYS]),
        discovery=('속마당 안쪽에 산삼 한 자리를 더했다. 두 돌과 여우의 핀, 안개는 그대로다. 수량은 사용자가 정할 제안이다.', [table('b'), CHECKED]),
        art=('서편 첫 24 m의 바닥과 산삼 앞을 덮지 않아야 한다. 교체와 충돌 검사는 회색 상자에서 통과했다.', [CHECKED, picture('b', 'play')]),
        exploration=('둘째 돌을 기단까지 산삼을 거쳐 동쪽 오름으로 {B 둘째 돌을 기단까지, 벼랑턱·산삼·동쪽 오름}, 서편으로 {B 둘째 돌을 기단까지, 벼랑턱·산삼·서편}. 골길 614.8 m·103.6초가 가장 빠르다.',
                     [WAYS, DETOURS])),
    c=dict(
        sources=('m82의 두 바위 사이 안부, m62의 비스듬한 바위판, m35의 다음 길 한 토막을 빠진 이 자리와 어귀 비탈에 옮겼다.', [table('c')]),
        relief=('양옆이 산인 표본이 82 %에서 목표선인 80 %로 내려왔다. 어귀를 연 값이다. 선바위의 두 봉우리 81 m와 77 m는 그대로다.', [table('c'), picture('c', 'north')]),
        wayfinding=('같은 카메라의 갈림 기본 시점에 골 어귀의 비탈과 등길의 오르막이 들고, 왼쪽으로 31° 돌리면 덧니벽도 든다. 여우를 본 입력과 보지 않은 입력이 거의 같다. 핀은 여전히 모두 동쪽이다.',
                    [picture('c', 'play'), SEEN]),
        traversal=('등길에서 싸움터로 건너갔다가 되짚어 오르는 입력과, 관문에서 서쪽 골로 들머리까지 걸어 돌아오는 입력이 완주했다.', [CHECKED, WAYS]),
        encounters=('서쪽 전투터 c_a3에 골바닥으로도 등길로도 들어선다. 골바닥 {C 갈림에서 서쪽 싸움터, 골바닥}, 등길 {C 갈림에서 서쪽 싸움터, 등길과 빠진 이 자리}다.', [WAYS]),
        discovery=('여우의 두 핀은 실물의 자리라 옮기지 않았다. 안개는 발길로만 걷힌다. 서쪽은 지형으로만 알린다.', [CHECKED, table('c')]),
        art=('빠진 이 자리의 틈과 어귀 비탈의 왼쪽에 키 큰 나무나 바위를 세우면 서쪽 단서가 사라진다. 교체와 충돌 검사는 회색 상자에서 통과했다.', [CHECKED, picture('c', 'play')]),
        exploration=('갈림에서 서쪽 싸움터와 덧니벽을 거쳐 고개에 닿는 입력이 {C 갈림에서 고개, 등길과 서쪽 싸움터와 덧니벽}다. 관문에서 서쪽 골로 들머리까지는 {C 관문에서 서쪽 골로 들머리까지}다.',
                     [WAYS, DETOURS])),
    d=dict(
        sources=('m37의 트인 바위판, m12의 물가에 선 네모난 벽, 지도의 합수 자리와 사면 산길을 두물머리, 허리벼랑, 허리길에 옮겼다.', [table('d')]),
        relief=('양옆이 산인 표본이 97·91·95 %로 기준과 같다. 스틱을 고정하고 달리는 가장 긴 직선은 153.8 m에서 167.2 m로 늘었다.', [table('d'), picture('d', 'north')]),
        wayfinding=('첫 여울 앞의 같은 카메라에 갈림목 바위 한 쌍과 지류가 든다. 너럭의 서쪽 입구에서 약초가, 동쪽 입구에서 허리벼랑의 턱이 보인다.', [picture('d', 'play'), SEEN]),
        traversal=('두물머리의 바위를 남쪽으로 돌아 오르고 북쪽으로 내려오는 입력, 물굽이 목의 왕복, 허리벼랑의 두 줄과 내려오기가 완주했다.', [CHECKED, WAYS]),
        encounters=('전투터 셋의 자리와 빈 원은 그대로다. 지류로 든 입력은 d_a2를, 본길로 든 입력은 d_a1을 밟는다.', [WAYS]),
        discovery=('남쪽 약초와 북쪽 약초의 수는 그대로다. 약초에서 여우까지 이어 가는 입력이 완주했다. 허리길의 곶감 하나는 제안이다.', [table('d'), CHECKED]),
        art=('갈림목 바위는 3 m를 넘지 않아야 뒤쪽 지류의 바닥이 보인다. 너럭의 소나무는 남쪽으로 물린 자리를 지킨다.', [table('d'), CHECKED]),
        exploration=('너럭에서 소까지 허리벼랑으로 {D 너럭에서 소, 허리벼랑과 허리길}, 동편 물길로 {D 너럭에서 소, 동편 물길}. 남쪽 약초는 막다른 왕복이 아니라 첫 여울로 이어진다.',
                     [WAYS, picture('d', 'play')])),
    e=dict(
        sources=('m82의 선돌이 선 바위 등, m62의 사람들이 흩어진 바위판, m35와 m52의 굽어 사라지는 길, 여름 원본의 풀 턱을 새 길에 옮겼다. 본 자리와 달리한 점은 결정마다 적었다.', [table('e')]),
        relief=('양옆이 산인 표본이 84 %, 가장 긴 직선이 136.5 m로 기준과 같다. 큰 벽의 자리와 높이는 바꾸지 않았다.', [table('e'), picture('e', 'north')]),
        wayfinding=('벽 위에서 달려온 방향 그대로 난간에 서면 정면에 너럭과 마루 벽이 서고, 오른쪽을 내려다보면 세 번째 전투터가 든다. 검은 물 자국의 끝이 산삼 턱이다. 산삼 자체는 드러내지 않았다.',
                    [picture('e', 'play'), SEEN, FRAMES]),
        traversal=('돌을 든 채 모든 길을 양방향으로 걷고 벽 꼭대기 여섯 곳에 올랐다. 새 길 셋은 거꾸로도 완주했다.', [CHECKED, WAYS]),
        encounters=('다락터 e_a4를 더해 넷이다. 두 거리에서 찬 돌이 표적 둘을 맞혔고 싸움을 피해 가장자리로 나가는 입력이 있다. 몹은 넣지 않았다.', [WAYS, CHECKED]),
        discovery=('장인과 돌, 여우의 두 핀은 그대로다. 곶감 하나와 약초 둘을 더했고 수량은 제안이다.', [table('e'), CHECKED]),
        art=('맵에 수관을 심지 않고 가리는 자리를 셈해 아트가 피할 띠 여덟을 넘긴다. 시험 사본에 나무를 세운 대조가 셈과 맞았다.', ['docs/rework/e-canopy.json', table('e')]),
        exploration=('들머리에서 두 번째 전투터까지 서편 골로 {E 갈림에서 두 번째 전투터, 서편 골}, 본길로 {E 갈림에서 두 번째 전투터, 본길}. 윗굽이에서 세 번째 전투터까지 마루길로 {E 윗굽이에서 세 번째 전투터, 마루길}다.',
                     [WAYS, picture('e', 'play')])),
    f=dict(
        sources=('여름 원본의 바위턱, 봄 원본의 굽은 물길과 풀밭 턱, m60의 안부와 등마루, m62의 바위판을 바위턱, 볕골, 안부, 망바위에 옮겼다.', [table('f')]),
        relief=('양옆이 산인 표본이 81 %, 가장 긴 직선이 198.8 m로 기준과 같다. 안골의 바닥은 13 m에서 110 m까지 끊기지 않고 오른다.', [table('f'), picture('f', 'north')]),
        wayfinding=('바위턱에 6 m 들어선 자리부터 기본 시점에 아래 길이 든다. 골 끝에 닿기 전 20 m 동안은 보이지 않는다. 여우 뒤의 바위틈과 첫 터 동쪽의 층진 벽이 새로 보인다.',
                    [picture('f', 'play'), SEEN]),
        traversal=('돌을 든 채 모든 길을 양방향으로 걷고 한쪽 낙차 둘은 거꾸로 오르지 못함을 확인했다. 길에서 미끄러진 비탈에서는 열여섯 방향 모두로 빠져나온다.', [CHECKED, table('f')]),
        encounters=('안골 품 f_a3을 더해 셋이다. 단 위에서 싸움터를 내려다보고 세 어귀로 드나든다. 몹은 넣지 않았다.', [WAYS, CHECKED]),
        discovery=('여우의 두 핀, 돌 둘, 치마의 자리는 그대로다. 곶감 하나와 약초 둘을 더했고 수량은 제안이다.', [table('f'), CHECKED]),
        art=('바위턱의 벼랑면과 아래 길의 명암 차이를 지켜야 낙차가 읽힌다. 같은 밝기로 덮으면 다시 읽히지 않을 수 있다.', [table('f'), CHECKED]),
        exploration=('어귀에서 고갯목까지 안골로 {F 어귀에서 고갯목, 안골과 왼쪽 줄}, 돌길로 {F 어귀에서 고갯목, 돌길}. 턱에서 돌아서면 145초를 아끼고, 알고 뛰어내리는 지름길은 그대로다.', [WAYS, DETOURS])))

SHARED = {
    1: dict(
        back=('되돌아오는 기존 입력 round-trip과 C 관문에서 들머리로 걸어 돌아오는 입력이 완주했다. 기도굴은 세 맵 모두 출구 앞에 있다.', [WAYS, PACE]),
        optional=('관문행 세 입력이 여우, 돌, 장인, 보상을 모두 건너뛰고 완주했다. 새 길은 어느 것도 거치지 않는다.', [PACE, WAYS]),
        persistence=('여우를 만난 입력과 건너뛴 입력이 각각 돌 네 개를 쌓고, 저장한 뒤 새 프로세스로 이어했다. 저장 형식은 바꾸지 않았다.', [WAYS, CHECKED]),
        replacement=('조각을 바꿔 끼운 앞뒤의 입력 기록이 같고 원복된다. 규격 밖의 조각을 넣은 선택 시험은 기준판처럼 1 mm 남짓 어긋나 실패로 남는다.', [CHECKED]),
        clean_import=('저장소 파일만 빈 폴더로 옮겨 새 프로필에서 임포트하고 제목 화면에서 a/start로 들어갔다. 오류 줄은 없다.', [CHECKED]),
        progression=('A와 B의 보행 면적은 비슷하고 C가 가장 넓다. 세 맵 모두 기준판보다 줄어든 넓이는 없다.', [SPACE])),
    2: dict(
        back=('F의 관문에서 E와 D를 거쳐 첫 자리까지 걸어 돌아오는 입력이 완주했다. 등반은 쓰지 않는다.', [WAYS]),
        optional=('주벽 관문행과 걷는 관문행이 여우와 돌, 보상을 모두 건너뛰고 완주했다. 안골과 볕골은 치마 자리를 건너뛰지 못한다.', [PACE, WAYS]),
        persistence=('여우를 만난 입력과 만나지 않은 입력이 각각 돌 네 개를 쌓고, 저장하고 다시 열어 보스전 입구까지 갔다.', [WAYS, CHECKED]),
        replacement=('D, E, F의 바위를 시험 조각으로 바꾸고 되돌린 뒤 입력 결과와 원본 해시가 같다.', [CHECKED]),
        clean_import=('같은 새 임포트에서 2스테이지를 골라 d/start로 들어갔다. 다른 저장을 읽지 않는다.', [CHECKED]),
        progression=('1스테이지와 견주면 보행 -4.5 %, 주동선 밖 -3.9 %, 6 m 밖 +1.6 %다. E는 B보다 8.2 %, F는 C보다 14.8 % 작다.', [SPACE, 'docs/rework/comparison.png']))}
RETURN = dict(a='어깨 마당에서 고갯길로 이어져 같은 문으로 나간다. 품길을 거슬러 오르거나 아랫길로 내려가도 된다.',
              b='산삼을 줍고 동쪽 오름이나 서편 길로 나간다. 둘 다 기단까지 돌을 놓지 않고 간다.',
              c='등길이나 골바닥으로 돌아 나오고, 덧니벽을 오르면 고개에서 본길과 만난다.',
              d='물길을 거슬러 첫 여울에 닿는다. 온 길을 되밟지 않는다.',
              e='산길로 두 번째 전투터의 서남쪽 모서리에 오르면 본길과 만난다. 온 길로 돌아가도 된다.',
              f='골 머리의 벽을 오르면 고갯목에서 본길과 만난다. 벽을 타지 않으면 서쪽 틈으로 첫 터에 나온다.')
# 맵: (본길 입력, 곁길의 창). 본길은 선택 수집을 모두 건너뛴 관문행의 그 맵 구간이다
PAIRS = dict(a=('gate-left', 'A 등줄기길의 틈에서 갈림까지, 품길과 어깨 마당'), b=('gate-left', 'B 둘째 돌을 기단까지, 벼랑턱·산삼·동쪽 오름'),
             c=('gate-left', 'C 갈림에서 고개, 등길과 서쪽 싸움터와 덧니벽'), d=('first-walk', 'D 들머리에서 첫 여울, 물굽이 목과 약초'),
             e=('first-walk', 'E 갈림에서 두 번째 전투터, 서편 골'), f=('first-walk', 'F 어귀에서 고갯목, 안골과 왼쪽 줄'))
WHY = dict(
    b='벼랑턱의 끝을 북동쪽으로 돌리면서 그 바닥의 중심선이 5 cm 짧아졌다. 넓이와 곁길은 늘었다.',
    d='A는 벽 여섯을 두고 갈라지는 맵이고 D는 물길과 지류로 갈라지는 맵이다. 벽은 3에서 4로, 줄은 10에서 12로 늘렸고 주동선 밖 넓이는 A보다 넓다.',
    e='모자란 넓이는 본길 둘레다. E의 본길은 96 m 벽을 오르고 B는 걸어서 돈다. 본길을 늘여 맞추지 않았다. 본길 밖은 B보다 27.0 % 넓고 곁길은 수가 적은 대신 하나가 길다.',
    f='본길 둘레와 본길 밖 길의 길이는 C와 거의 같고 C의 넓은 비탈만큼 모자란다. 할 일 없는 비탈로 채우지 않았다. C를 그대로 목표 크기로 삼지 않는다는 검수 기준을 따랐다.')
OPEN = {
    1: ['세 맵 모두 초행 관찰 미측정', 'A 정상에서 기본 시점 그대로 서 있으면 윗마당과 어깨 마당이 보이지 않는다', 'B 서편 길은 기본 시점을 고정하고 들어서면 화면 밖이고, 돌아서도 9~12 m까지만 좁은 띠로 보인다',
        'B 산삼 한 자리의 수량을 사용자가 정하지 않았다', 'C 양옆이 산인 표본이 목표선인 80 %에 걸쳐 있다'],
    2: ['세 맵 모두 초행 관찰 미측정', 'F는 C보다 보행 14.8 %, 주동선 6 m 밖 20.6 % 작고 E는 B보다 보행 8.2 % 작다', 'E 주벽은 걷기보다 여전히 86초 길다. 새 길이 그 값을 하는지는 사람이 해 봐야 안다',
        'F 뛰어내린 뒤에 마음을 바꾸는 값 145초는 줄지 않았다', '곶감 셋과 약초 넷의 수량을 사용자가 정하지 않았다', 'E 수관이 실제 나무로 들어온 뒤의 가림은 재지 않았다']}


def filled(text):
    for title in ROUTES['windows']:
        text = text.replace('{' + title + '}', win(title))
    assert '{' not in text, text
    return text


def dump(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def refs(rows):
    for ref in rows:
        assert (ROOT / ref).is_file(), ref
    return rows


def main():
    runtime = AFTER['runtime']
    assert runtime == tool.fingerprint(tool.files(tool.RUNTIME)), '작업 사본이 잰 후보와 다르다'
    baseline = json.loads(experience.BASE.read_text())['fields']
    fields = AFTER['fields']
    for number, ids in experience.KNOWN.items():
        sheet = tool.new(number, ids)
        scale = {}
        for row in sheet['fields']:
            key = row['id']
            text = dict(TEXT[key])
            ends = [('gate-left', '낮은 길'), ('high-left', '높은 길')] if number == 1 else [('first-main', '주벽'), ('first-walk', '걷는 길')]
            text['space'] = (area(key), [SPACE, 'docs/rework/comparison.png'])
            text['pacing'] = (pace(key, *ends), [PACE])
            for name, (note, proof) in text.items():
                row['gates'][name].update(observation=filled(note), evidence=refs(proof))
            plan, title = PAIRS[key]
            w, direct = ROUTES['windows'][title], GATES['cases'][plan]['maps'][key]
            numbers = dict(direct_m=direct['metres'][1], direct_s=direct['seconds'][1], side_m=w['metres'], side_s=w['seconds'])
            route = f'docs/rework/evidence/{key}-route.json'
            dump(ROOT / route, dict(runtime=runtime, stage=number, id=key, kind='input-replay', **numbers, direct_plan=plan, side_plan=w['input'], side=title,
                                    optional_skipped=True, rejoined=True))
            entry = dict(verdict='open', choice=filled(text['exploration'][0]), **{'return': RETURN[key]}, combat=filled(text['encounters'][0]), budget=text['pacing'][0],
                         comparison=area(key), **numbers, route_evidence=route)
            entry['baseline_losses'] = sorted(experience.losses(fields[key], baseline[key]))
            lost = set(entry['baseline_losses'])
            if number > 1:
                peer = PEER[key]
                entry.update(previous=peer, losses=sorted(experience.losses(fields[key], experience.metrics(fields[peer]))))
                lost |= set(entry['losses'])
            if lost:
                proof = f'docs/rework/evidence/{key}-losses.json'
                now = experience.metrics(fields[key])
                against = experience.metrics(fields[PEER[key]]) if number > 1 else baseline[key]
                # 다시 잰 값을 그대로 늘어놓는다. 받아들일지는 검수자가 정한다
                result = ', '.join(f'{WORDS[m]} {against[m]:,.2f} → {now[m]:,.2f}' for m in sorted(lost))
                dump(ROOT / proof, dict(runtime=runtime, stage=number, id=key, kind='comparison', losses=sorted(lost),
                                        control=f'후보판 {PEER[key].upper()}' if number > 1 else f'기준판 {key.upper()}', candidate=f'후보판 {key.upper()}', result=result, verdict='open'))
                entry.update(reason=WHY[key], resolution='retested', retest_evidence=proof)
            scale[key] = entry
        for name, (note, proof) in SHARED[number].items():
            sheet['common']['return' if name == 'back' else name].update(observation=note, evidence=refs(proof))
        path = f'docs/rework/scale-{number}.json'
        dump(ROOT / path, dict(runtime=runtime, stage=number, fields=scale))
        sheet.update(runtime=runtime, survey=SPACE, scale_record=path, unverified=OPEN[number])
        notes = [g['observation'] for row in [*sheet['fields'], dict(gates=sheet['common'])] for g in row['gates'].values() if g['observation']]
        assert len(notes) == len(set(notes)), '같은 관찰을 두 번 적었다'
        dump(ROOT / f'docs/evidence/stage{number}-rework.json', sheet)
        print(f'docs/evidence/stage{number}-rework.json', len(notes), '항목', path)


if __name__ == '__main__':
    main()
