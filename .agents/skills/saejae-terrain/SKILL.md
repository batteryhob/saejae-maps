---
name: saejae-terrain
description: "문경새재 Godot 탐험맵을 새로 설계하거나 기존 산길·능선·등반벽·하상·폭포·여울을 고칠 때 /saejae-terrain으로 제작 순서, 데이터 경계, 충돌과 실제 왕복 입력을 검증한다."
disable-model-invocation: true
---

# 문경새재 산길과 계곡 만들기

`/saejae-terrain G 들머리 여울의 양안과 복귀 길 수정`처럼 맵과 플레이어가 할 일을 지정한다. 먼저 [기획서](../../../brief.md), [탐험맵 절차](../saejae-level-review/SKILL.md), 최신 사용자 결정, [역할](../../../AGENTS.md), [제작 지침](../../../CLAUDE.md), [반려 기록](../../../docs/acceptance.md)을 읽는다. 현행 분담에서는 Codex가 아래 절차로 작업 지시와 검수를 맡고 Claude Code가 레벨을 제작한다. 사용자 후속 지시를 우선한다.

## Launch

[공통 절차](../README.md#공통-절차)에서 비교 기준과 사용자 변경을 구별한다. [통합 검증](../saejae-integration-qa/SKILL.md)의 Launch와 Doctor를 마친 셸에서 `qa`, `run`을 이어 쓴다. 후보마다 새 사본을 쓴다.

## Doctor

```sh
project="$run/work/project"
godot --version
```

[맵 루트](../../../src/map_root.gd)는 재입장 때 `_recall()`로 계산을 재사용한다. 아래 `schema_spec / terrain_spec / spike_spec / cap_spec`은 실제 맵을 열지 않는다. 첫 주행 로그의 대상 ID와 `구운 지면을 씀`(`새로 셈함`이면 구운 파일이 없거나 낡았다), 재입장 때의 `셈해 둔 것을 씀`, `playable` 이후 첫 접지와 입력 응답을 확인한다.

실패하면 검사를 중지하고 엔진·대상 사본·임포트 로그를 확인한다. [장면](../../../maps/a.tscn)의 `data_script`가 해당 [DATA](../../../maps/a_data.gd)를 읽는지, 지형·벽·지물 ID에 연결된 `pieces/` 교체가 있는지 확인한다. `Schema.check` 실패는 구조, `check_built` 실패는 생성된 지형과 배치, `_arrival` 실패는 도착 발판, `_dress` 실패는 표현 조립부터 조사한다.

## Drive

1. **보존할 플레이를 먼저 적는다.** [기능별 판정표](features/README.md)에서 영향을 받는 여정을 고른다. 기존 맵은 원래 실패한 입구·방향·입력과 첫 오차 틱을 보존한다. 새 맵은 [작업표](../saejae-level-review/templates/stage-plan.md)에 세 맵의 서로 다른 지형 단면, 길 선택, 귀환 방법과 막혀야 할 지름길을 그린다. 실패를 잡을 수 있는 입력이나 잘못된 데이터 한 건부터 시험한다.
2. **근거를 모양으로 옮긴다.** [자료 목록](../../../docs/sources.md)에서 원자료와 관찰 위치를 확인하고 `why`에 연결한다. 예를 들어 엇갈린 지릉이 앞길을 가렸다가 고개에서 다시 드러내면 굽이 전후 `beats.see/hide`와 역방향 관찰점을 정한다. 사진에서 관찰한 관계, 게임용으로 정한 치수, 직접 측정한 값을 나눠 쓴다.
3. **한 구간씩 만든다.** [출입구와 경로](features/routes.md) → [산과 길의 단면](features/ground.md) → [절벽 접합](features/cliffs.md) → [물길과 여울](features/water.md) 순으로 필요한 단계를 반복한다. 한 곳의 문제는 먼저 해당 맵의 제어점과 인접 요소에서 푼다. 공통 생성기를 바꾸면 같은 원인이 있는 모든 맵과 기존 정상 구간을 다시 검사한다.
4. **작은 검사부터 돌린다.** 아래는 A 한 장의 예다. 수정한 맵마다 `m`에 소문자 ID를 지정한다. 오류가 나오면 해당 단계에서 멈추고 첫 실패를 고친 뒤 원래 입력부터 다시 실행한다.

```sh
m=a
QA_MAP="$m" python3 "$qa" drive "$run" tests/schema_spec.gd
QA_MAP="$m" python3 "$qa" drive "$run" tests/terrain_spec.gd
QA_MAP="$m" python3 "$qa" drive "$run" tests/spike_spec.gd
QA_MAP="$m" python3 "$qa" drive "$run" tests/cap_spec.gd
```

   맵 데이터나 `ground.gd`를 고쳤으면 인계 전에 [지면을 다시 굽고 확인한다](../../../docs/load.md#5-구워-싣는-지면). A~O가 모두 대상이고 낡은 맵만 다시 구워진다. 가져온 뒤에는 새로 launch한 사본에서 아래 두 검사를 돌린다. 잊어도 게임은 새로 셈해 지형이 맞지만, 경고가 뜨고 처음 여는 시간이 늘어난다.

```sh
godot --headless --path "$project" --script res://tools/ground/bake.gd
cp "$project"/maps/?_ground.res maps/
# 새로 launch한 뒤
godot --headless --path "$project" --script res://tools/ground/bake.gd -- --check
python3 "$qa" drive "$run" tests/baked_spec.gd
```

5. **구조와 실제 접지를 구분한다.** 대상별 `structure issues=0`, `built issues=0`, `climbing carry issues=0`과 마지막 `SCHEMA_UNIT`의 거부 사례 수 및 `faults=0`을 확인한다. [Schema.report](../../../src/schema.gd)의 `estimate`는 도달 면적 중 floor 밖 35% 이하, 등반로의 휴식 간격 22 m 이하, 본길 20 m 간격의 양쪽 하늘선이 높은 쪽 35°·낮은 쪽 20° 이상인 표본 80%를 설계 목표로 삼는다. 자동 거부값과 구분한다. `_check_margin`에서 바깥 20 m에 보행으로 닿거나 `_check_truth`의 검사 지점에서 설계와 지면이 1 m 넘게 벌어지면 반려한다. 그 뒤 지면·절벽의 수치와 실제 입력을 따로 검증한다.
6. **표현까지 합쳐 걸어 본다.** 기능별 입력 계획을 실제 게임 사본에 재생한다. 출발·직전 굽이·접합·이탈·뒤돌아보기를 같은 렌더러와 시점으로 남긴다. 돌 운반, 복귀, 우회, 잘못 든 길 탈출과 저장 후 이어하기를 빠뜨리지 않는다. 작성자가 경로를 아는 자동 입력과 초행자의 발견성 평가는 분리한다.

## Evidence

`$run/evidence/sources.json`에 검사별 자료를 연결한다. `drive`와 `capture`는 `command.json`, `godot.log`를 남긴다. `replay`는 `$run/evidence/replay-*`의 `play.log`와 그 아래 `*-saejae/`의 `plan.json`, `results.json`, 회차별 입력과 상태를 남긴다.

맵·요소 ID, 첫 실패 좌표와 틱, 원인, 변경 전후 같은 시점, 수정 후 결과와 미확인 범위를 적는다. 각 기능의 성공 수치와 함께 종료값 0, 엔진 오류 없음, 실제 결과 파일을 확인한다. 충돌 광선만 통과하면 물리 검사만 통과로 적는다. 통과한 카메라 한 곳으로 다른 경로나 맵을 승인하지 않는다.

지형의 물리 계산은 외형을 불러오지 않는다. 공통 생성기·충돌 장면·표면 처리에 손댔다면 [모듈 경계 검사](../../../docs/vistas15/playthrough.md#지형과-그림의-경계)를 따른다. [의존성 검사](../../../tests/vistas15/architecture.py)는 게임 파일을 커밋한 개발 저장소에서 실행한다. `--isolated`는 지형 단독 로딩을, `--bare`는 빈 아트 장면을 넣은 검사 사본 생성을 맡는다. 원본과 이 사본의 [고정 충돌·상호작용 영역](../../../tests/vistas15/collision_digest.gd)이 맵별로 같아야 한다. 지형 자체를 고쳐 전판과 달라진 도형은 구간과 이유를 기록한다.

맵 담당은 하상·수위 계획·접지·동선과 배치 금지 영역을 인계한다. [환경 아트](../saejae-environment-art/SKILL.md)에는 `playable` 뒤 [Land.of(world)](../../../src/geo/land.gd)를 맵마다 한 번 만들어 쓰는 방법, 젖은 경계와 보존할 시선을, [건축물](../saejae-landmarks/SKILL.md)에는 출입 방향·기초·상판·상호작용 ID를 넘긴다. [스테이지 검수](../saejae-level-review/SKILL.md)에 실패·잔여 위험을 반영하고 사용자 검수 상태를 구별한다.

## Cleanup

[통합 검증의 Cleanup](../saejae-integration-qa/SKILL.md#cleanup)을 따른다. 별도 검사에서 `$run/cliff`, `$run/cliff-view`, `$run/return`, `$run/ghi-main`, `$run/g-carry`, `$run/g-rim`, `$run/fords` 아래에 생긴 게임 사본과 프로필은 공통 정리 범위에 들지 않는다. 로그와 촬영 원본, 입력·결과를 보존한 뒤 해당 실행에서 만든 사본만 정리한다.

## Helpers

- [공통 실행기](../saejae-integration-qa/scripts/verify.py)의 `drive`는 스크립트 뒤 인자를 그대로 받는다. `QA_MAP`은 환경변수다. `replay`는 저장소 상대 경로의 계획 JSON 하나를 받는다.
- 별도 검사도 `doctor` 통과 뒤 `$project` 안의 검사기·계획·게임 소스를 함께 쓴다. PATH의 `godot`과 `READY`가 같은 빌드인지 확인한다. 기준판은 Godot 4.7.2다. 설계 문서는 원본에서 읽는다. 격리 사본에는 `docs/`와 `brief.md`가 없다.
- [제작 계약](../../../docs/contracts.md), [지형 결정 기록](../../../docs/terrain.md), [수계 API](../../../docs/hydro/api.md)는 설계 의도를 확인할 때 쓴다. 현재 맵 목록·상수·거부 조건은 해당 커밋의 코드로 대조한다.
