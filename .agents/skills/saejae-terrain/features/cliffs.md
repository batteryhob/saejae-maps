# 절벽 발치에서 손을 붙이고 정상까지 오르기

## Sub-features

1. [벽 데이터](../../../../maps/a_data.gd)의 `walls.line`은 벽을 마주 보고 왼쪽부터 `[x,z,발치 y,상단 y]`로 적는다. 높이 12~120 m, `apron` 3~12 m다. [Wall.posts](../../../../src/geo/wall.gd)가 발치만 조절하는 중간점을 걷어낸 뒤 선분 8 m 이상, 꺾임 40° 이하로 설계한다. `_check_wall`은 40.1° 초과를 거부한다.
2. 발치 앞의 길을 `apron`까지 잇고 정상 뒤의 길을 덮개와 잇는다. [지면 생성기](../../../../src/geo/ground.gd)의 `_add_band`가 벽선 뒤 5 m를 경계로 발치와 상단을 가른다. 선 뒤 5~11 m의 상단 띠, 양쪽 끝에서 돌아 들어오는 바위와 지면이 맞물려야 한다. 옆에서 발치로 진입하고, 위에서 비스듬히 내려와 틈과 역주행 지름길을 찾는다.
3. `u`는 벽선을 따른 누적 거리이고 `y`는 절대 고도다. `relief`의 `cone / fan`은 윗면의 `out / half`와 아래로 스미는 `root`를 묶어 설계한다. 예를 들어 `a_w2_p1`은 `u=8, y=7, out=2.4, half=2.2, root=6.5`다. [`_check_relief`](../../../../src/schema.gd)에서 두 형태 모두 `out` 1.5~3.5 m, `root ≥ 2.5 × out`이다. `half`는 `cone`에서 `out`의 1.2배 이하, `fan`에서 1.5~4배다. 발판 사이 이동과 머리 여유를 본다.
4. `slick.poly`는 `Vector2(u,y)`의 단순 다각형이다. `ways`에는 이 벽의 `cone / fan` ID와 `Vector2(u,y)` 경유점을 쓴다. 첫 점의 u에서 발치가 자동으로 추가되며 정상에 닿는 경로만 마지막에 `rim`을 둔다. 경유점은 휴식 간격을 초기화하지 않는다. 45 m 이상은 세 경로 이상, 그중 두 경로 이상이 턱에 닿아야 한다. `_check_ways`는 한 구간이 젖은 면을 0.2 m 넘게 지나면 거부한다. 실제 벽의 `grip`은 레이어 1·2, `slick`은 레이어 1에만 있어야 한다.

## How to get to it (user POV)

A의 갈림에서 `a_f5`를 따라 `a_w2` 아래로 간다. 고개를 들어 발판을 정하고, 매달려 다음 발판을 살핀 후 쉬었다 다시 붙어 `a_f15`로 빠져나간다. 다른 경로로 `a_f3`에서 폭포턱 `a_w1`을 찾아 물줄기 안쪽에서 손이 미끄러지고 양옆에서 붙는지 확인한다.

## Driving it with Godot

```sh
QA_MAP=a python3 "$qa" drive "$run" tests/cap_spec.gd
python3 -B "$project/tests/cliff/run.py" --source "$project" --out "$run/cliff"
python3 -B "$project/tests/cliff/run.py" --source "$project" \
  --render --out "$run/cliff-view" --compare "$run/cliff"
```

- [절벽 접합 검사](../../../../tests/cap_spec.gd)에서 `CAP_UNIT`의 광선 수가 양수이고 `bad_profiles=0`, `apron_drift=0`이어야 한다. 벽 앞 1.6 m에서 발치 오차 0.4 m 초과, 정상 뒤 0.8~10 m에서 누락 또는 0.1 m마다 높이차 0.125 m 초과면 반려한다. `examples`와 `at`은 정상 뒤의 단면과 최대 높이차를 가리킨다. `apron_drift`는 발치 실패 수만 기록한다. 각 벽의 시작과 끝에서 각각 네 표본씩 건너뛴 부분과 `pieces/` 교체면은 실제 맵에서 따로 확인한다.
- 뒤의 두 명령은 [A~C 등반 경로](../../../../tests/cliff/cliff.json)와 같은 입력을 사용한다. 마지막은 화면이 필요하다. `summary.json`의 틱별 해시·`climbs`·관문 신호를 대조하고 `play/`의 기본·올려보기·정상 PNG를 눈으로 본다. [접촉 검사](../../../../tests/cliff/README.md)는 손발에서 벽까지 5 cm 이내 접촉을 이동 중 둘 이상, 정지 중 넷 요구한다. 턱을 넘는 동안 카메라가 가슴을 가리거나 다음 발판을 찾을 수 없으면 별도 결함으로 남긴다.

## Gotchas

- [Wall.build](../../../../src/geo/wall.gd)가 정한 충돌과 [Surface.shell](../../../../src/view/surface.gd)이 그린 표면을 따로 확인한다. 겨울과 [K의 마른 폭포](../../../../art/shared/season/dusk/dusk.gd)에서 [계절 처리](../../../../art/shared/season/grove.gd)의 `_slick`은 메시 순서 대신 `body=slick` 메타데이터를 읽는다. 벽 그림을 갈아 끼울 때 이 표시를 보존한다. 물빛이 사라져도 붙지 못하는 면과 실제로 붙는 양옆의 경계를 다시 입력해 본다.
- 기본 등반 경로는 `a_w2 / b_w1 / c_w1`을 본다. [입력 검증기](../../../../tests/play.py)는 직접 진입을 A~C로 제한한다. `--plan`은 `runs` 한 회만 받는다. A 폭포턱 등 별도 벽은 `<벽ID>_base_normal / <벽ID>_base_up`과 매달린 위치의 `_normal / _up`을 짝지어 `frame_id`에 넣는다. [정상 촬영](../../../../tests/cliff/cliff.gd)은 `<벽ID>_top`으로 자동 기록된다. D 이후는 아래 스테이지별 패드 주행기를 쓰고 동일한 사진·손발 검사까지 수행했는지 구분한다.
- G 서쪽 턱은 [현행 운반](../../../../tests/summer/g/carry-wall-pad.json)과 [과거 실패 복구](../../../../tests/summer/recovery/g-west-rim.json)를 따로 본다. 복구 검사는 세 번째 발판에서 정면 180틱 뒤에도 바닥에 서 있다고 가정한다. 이미 재부착했다면 해당 틱의 상태와 이유를 남기고 [현재 경로](../../../../tests/summer/README.md)의 정상 도착·적층·기도 결과를 별도로 판정한다.

```sh
python3 -B "$project/tests/spring/qa-travel/play.py" --source "$project" \
  --pad --tail --stage 3 --out "$run/g-carry" "$project/tests/summer/g/carry-wall-pad.json"
python3 -B "$project/tests/spring/qa-travel/play.py" --source "$project" \
  --pad --tail --stage 3 --out "$run/g-rim" "$project/tests/summer/recovery/g-west-rim.json"
```
