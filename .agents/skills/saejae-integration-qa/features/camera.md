# 실제 게임 카메라로 외형과 가림 확인

## Sub-features

[촬영기](../../../../tests/vistas15/shots.gd)는 `game`에서 정자 설치 또는 의도한 부재, 기도굴·서낭돌·성황당과 맵별 다리·관문 등을 검사하고 플레이 카메라만 저장한다. [화상 검사](../../saejae-level-review/scripts/seasonal_play.py)의 `png`로 파일 형식, 해상도와 단색 화면을 거른다.

## How to get to it (user POV)

홍예다리를 건너기 전 가까운 석등과 길을 내려다보고, 맞은편에서 진입 방향을 바라본다. 첫 굽이에서 카메라를 더 돌려 후면 실루엣을 본다. 수정 전후 같은 시점에서 상판·바닥 이음새, 등과 인물의 겹침, 근경 먹선과 원경 대비, 날씨 적용을 비교한다.

## Driving it with Godot

```bash
python3 "$qa" capture "$run" tests/vistas15/heads.json a
python3 "$qa" capture "$run" tests/vistas15/endpoints.json co
python3 "$qa" capture "$run" tests/vistas15/thresholds.json cfilo
python3 "$qa" capture "$run" .agents/skills/saejae-integration-qa/references/gate-l.json l
python3 "$qa" capture "$run" .agents/skills/saejae-integration-qa/references/pines-water.json dgi
python3 "$qa" capture "$run" .agents/skills/saejae-integration-qa/references/outlets.json dfgij
python3 "$qa" walk "$run" h
```

[heads.json](../../../../tests/vistas15/heads.json)은 A·B·F의 들목이다. `evidence/camera-*/`에서 a-from, a-to, a-turn PNG 세 장을 열고 `a.json`의 feet, eye, yaw, pitch, fov, assets와 연결한다. `on_floor`와 `ok`, 요청한 태그 전부와 `frames.json`의 픽셀 해시를 확인한다. A는 가상 정자를 추가하지 않아 `pavilion_absent`가 참이다. 해시로 채색 품질을 평가하지 않는다.

[다섯 관문 촬영표](../../../../tests/vistas15/thresholds.json)는 `front`, `open`, `pass`, `view` 순서다. 학둥지봉은 정면 다음에 오른쪽과 왼쪽 사선인 `right`, `left`도 찍는다. 정면에서 석축 양끝이 산으로 이어지는지, 사선에서 오른쪽 봉우리가 처마를 뚫거나 소나무 밑동이 뜨지 않는지 비교한다. 각 맵을 처음부터 찍어야 한다. C는 문짝 없이 안개의 개방값이 0에서 1로 바뀐다. F·I·L·O에서는 석등 6기와 문짝 0°→88°를 확인한다. 마지막 `view`에서 길이 산과 계곡으로 이어져 보이는지, 새 비탈에 뿌리가 뜬 곳이 없는지 눈으로 본다.

[양 끝 관문 촬영표](../../../../tests/vistas15/endpoints.json)로 C 세 장과 O 다섯 장을 확인한다. C는 등반 전이라 `shut`이고 일주문에는 문짝이 없다. O는 해금 조건이 없어 `open`이지만 `ridge`·`far`·`rise`는 0°, `entry`·`door`는 88°다. 눈에 가려 위아래 처마가 한 덩어리로 보이지 않는지 확인한다.

[기도굴 소나무와 물길 촬영표](../references/pines-water.json)는 `dgi`로 13장, 마지막 인자를 `d`로 바꾸면 너럭여울 9장만 찍는다. 수정 전후에 같은 촬영표를 써서 태그별로 발 위치와 카메라의 위치·방향·화각부터 맞춘다. 달라진 시점은 가림이나 카메라 충돌이 변했는지 확인한다.

|화면|확인할 부분|
|---|---|
|`d-grotto`, `d-grove`, `d-near`|기도굴 앞에서 서낭돌로 다가갈 때 왼쪽 소나무의 크기, 겹치는 줄기와 빈 자리의 그림자|
|`d-above`, `d-back`, `d-feet`|물벼랑 위 양방향의 물색·물가, 아래에서 본 낙수와 물보라|
|`d-side`|물벼랑 윗턱을 옆에서 본다. 첫 굽이에서 가닥이 벽으로 접히거나 옆으로 튀어나오면 반려한다.|
|`d-west`, `d-rise`|서쪽 지류 합류부의 수면과 남쪽 턱 아래에서 본 물살|
|`g-rim`, `g-gfall`, `i-rim`, `i-tall`|안개폭포와 큰낙수 각각의 턱 위와 착수점|

