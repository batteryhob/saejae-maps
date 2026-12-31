# 절벽 발치에서 손을 붙이고 정상까지 오르기

## Sub-features

1. [벽 데이터](../../../../maps/a_data.gd)의 `walls.line`은 벽을 마주 보고 왼쪽부터 `[x,z,발치 y,상단 y]`로 적는다. 높이 12~120 m, `apron` 3~12 m다. [Wall.posts](../../../../src/geo/wall.gd)가 발치만 조절하는 중간점을 걷어낸 뒤 선분 8 m 이상, 꺾임 40° 이하인지 확인한다.
2. 발치 앞의 길을 `apron`까지 잇고 정상 뒤의 길을 덮개와 잇는다. [지면 생성기](../../../../src/geo/ground.gd)의 `_add_band`가 벽선 뒤 5 m를 경계로 발치와 상단을 가른다. 선 뒤 5~11 m의 상단 띠, 양쪽 끝에서 돌아 들어오는 바위와 지면이 맞물려야 한다. 옆에서 발치로 진입하고, 위에서 비스듬히 내려와 틈과 역주행 지름길을 찾는다.
3. `u`는 벽선을 따른 누적 거리이고 `y`는 절대 고도다. `relief`의 `cone / fan`은 윗면의 `out / half`와 아래로 스미는 `root`를 묶어 설계한다. 예를 들어 `a_w2_p1`은 `u=8, y=7, out=2.4, half=2.2, root=6.5`다. `root ≥ 2.5 × out`과 [형태별 규격](../../../../src/schema.gd)의 `_check_relief`를 지키고, 발판 사이 이동과 머리 여유를 본다.
4. `slick.poly`는 `Vector2(u,y)`의 단순 다각형이다. `ways`에 돌출부 ID·경유점·`rim`을 연결한다. 45 m 이상은 세 경로 이상, 그중 두 경로 이상이 턱에 닿아야 한다. `_check_ways`는 한 구간이 젖은 면을 0.2 m 넘게 지나면 거부한다. 실제 벽의 `grip`은 레이어 1·2, `slick`은 레이어 1에만 있어야 한다.

## How to get to it (user POV)

A의 갈림에서 `a_f5`를 따라 `a_w2` 아래로 간다. 고개를 들어 발판을 정하고, 매달려 다음 발판을 살핀 후 쉬었다 다시 붙어 `a_f15`로 빠져나간다. 다른 경로로 `a_f3`에서 폭포턱 `a_w1`을 찾아 물줄기 안쪽에서 손이 미끄러지고 양옆에서 붙는지 확인한다.

## Driving it with Godot

```sh
QA_MAP=a python3 "$qa" drive "$run" tests/cap_spec.gd
python3 -B "$project/tests/cliff/run.py" --source "$project" --out "$run/cliff"
python3 -B "$project/tests/cliff/run.py" --source "$project" \
  --render --out "$run/cliff-view" --compare "$run/cliff"
```

- [절벽 접합 검사](../../../../tests/cap_spec.gd)에서 `CAP_UNIT`의 광선 수가 양수이고 `bad_profiles=0`, `apron_drift=0`이어야 한다. 벽 앞 1.6 m에서 발치 오차 0.4 m 초과, 정상 뒤 0.8~10 m에서 누락 또는 0.1 m마다 높이차 0.125 m 초과면 반려한다. `examples`와 `at` 근처의 발치·턱 단면부터 고친다.
- 뒤의 두 명령은 [A~C 등반 경로](../../../../tests/cliff/cliff.json)와 같은 입력을 사용한다. 마지막은 화면이 필요하다. `summary.json`의 틱별 해시·`climbs`·관문 신호를 대조하고 `play/`의 기본·올려보기·정상 PNG를 눈으로 본다. [접촉 검사](../../../../tests/cliff/README.md)는 손발에서 벽까지 5 cm 이내 접촉을 이동 중 둘 이상, 정지 중 넷 요구한다. 턱을 넘는 동안 카메라가 가슴을 가리거나 다음 발판을 찾을 수 없으면 별도 결함으로 남긴다.

## Gotchas

- 기본 등반 경로는 `a_w2 / b_w1 / c_w1`을 본다. 폭포턱과 새 벽은 `--plan`에 해당 벽의 발치·매달림·정상 전후 입력과 고유 `frame_id`를 담은 별도 파일을 지정한다. `ways`는 검사용 좌표다. 실제로 붙고 쉴 수 있는지는 입력으로 입증한다.
- G 서쪽 턱은 [복구 입력](../../../../tests/summer/recovery/g-west-rim.json)처럼 실패한 전진 동작부터 재현한다. 아래 입력으로 재부착·운반·기도까지 확인한다. 복구 성공과 원래 입력 실패를 둘 다 남긴다.

```sh
python3 -B "$project/tests/spring/qa-travel/play.py" --source "$project" \
  --pad --tail --stage 3 --out "$run/g-rim" "$project/tests/summer/recovery/g-west-rim.json"
```
