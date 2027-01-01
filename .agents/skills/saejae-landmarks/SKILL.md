---
name: saejae-landmarks
description: "문경새재 Godot에서 /saejae-landmarks로 정자·관문·홍예다리·구름다리·석등·성황당·서낭돌·기도굴·모닥불을 만들거나 배치할 때 쓴다. Higgsfield 무채색 원형 가공, 먹선·채색, 지형 접지, 충돌, 점등과 진행 상태를 실제 맵에서 검증한다."
disable-model-invocation: true
---

# 문경새재 지물 제작과 배치

`/saejae-landmarks F 주흘관과 석등의 접지·통과·봄빛 재검`처럼 대상 맵, 지물, 바꾸려는 행동이나 모양을 지정한다. [공통 절차](../README.md#공통-절차)에 따라 변경 범위를 정하고 [지물별 색인](features/README.md)에서 관련 장을 고른다.

## Launch

[통합 검증의 Launch](../saejae-integration-qa/SKILL.md#launch)에서 기준판과 수정판마다 새 사본을 만든다. 같은 셸에서 `$qa`와 `$run`을 이어 쓴다. 맵을 여는 드라이버는 `scene_changed` 뒤 `snapshot().playable`을 확인하고 아직 준비 중이면 `playable`까지 기다린다. 단독 GLB 열기는 게임 준비 판정에서 제외한다.

## Doctor

[공통 Doctor](../saejae-integration-qa/SKILL.md#doctor)를 통과한 뒤 [필수 목록](../../../src/map_root.gd)의 `NEEDED`와 [교체 규약](../../../docs/replacement.md), 실제 파일의 대소문자와 참조를 대조한다. 필수 장면이 빠지면 원래 경로를 복구한다. 필수 검사를 끄거나 빈 대체물로 넘기지 않는다. 일부러 기본 표시를 숨기는 장면의 역할은 지물별 절차에서 확인한다.

## Drive

1. **대상과 기준 화면을 고른다.** `maps/<맵>_data.gd`의 id, 길·시야·진입 조건, `Pieces` 또는 `Props` 경로를 기록한다. 새 후보는 길에서 처음 보이는 곳, 사용할 자리, 되돌아보는 곳을 걷는다. 기존 결함은 그 구간의 실패를 먼저 고정한다. 예를 들어 가까이서는 보이지만 접근 중에는 기둥에 가려지는 돌을 두 방향에서 검사한다.
2. **책임을 나눈다.** 원래 id와 진행은 지도·`Journey`·`src/props`가 맡는다. 기본 충돌은 [지형 모듈](../../../src/geo/solids.gd)이 만들고, 전용 충돌은 `pieces/<맵>/<id>.tscn`, 외형은 `art/<맵>/<id>.tscn`에 둔다. 물건은 [표현 연결](../../../src/view/blockout.gd)의 첫 상태와 후속 `state_changed`를 `Skin.on_state`에서 읽는다. 지형 절개와 통행선 변경은 [지형 제작](../saejae-terrain/SKILL.md)으로 먼저 검토한다. 정자가 쓰는 `annex`를 다른 지물로 덮지 않는다.
   - 새 고정 장애물은 `solids`와 `world` 레이어의 `StaticBody3D`로 잡는다. 기존 `links`의 상판, `*_cave`와 정자 `annex`처럼 전용 배치가 있는 조각은 해당 조각의 기준점과 회전을 따른다. 물건은 바닥 원점·앞 −Z로 만들고 `Area3D` 판정과 충돌을 분리한다. 기존 건물의 로컬 축은 각 절차를 따른다.
   - 외형 루트는 `Node3D`다. 충돌과 게임 카메라를 빼고, 반대로 충돌 조각에는 `Skin`을 미리 넣지 않는다. 다리와 지면은 물건의 상태 신호를 받지 않는다.
   - [장승과 목재 이정표](features/waymarks.md), [모닥불](features/fire.md)은 지도에 적힌 적 후보나 플레이어의 진행 상태와 분리해 지면 외형에 붙인다. 접근로와 귀환로에서 각각 방향과 간격을 확인한다.
3. **원형을 고르고 다듬는다.** [무채색 원형부터 먹선까지](references/gray-to-ink.md)의 대조군과 작업 기록을 사용한다. 위치 변경에는 저장소의 가공 GLB를 재사용한다. 새로 만들 때는 실제 게임 화면과 한국 건축 실례에서 지붕 단면·지지점·사람 크기·빈 통로를 확인한다. 관문처럼 저장소에서 재생성할 수 있는 부재와 외부 무채색 원형이 필요한 부재를 구분한다. 수직 정렬, 지면 기준점, 정면 축, 균등 배율, 열린 부분을 정면·측면·아래에서 확인한다. 채색·외곽선·배경을 굽지 않는다. 원형 ID, 해시, 가공 명령과 결과를 남긴다. 전용 도구가 원본 검증에 실패하면 올바른 원형을 찾거나 새 원형용 가공과 검사를 별도로 만든다.
4. **부재를 나눠 채색한다.** [정자 채색](../../../jeongja/paint.gd)의 `PALETTE`는 `Pine / Maru / Giwa / Granite / Celadon`이다. GLB 표면의 재질명·색소 텍스처와 나뭇결 방향을 확인한다. 미등록 이름이나 텍스처 누락은 오류로 처리한다. [안료 검사](../../../jeongja/test_paint.gd)에서 모든 표면의 이름과 원본 텍스처를 대조한다. [관문 예](../../../gwan/gate.gd)처럼 지정 부재만 [먹선](../../../art/shared/season/ink.gd)의 `trace`를 거쳐 `paint`에 넘긴다. [셰이더](../../../jeongja/pavilion.gdshader)의 붓결, 처마 밑 명암과 모서리 먹선을 같은 계절 정자 옆에서 비교한다. 기와가 목재에 번지거나 윤곽이 겹치면 메시·부재명부터 고친다.
5. **현장에 앉힌다.** 길과 출입구의 축, 네 귀의 높이, 아래에서 본 접촉면, 카메라와 몸의 통과를 확인한다. 그림과 판정이 같은 기준점을 읽게 한다. [잔설](../../../art/shared/season/built.gd)과 [발치 식생](../../../art/shared/season/fringe.gd)은 기존 맵을 따른다. 나무가 겹치면 [환경 아트](../saejae-environment-art/SKILL.md)와 배제 범위를 맞춘다. 멀리 있는 숲까지 다시 뽑지 않는다.
6. **단일 재현부터 영향 범위까지 반복한다.** 해당 장의 가장 작은 검사를 먼저 돌리고 한 원인을 고친 뒤 같은 입력으로 재검한다. 공유 재질·원형·배치를 바꾸면 모든 소비 맵과 미설치 대조군까지 넓힌다. 새 맵은 `NEEDED`, 장면, 배치표, 검사 대상·좌표와 [설치 검사](../../../tests/vistas15/architecture.py)의 `FIELDS`·고정 목록을 함께 점검한다. 새 게임 폴더는 [공통 파일 규칙](../saejae-level-review/scripts/runtime_files.py)의 `RUNTIME`과 `BUILDINGS`에 용도에 맞게 등록한다. [배포 목록](../../../tests/vistas15/inventory.py)에서 게임 원본은 들어가고 검수 장면·테스트와 임포트 캐시는 빠지는지 본다. A~O 고정 검사가 새 맵을 방문했다는 증거가 되지 않는다.

```bash
python3 "$qa" drive "$run" grotto/test_candles.gd
```

위 명령은 초와 재질의 단독 검사다. 실제 맵의 이동·진행과 화면은 [지물별 검사](features/README.md)를 이어서 실행한다.

## Evidence

- `$run/evidence`에 기준 커밋, 작업 차이, 맵·id·접근 방향, 재현 입력, 명령, 결과 로그와 변경 전후 화면을 남긴다. 시작 지점 배치·조건 주입·직접 호출을 명시한다. 출발부터 입력만 사용한 구간과 분리한다.
- [실제 게임 촬영](../../../docs/vistas15/verify.md) 2절의 `game` 모드로 HUD와 플레이어가 보이는 같은 시점에서 접근·접촉·사용 후를 남긴다. 급회전, 근접 먹선, 처마 아래, 반대쪽에서 바라본 접지까지 원본 크기로 본다. 대표 화면은 한 장에 비교하고 원본 경로를 붙인다. 헤드리스·검수 카메라만 있으면 실화면은 미검수다.
- 통행 차단, 조건 우회, 사라져야 할 물체나 빛의 잔류, 그림과 판정의 위치 불일치, 재질 깨짐은 해당 지물에서 재현해 고친다. 수정 뒤 같은 경로와 인접 맵을 다시 확인한다. 아직 확인하지 못한 항목과 이유를 공개한다.

예를 들어 화면을 쓸 수 있는 환경에서 다음 명령으로 세 관문을 촬영한다. [촬영표](../../../tests/vistas15/approaches.json)는 발 위치 x·z와 시선 각도를 지정한다. `unlock`은 해금 상태를 주입하므로 실제 진행은 별도로 걷는다. 다른 지물은 해당 장의 촬영표로 바꾼다. `CAPTURE`와 맵별 JSON의 `assets`는 장면에 메시가 존재하고 표시가 켜졌는지를 확인한다. 화면에서 실제로 보이는 면적·가림·접지는 PNG를 열어 판단한다.

```bash
python3 "$qa" capture "$run" tests/vistas15/approaches.json fil
```

## Cleanup

재가공한 후보와 채택 근거를 `$run/work` 밖에 보존한 뒤 [통합 검증의 Cleanup](../saejae-integration-qa/SKILL.md#cleanup)을 따른다. 성공과 실패 모두 원형의 출처와 검사별 로그, 촬영표와 PNG가 남았는지 확인한다.

## Helpers

[공통 검수](../saejae-integration-qa/SKILL.md)의 실행기와 [지물별 도구](features/README.md)를 쓴다. 새 지물이나 재발한 결함은 해당 장에 재현 경로·거절 조건·실행 명령을 추가하고 실제로 돌린 결과와 함께 [맵 검수](../saejae-level-review/SKILL.md)로 인계한다. 경로나 설치표가 바뀌면 [스킬 유지관리](../saejae-skill-maintenance/SKILL.md)로 다음 회차의 절차도 검증한다.
