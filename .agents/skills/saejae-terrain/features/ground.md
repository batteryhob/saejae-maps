# 고개가 열리는 산길과 다리 위아래

## Sub-features

1. [감돌벼루](../../../../maps/a_data.gd)처럼 동쪽 +X, 남쪽 +Z, 고도 +Y를 m로 쓴다. 북쪽 거리 `n`은 `z=-n`이다. `bounds`의 면적은 360,000 m² 이하다. 기존 맵의 원점을 옮기면 1.5 m 격자 위의 접합이 모두 달라진다. 최저 보행점과 추락 지점을 대조해 `base_y`와 `kill_y`를 정한다.
2. 주능선과 지릉의 `pts`는 `[x,y,z,왼쪽 경사,오른쪽 경사]`다. 앞뒤 마루의 높이를 달리하고 양쪽 지릉의 코를 엇갈리게 내린다. A의 `a_r_north`가 낮아진 안장 너머로 `a_r_rear`가 솟는 구성을 본다. 첫 굽이·마당·정상에서 같은 쪽을 보고 앞산, 틈, 뒷산이 실제 이동에 따라 다르게 겹치는지 확인한다.
3. `floors`의 길은 `[x,y,z,왼쪽 폭,오른쪽 폭,왼쪽 사면,오른쪽 사면]`이다. 폭 합계 3 m 이상, 종단 30° 이하, 걷는 쪽 사면은 0° 초과 32° 이하, 막을 쪽은 52~80°로 잡는다. `pad`는 `y / tilt / poly`를 쓰고 꼭짓점은 `[x,z,사면]`이다. [Ground.trace](../../../../src/geo/ground.gd)가 곡선 길이로 보간하므로 굽이 안쪽과 바깥쪽을 모두 잰다.
4. 이어지는 바닥은 1 m 이상 겹치고 높이차 0.5 m 이내로 맞춘다. 다른 층은 3 m 이상 띄우며 갈림·단차의 예외는 [`_check_spacing / _check_joints`](../../../../src/schema.gd)를 대조한다. 내려서기 판정은 한 방향이다. 마당의 `clear`와 출구를 확보하고 [상판과 지물 충돌](../../../../src/geo/solids.gd)은 `links`·`solids`와 교체 장면까지 확인한다.

## How to get to it (user POV)

새 게임에서 `a_p1`을 떠나 `a_f1`을 따라 첫 전투터로 내려간다. `a_f3`에서 다리 밑을 지나고, 낮은 끝에서 `a_l1`을 거슬러 올라 `a_f8`로 나간다. 기도 후 이어서 같은 다리를 내려온다. 돌아설 때 도착한 길과 옆길이 구별되는지 본다.

## Driving it with Godot

```sh
QA_MAP=a python3 "$qa" drive "$run" tests/terrain_spec.gd
python3 "$qa" replay "$run" tests/plans/bridge-save.json
python3 -B "$project/tests/handoff/probe.py" --source "$project" \
  --fields a --part yards --out "$run/evidence/a-yards"
python3 "$qa" capture "$run" tests/vistas15/crossing.json a
```

- [지면 검사](../../../../tests/terrain_spec.gd)는 시드 24617의 25,000점과 32칸마다 한 번씩 있는 충돌 구획 경계 양편을 쏜다. `TERRAIN_UNIT`에서 `centre_bad / centre_miss / chunk_bad / chunk_miss / failures`가 모두 0이고 `max_delta`가 0.05 m 이하여야 한다. 최초 누락과 `worst_at`을 지도 좌표로 대응한다.
- [다리 입력](../../../../tests/plans/bridge-save.json)의 새 게임과 이어하기 두 회차에서 저장 지점·접지·귀환을, [전투터 검사](../../../../tests/handoff/README.md)의 `handoff.json`에서 발밑·머리 여유·발차기·출구 왕복을 확인한다. 후자는 1스테이지용이다.
- 마지막 명령은 화면이 필요하다. [고정 시점](../../../../tests/vistas15/crossing.json)의 `bank / upstream / under / shelf` PNG와 접지 좌표를 직접 본다. 이 검사는 플레이어 위치를 지정하므로 보행 증거는 위의 두 회차에 근거한다.

## Gotchas

- 지면 검사에는 벽·상판·나무·건물이 없다. 높은 다리 아래와 위는 XZ가 같다. Y, 첫 충돌 노드, 플레이어의 발과 머리를 함께 기록한다. `a_f3`과 상판이 간섭하면 길의 중심선·상판 높이·양 끝 자락을 함께 맞춘다.
- [이전 반려](../../../../docs/acceptance.md)처럼 넓은 평지에서 길을 직선으로 잘라 갈 수 있거나 비탈 끝에 빠져 못 나오면 주행 성공 후에도 반려한다. 골 입구·중턱·바닥에서 각각 나오는 입력을 확인한다. `rough`는 스키마가 3까지 받아도 `Ground.setup`의 `_gain`은 1.5에서 잘린다. 산 형태는 능선·고개·바닥 간격부터 고친다.
