# 고개가 열리는 산길과 다리 위아래

## Sub-features

1. [감돌벼루](../../../../maps/a_data.gd)처럼 동쪽 +X, 남쪽 +Z, 고도 +Y를 m로 쓴다. 북쪽 거리 `n`은 `z=-n`이다. `bounds`의 면적은 360,000 m² 이하다. 기존 맵의 원점을 옮기면 1.5 m 격자 위의 접합이 모두 달라진다. 지형 바탕 `base_y`와 추락 경계 `kill_y`를 구분한다. 길 제어점과 `pad.y`는 `kill_y`보다 최소 1 m 높아야 한다.
2. 주능선과 지릉의 `pts`는 `[x,y,z,왼쪽 경사,오른쪽 경사]`다. 인접 제어점은 평면상 1 m 이상 띄우고 두 경사는 0° 초과 85° 미만으로 둔다. 앞뒤 마루의 높이를 달리하고 양쪽 지릉의 코를 엇갈리게 내린다. A의 `a_r_north`가 낮아진 안장 너머로 `a_r_rear`가 솟는 구성을 본다. 첫 굽이·마당·정상에서 같은 쪽을 보고 앞산, 틈, 뒷산이 실제 이동에 따라 다르게 겹치는지 확인한다.
3. `floors`의 길은 `[x,y,z,왼쪽 폭,오른쪽 폭,왼쪽 사면,오른쪽 사면]`이다. 양쪽 폭은 각각 양수이고 합계 3 m 이상이다. 종단은 30° 이하로 설계하며 `_check_floor`는 보간 후 30.1° 초과를 거부한다. 걷는 쪽 사면은 0° 초과 32° 이하, 막을 쪽은 52~80°로 잡는다. `pad`의 `tilt`는 평면 기울기 벡터를 쓰고 `poly`는 `[x,z,사면]`으로 첫 점을 끝에 반복하지 않는다. [Ground.trace](../../../../src/geo/ground.gd)가 곡선 길이로 보간하므로 굽이 안쪽과 바깥쪽을 모두 잰다.
4. 이어지는 바닥은 1 m 이상 겹치고 높이차 0.5 m 이내로 맞춘다. 높이가 0.5 m 넘게 다른 층은 **수평으로** 3 m 이상 띄운다. [`_check_spacing / _check_joints`](../../../../src/schema.gd)에서 합류점 15 m 이내와 벽 주변 고저차 6 m 초과의 간격 예외를 대조한다. `_drops`의 내려서기는 수평 6 m 이내, 낙차 0.5 m 초과 8 m 이내인 한 방향이다. 복귀 동선은 따로 잇는다. 마당의 `clear`와 출구를 확보하고 [상판과 지물 충돌](../../../../src/geo/solids.gd)은 `links`·`solids`와 교체 장면까지 확인한다.

[관문](../../saejae-landmarks/features/gate.md)을 넓히면 앞마당, 석축이 닿는 양쪽 비탈, 문 안쪽의 평탄면, 건너편 경관 길을 나눠 맞춘다. [플레이어 경계](../../../../src/geo/pass_limit.gd)는 실제 지면과 충돌 상자 기준으로 검사한다. 진입 전후 길을 막는 땅을 덧대지 않는다. `gate_walk.gd`의 `peak`, `cover`, `crossfall`, `trail`, `limit`과 고정 시점을 대조한다.

학둥지봉은 석축 끝에서만 높이를 재면 왼쪽에 얇은 벽만 남아도 통과한다. `gate_walk.gd`는 관문 중심에서 왼쪽 14~22 m에 걸쳐 석축 옆 비탈의 최저 높이(`shoulder`), 바깥 마루의 높이(`crest`), 학둥지턱 쪽 골의 깊이(`hollow`)를 함께 잰다. 아래 등반 벽 `o_w6`의 발판을 줄이면 돌 운반 경로가 끊길 수 있다. [두 번째 돌 운반](../../../../tests/winter/o/stone2.json)을 겨울 전용 실행기로 재생하고 관문 정면과 양쪽 사선, 문 너머를 확인한다. 기단에서 기도굴로 갈 때는 굴 입구를 경유해야 한다.

오른쪽은 [관문 보행 검사](../../../../tests/vistas15/gate_walk.gd)에서 문 중심과 진입 쪽 4 m 지점의 두 단면을 잰다. 문턱 높이를 기준으로 오른쪽 14~28 m의 비탈 최저점(`right_shoulder`)은 4 m, 22~32 m의 등허리 최저점(`right_back`)은 10 m를 넘어야 한다. 오른쪽 22~44 m, 문 앞뒤 6 m 안에서 2 m 간격으로 잰 최고점(`right_crest`)은 25 m를 넘어야 한다.

```sh
python3 -B tests/winter/run.py tests/winter/o/stone2.json --stage 5 --pad --partial --out "$run/work/stone2" --source "$project"
```

## How to get to it (user POV)

