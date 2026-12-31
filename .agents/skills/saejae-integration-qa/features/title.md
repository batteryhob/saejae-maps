# 빈 프로필과 스테이지 선택

## Sub-features

- [project.godot](../../../../project.godot)의 기본 장면과 [제목 화면](../../../../src/main.gd)의 `_show_stage`가 현재 스테이지 저장 여부로 기본 버튼을 고른다.
- [Journey](../../../../src/journey.gd)의 `choose_stage`, `start_new`와 `map_entered`로 선택·이동·착지를 분리한다. 제목에 들어온 시점과 플레이어를 조작할 수 있는 시점을 구분한다.

## How to get to it (user POV)

빈 프로필에서 타이틀을 잠시 둔다. 자동 이동이 없어야 한다. 확인을 한 번 눌러 1스테이지 A 출발점에서 움직인다. 다시 새 프로필로 열어 오른쪽으로 5까지 간 다음 한 번 더 오른쪽을 누른다. 5에 머물면 왼쪽 한 번, 새로 시작으로 J에 들어간다.

## Driving it with Godot

[Launch](../SKILL.md) 자체가 [첫 실행](../../../../tests/first_launch.gd)이다. 5틱 동안 자동 진입 없이 `ui_accept` 한 번, 최대 360틱 대기와 30틱 안정화 후 정확히 한 번 `a/start`가 찍혀야 한다. 제목 이동은 [선택 검사](../../../../tests/highpass/contract/title.gd)로 별도 검증한다.

```bash
python3 "$qa" drive "$run" tests/highpass/contract/title.gd
```

`first-*/godot.log`와 `title-*/godot.log`에서 각각 `FIRST_LAUNCH PASS`, `HIGHPASS`의 양수 검사 수와 `failures=0`을 확인한다. J 입장 직후 스테이지 변경이 거절되고 저장이 없어야 한다.

## Gotchas

타이틀 진행을 건너뛰는 `maps/a.tscn` 직접 실행은 이 오류를 놓친다. 좌우 입력은 3틱 이내 중복을 막는다. 프로필이 이미 있으면 이어하기가 기본이므로 새 프로필로 복구한 뒤 [저장 경로](save.md)는 별도로 확인한다. `absent4`와 `absent5`는 의도적으로 지도를 뺀 전용 검사다. 실제 프로젝트를 훼손하지 않는다.