[하류 어귀 촬영표](../references/outlets.json)는 D·F·G·I·J 12장이다. 위에서 하류가 보이고, 아래에서 수면 위에 수평 바닥이나 그 그림자가 걸리지 않아야 한다. D의 `front`는 턱 바로 아래, `rise`는 멀리서 본 낙수다. 아래쪽 촬영점에는 검수용으로 인물을 놓는다. 걸어 내려갈 수 있다는 뜻은 아니다. 입구부터 걸어서 끝점과 귀환을 확인한다. 경계 앞에서 시점을 하류로 돌려도 카메라가 밀리지 않아야 한다. 카메라의 광선·구체는 지형을 보고 몸과 돌을 내려놓는 앞쪽 검사는 이동 경계도 본다.

각 화면의 [나무 배치](../../saejae-environment-art/features/stands.md)와 [물길](../../saejae-environment-art/features/water.md) 판정을 따로 적는다. `capture`는 고정 구도다. 이동 중 가림과 물색 변화는 같은 자리에서 양옆으로 돌아보며 확인한다.

물벼랑 위 길과 아래 소처럼 한 위치에 발판이 두 겹이면 여섯째 칸에 출발 높이 Y를 숫자로 쓴다. `d-side`의 X·Z만 쓰면 해발 약 49m인 아래쪽에 선다. 121.6m에서 시작해 실제로 윗길에 접지하고 높이 차가 0.8m 미만인지 검사한다. 관문 동작과는 같은 칸을 공유한다.

다른 지점은 [sites.json](../../../../tests/vistas15/sites.json), [gates.json](../../../../tests/vistas15/gates.json)의 키를 먼저 확인한다. 없는 구도는 별도 계획 파일에 `{"a":[["approach",-228.85,-13.1,-78,-43]]}`처럼 맵별 고유 이름, 발 X·Z, yaw·pitch 각도로 기록하고 새 사본을 만든다. A의 예시 좌표는 다른 맵에 옮기지 않는다.

`capture`는 선택한 입력만 `requested.json`에 저장한 뒤 그 파일로 촬영한다. F·I·L에서는 `unlock`과 `return`을 쓴다. C의 `unlock`은 `climb` 기록을 넣고 골안개가 걷힐 때까지 기다린다. O는 해금 조건이 없다. `unlock`은 `gate=open`을 확인한다. [세 관문 접근](../../../../tests/vistas15/approaches.json)과 F·I의 `gates.json`에선 접근·근접 구도의 `shut`·0°, 해금 직후와 통과·복귀 구도의 `open`·88°도 확인한다. 멀리서 해금한 새 구도는 거리에 따라 왼짝이 닫혀 있을 수 있다. 좌우 시간차와 실제 통과는 [관문 보행 검사](../../saejae-landmarks/features/gate.md)에서 본다.

L의 기본 `approach`는 [전투 마당](../../../../maps/l_data.gd) 한가운데다. `l_dummy7`·`l_dummy8`은 적 후보 위치다. 장면에 표시되지 않는다. [추가 구도](../references/gate-l.json)의 `l-b17`은 같은 맵에서 기획된 관문 조망점이다. `l-arch`와 함께 보면 석축 하단과 홍예의 여유를 구분할 수 있다. 기본 정면 구도도 남긴다.

`walk`에서 H의 기본 길과 숲 안쪽 길을 각각 확인한다. [보행 기록 판독기](../../saejae-level-review/scripts/seasonal_play.py)의 `walks`가 각 경로에서 120틱 접지, 수평 이동 2m 초과 6m 미만, HUD가 보이는 게임 카메라의 PNG와 픽셀 해시를 검사한다. `frames.json`에 경로별 종점과 이동 거리가 남는다. 전 맵은 기본 15개, G~I의 숲 3개, J~O의 고지대 6개로 총 24개다. 경로 추가 시 `nine.gd`와 판독기의 기대 목록을 함께 수정한다.

## Gotchas

`capture`와 `walk` 모두 `player.place`로 시작하며 `walk`는 종점 한 장을 남긴다. 정상 접근과 이동 중 떨림은 [실제 보행](crossing.md)과 [환경 아트 이동 검수](../../saejae-environment-art/features/movement.md)에서 본다. `unlock`은 아이템을 직접 표시하고 `return`은 복귀 위치를 불러온다. 탐험으로 해금했다는 증거가 될 수 없다. `review`는 옛 정자를 더하는 모드다. headless에서는 PNG가 생성되지 않는다. 파일명에 pavilion이 있어도 설치 근거는 게임의 실제 노드와 화면이다.