새 게임에서 `a_p1`을 떠나 `a_f1`을 따라 첫 마당로 내려간다. `a_f3`에서 다리 밑을 지나고, 낮은 끝에서 `a_l1`을 거슬러 올라 `a_f8`로 나간다. 기도 후 이어서 같은 다리를 내려온다. 돌아설 때 도착한 길과 옆길이 구별되는지 본다.

## Driving it with Godot

```sh
python3 -B "$project/tests/reaudit/space/run.py" --source "$project" --maps a --out "$run/evidence/space-a.json"
QA_MAP=a python3 "$qa" drive "$run" tests/terrain_spec.gd
QA_MAP=a python3 "$qa" drive "$run" tests/spike_spec.gd
python3 "$qa" drive "$run" tests/hydro/placement.gd a '{output}/a-land.json'
python3 "$qa" replay "$run" tests/plans/bridge-save.json
python3 -B "$project/tests/handoff/probe.py" --source "$project" \
  --fields a --part yards --out "$run/evidence/a-yards"
python3 "$qa" capture "$run" tests/vistas15/crossing.json a
```

- [면적 검사](../../../../tests/reaudit/space/run.py)는 [연결 격자](../../../../tests/reaudit/space/grid.gd)를 1.5 m 간격으로 잰다. `--maps a`는 부분 검사다. 인계 때는 이 옵션을 빼고 새 파일로 전 맵을 잰다. 전후 `fields`에서 맵별 `walkable_m2`, 본길에서 6 m 넘게 떨어진 `off_main_gt6_m2`, 그중 주변 6 m가 열려 있는 `off_main_core6_m2`, `main_rise_m`, `arena_radii_m`을 대조한다. 경계가 넓어도 실제 활동 공간은 줄 수 있다. 줄어든 구간의 양방향 입력과 [전 단계 비교](../../saejae-level-review/references/space.md)를 남긴다. 격자에는 다리의 상하 겹침과 등반 동작이 담기지 않는다.
- [지면 검사](../../../../tests/terrain_spec.gd)는 시드 24617의 25,000점과 32칸마다 한 번씩 있는 충돌 구획 경계 양편을 쏜다. `TERRAIN_UNIT`에서 `centre_bad / centre_miss / chunk_bad / chunk_miss / failures`가 모두 0이고 `max_delta`가 0.05 m 이하여야 한다. 최초 누락과 `worst_at`을 지도 좌표로 대응한다.
- [바늘 검사](../../../../tests/spike_spec.gd)는 홀로 솟은 격자점을 낮춘 전후를 실제 삼각형으로 견준다([T-18](../../../../docs/terrain.md)). `SPIKE_UNIT failures=0`이면 돋운 점, 바뀐 대각선, 새로 생기거나 없어진 걷는 면이 없다. `SPIKE_MAP`의 `left`는 길·벽·마루·대각선을 지키느라 2 m 넘게 남긴 점의 수다. 새 바늘이 보이면 `LONE`을 줄이지 말고 그 자리의 능선과 벽 데이터부터 본다.
- [배치 검사](../../../../tests/hydro/placement.gd)는 맵 ID와 출력 경로 순이다. `same=true`, `conflicts / leaks / mismatches / invalid_accepted`가 0이고 `protected_samples`에 `a_l1`이 있는지 확인한다. [Land.at](../../../../src/geo/land.gd)의 `pos`는 상판 아래 땅이다. `deck`과 실제 첫 충돌로 상판 위치를 구분한다.
- [다리 입력](../../../../tests/plans/bridge-save.json)의 새 게임과 이어하기 두 회차에서 저장 지점·접지·귀환을, [마당 검사](../../../../tests/handoff/README.md)의 `handoff.json`에서 발밑·머리 여유·출구 왕복을 확인한다. 후자는 A~C 중 `--fields`에 지정한 맵의 마당로 플레이어를 옮겨 검사한다. 현 예시는 A만 다룬다.
- 마지막 명령은 화면이 필요하다. [고정 시점](../../../../tests/vistas15/crossing.json)의 `bank / upstream / under / shelf` PNG와 접지 좌표를 직접 본다. 이 검사는 플레이어 위치를 지정하므로 보행 증거는 위의 두 회차에 근거한다.

## Gotchas

- 지면 검사에는 벽·상판·나무·건물이 없다. 높은 다리 아래와 위는 XZ가 같다. Y, 첫 충돌 노드, 플레이어의 발과 머리를 함께 기록한다. `a_f3`과 상판이 간섭하면 길의 중심선·상판 높이·양 끝 자락을 함께 맞춘다.
- [이전 반려](../../../../docs/acceptance.md)처럼 넓은 평지에서 길을 직선으로 잘라 갈 수 있거나 비탈 끝에 빠져 못 나오면 주행 성공 후에도 반려한다. 골 입구·중턱·바닥에서 각각 나오는 입력을 확인한다. `rough`는 스키마가 3까지 받아도 `Ground.setup`의 `_gain`은 1.5에서 잘린다. 산 형태는 능선·고개·바닥 간격부터 고친다.
