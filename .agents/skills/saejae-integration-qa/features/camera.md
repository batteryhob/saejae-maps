# 실제 게임 카메라로 외형과 가림 확인

## Sub-features

[촬영기](../../../../tests/vistas15/shots.gd)는 `game`에서 정자 설치 또는 의도한 부재, 기도굴·서낭돌·성황당과 맵별 다리·관문 등을 검사하고 플레이 카메라만 저장한다. [화상 검사](../../saejae-level-review/scripts/seasonal_play.py)의 `png`로 파일 형식, 해상도와 단색 화면을 거른다.

## How to get to it (user POV)

홍예다리를 건너기 전 가까운 석등과 길을 내려다보고, 맞은편에서 진입 방향을 바라본다. 첫 굽이에서 카메라를 더 돌려 후면 실루엣을 본다. 수정 전후 같은 시점에서 상판·바닥 이음새, 등과 인물의 겹침, 근경 먹선과 원경 대비, 날씨 적용을 비교한다.

## Driving it with Godot

```bash
python3 "$qa" capture "$run" tests/vistas15/heads.json a
python3 "$qa" capture "$run" .agents/skills/saejae-integration-qa/references/gate-l.json l
python3 "$qa" walk "$run" h
```

[heads.json](../../../../tests/vistas15/heads.json)은 A·B·F의 들목이다. `evidence/camera-*/`에서 a-from, a-to, a-turn PNG 세 장을 열고 `a.json`의 feet, eye, yaw, pitch, fov, assets와 연결한다. `on_floor`와 `ok`, 요청한 태그 전부와 `frames.json`의 픽셀 해시를 확인한다. A는 가상 정자를 추가하지 않아 `pavilion_absent`가 참이다. 해시로 채색 품질을 평가하지 않는다.

다른 지점은 [sites.json](../../../../tests/vistas15/sites.json), [gates.json](../../../../tests/vistas15/gates.json)의 키를 먼저 확인한다. 없는 구도는 별도 계획 파일에 `{"a":[["approach",-228.85,-13.1,-78,-43]]}`처럼 맵별 고유 이름, 발 X·Z, yaw·pitch 각도로 기록하고 새 사본을 만든다. A의 예시 좌표는 다른 맵에 옮기지 않는다.

`capture`는 선택한 입력만 `requested.json`에 저장한 뒤 그 파일로 촬영한다. `unlock`과 `return`은 F·I·L 관문에서 사용한다. `unlock`은 `gate=open`을 확인한다. [세 관문 접근](../../../../tests/vistas15/approaches.json)과 F·I의 `gates.json`에선 접근·근접 구도의 `shut`·0°, 해금 직후와 통과·복귀 구도의 `open`·88°도 확인한다. 멀리서 해금한 새 구도는 거리에 따라 왼짝이 닫혀 있을 수 있다. 좌우 시간차와 실제 통과는 [관문 보행 검사](../../saejae-landmarks/features/gate.md)에서 본다.

L의 기본 `approach`는 [전투 마당](../../../../maps/l_data.gd) 한가운데다. 오른쪽의 검은 표적 `l_dummy7`·`l_dummy8`은 유지한다. [추가 구도](../references/gate-l.json)의 `l-b17`은 같은 맵에서 기획된 관문 조망점이다. `l-arch`와 함께 보면 표적에 가리던 석축 하단과 홍예의 여유를 구분할 수 있다. 기본 정면 구도도 남긴다.

`walk`에서 H의 기본 길과 숲 안쪽 길을 각각 확인한다. [보행 기록 판독기](../../saejae-level-review/scripts/seasonal_play.py)의 `walks`가 각 경로에서 120틱 접지, 수평 이동 2m 초과 6m 미만, HUD가 보이는 게임 카메라의 PNG와 픽셀 해시를 검사한다. `frames.json`에 경로별 종점과 이동 거리가 남는다. 전 맵은 기본 15개, G~I의 숲 3개, J~O의 고지대 6개로 총 24개다. 경로 추가 시 `nine.gd`와 판독기의 기대 목록을 함께 수정한다.

## Gotchas

`capture`와 `walk` 모두 `player.place`로 시작하며 `walk`는 종점 한 장을 남긴다. 정상 접근과 이동 중 떨림은 [실제 보행](crossing.md)과 [환경 아트 이동 검수](../../saejae-environment-art/features/movement.md)에서 본다. `unlock`은 아이템을 직접 표시하고 `return`은 복귀 위치를 불러온다. 탐험으로 해금했다는 증거가 될 수 없다. `review`는 옛 정자를 더하는 모드다. headless에서는 PNG가 생성되지 않는다. 파일명에 pavilion이 있어도 설치 근거는 게임의 실제 노드와 화면이다.
