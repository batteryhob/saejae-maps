# 실제 게임 카메라로 외형과 가림 확인

## Sub-features

[촬영기](../../../../tests/vistas15/shots.gd)는 `game`에서 정자 설치 또는 의도한 부재, 기도굴·서낭돌·성황당과 맵별 다리·관문 등을 검사하고 플레이 카메라만 저장한다. [화상 검사](../../saejae-level-review/scripts/seasonal_play.py)의 `png`로 파일 형식, 해상도와 단색 화면을 거른다.

## How to get to it (user POV)

홍예다리를 건너기 전 가까운 석등과 길을 내려다보고, 맞은편에서 진입 방향을 바라본다. 첫 굽이에서 카메라를 더 돌려 후면 실루엣을 본다. 수정 전후 같은 시점에서 상판·바닥 이음새, 등과 인물의 겹침, 근경 먹선과 원경 대비, 날씨 적용을 비교한다.

## Driving it with Godot

```bash
python3 "$qa" capture "$run" tests/vistas15/heads.json a
```

[heads.json](../../../../tests/vistas15/heads.json)은 A·B·F의 들목이다. `evidence/camera-*/`에서 a-from, a-to, a-turn PNG 세 장을 열고 `a.json`의 feet, eye, yaw, pitch, fov, assets와 연결한다. `on_floor`와 `ok`, 요청한 태그 전부와 `frames.json`의 픽셀 해시를 확인한다. A는 가상 정자를 추가하지 않아 `pavilion_absent`가 참이다. 해시로 채색 품질을 평가하지 않는다.

다른 지점은 [sites.json](../../../../tests/vistas15/sites.json), [gates.json](../../../../tests/vistas15/gates.json)의 키를 먼저 확인한다. 없는 구도는 별도 계획 파일에 `{"a":[["approach",-228.85,-13.1,-78,-43]]}`처럼 맵별 고유 이름, 발 X·Z, yaw·pitch 각도로 기록하고 새 사본을 만든다. A의 예시 좌표는 다른 맵에 옮기지 않는다.

## Gotchas

`player.place`로 시작하므로 정상 접근과 이동 중 떨림은 [실제 보행](crossing.md)과 [환경 아트 이동 검수](../../saejae-environment-art/features/movement.md)에서 본다. `unlock`은 아이템을 직접 표시하고 `return`은 복귀 위치를 불러온다. 탐험으로 해금했다는 증거가 될 수 없다. `review`는 옛 정자를 더하는 모드다. headless에서는 PNG가 생성되지 않는다. 파일명에 pavilion이 있어도 설치 근거는 게임의 실제 노드와 화면이다.
