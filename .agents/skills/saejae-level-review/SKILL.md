---
name: saejae-level-review
description: "문경새재 스테이지 작업의 시작점. 새 세 맵의 기획·근거·판정표, 기존 맵 변경 범위와 반려 기록, 검증 결과 취합, 아트 착수 판단과 Godot 프로젝트 인계에 사용한다."
---

# 문경새재 스테이지 계획과 인계 판정

저장소에서 `brief.md`부터 읽는다. 사용자 최신 결정과 `AGENTS.md`, `CLAUDE.md`를 확인하고 `docs/acceptance.md`에서 이전 반려 이유를 읽는다. 이 스킬의 기준 경로는 `.agents/skills/saejae-level-review`다. 셸 예제는 저장소 루트 기준이다. 결과·캐시·임시 저장은 프로젝트 밖의 새 작업 폴더에 둔다.

## 작업 범위

[공통 절차](../README.md#공통-절차)에서 기능별 담당과 검수 경로를 고른다. 전체 계획·판정·인계는 여기에서 맡는다. 개별 기능은 해당 장에서 검수한 뒤 [공통 기록](templates/iteration.md#공통-기록)을 판정표에 연결한다. 절차나 도구만 고칠 때는 [유지관리](../saejae-skill-maintenance/SKILL.md)로 이동한다.

- **새 맵**은 [다음 스테이지 제작 순서와 A~F의 실제 실패](references/next-stage.md)를 읽고 [작업 기록](templates/stage-plan.md)을 채운다. 새 세 맵의 ID를 정하고 아래 판정표를 초기화한다. 계류·낙차·여울이 있으면 [3스테이지에서 확인한 수계와 시야 오류](references/summer.md)를 적용한다.
- **수정·검수**는 최신 작업 브랜치와 [건축 통합 기록](../../../docs/vistas15/README.md)을 기준으로 [지형·수계·배치 재검사](references/pre-art.md)를 적용한다. [A~F 기술 기록](../../../docs/final/README.md)은 과거 비교용이다. 공개 원화와 비공개 원화를 구분한다.
- **환경과 식생**은 [환경 아트](../saejae-environment-art/SKILL.md)와 [밀도·군락 기준](references/vegetation.md)을 적용한다. 풀·꽃·억새·전용 관목은 각각 검사하고 가림과 의도한 여백을 구분한다. [참고 그림 전달과 검수](references/art-direction.md) 및 [시점 기록](../../../docs/vistas.md)을 확인한다.
- **건축과 지물**은 [지물 제작](../saejae-landmarks/SKILL.md)에서 배치·채색·기능을 확인한 뒤 [건축 검수 기준](references/architecture.md)을 대조한다.
- **정리·인계**는 [소스 정리와 인계 검증](references/clean-handoff.md)을 적용한다. 검수 증거와 런타임 ZIP을 구분하고 실제 다운로드본을 열어 본다.

## 전체 진행과 모듈 경계

- [지형과 이동](../saejae-terrain/SKILL.md)과 [그림 교체](../../../docs/replacement.md)는 소유자와 판정이 다르다. 공통 코드 변경 시 [이탈·교체와 전체 진행](../saejae-integration-qa/features/transition.md)을 실행한다. 외형만 바꾼 판은 물리·이동·저장 결과를 비교한다. 전체 진행 기록은 스테이지별 타이틀 출발부터 보스 입구까지 남긴다.
- [실행 파일 규칙](scripts/runtime_files.py)은 검수 목록과 ZIP이 함께 사용한다. 게임 파일 추가 시 원본, 임포트 사본, 입력 재생의 세 목록을 대조한다. [통합 검수 사본](../saejae-integration-qa/SKILL.md#launch)에는 전용 도구도 있으므로 그대로 납품하지 않는다.

## 역할과 작업 단위

- 사용자의 최신 역할 지시와 `AGENTS.md`를 따른다. [제작 지시문](templates/claude.md)에는 목표, 문제 구간, 보존 조건, 자료 경로를 담는다. Codex가 현장 결과를 검수하고, 아트 착수의 최종 결정권은 사용자에게 있다.
- 한 스테이지에 서로 다른 탐험맵 세 개를 둔다. 한 번에 한 구간, 한 원인, 한 후보를 수정한다. 병렬 제작자는 서로의 파일·프로필·검사를 덮어쓰지 않는다. 한 맵을 통과시키고 나머지 두 맵을 빠뜨리지 않는다.
- 본편 상태·실제 몹·보스·미니게임·최종 아트는 합의한 범위를 따른다. 연동 규약은 `docs/contracts.md`, 교체 규약은 `docs/replacement.md`에서 확인한다.

## 반려와 인계의 경계

- **재현된 결함**은 지도 버전, 조작, 위치와 그 결과를 붙여 반려한다. 같은 자리에서 의도한 행동이 복구됐는지 다시 본다. 길을 막은 장애물과 조작 계획의 잘못된 목표 높이를 구분한다.
- **측정된 차이**는 영향과 함께 남긴다. 맵 면적, 카메라 회전 각도, 화면에서 보이는 화소 수만으로 반려하지 않는다. 진행 중 실제로 끊기는 지점, 떨어진 뒤의 복귀, 표식을 받은 뒤 다른 쪽으로도 돌아가는 입력을 확인한다.
- **미측정 항목**은 담당자와 재현 조건을 적고 사용자 검수에 넘긴다. 무안내 초행 여부와 실제 계절 미술 적용 여부를 밝힌다. 초행 관찰이 없는 동안 같은 자동 주행을 반복하지 않는다.
- **주관적 의견**은 접근과 복귀 화면을 함께 보여 주고 사용자 판단을 기다린다. 풍경의 선호나 탐험 욕구에 합격선을 임의로 만들지 않는다.
- 변경 구간과 영향을 받는 연결부터 확인한다. 지형과 로직을 합친 뒤 전체 진행을 점검하고 문제가 재현된 부분만 되돌린다. 이전 결과를 활용할 때 원래 버전과 변경 파일을 밝힌다.

## 실행 순서

1. **요청과 범위를 고정한다.** 이전 스테이지의 비교판과 승인 상태, 이번 스테이지의 세 맵 ID와 입출구, 새로 검증할 가설을 적는다. [작업표](templates/iteration.md)를 복사한 뒤 빈 판정표를 만든다. 콘셉트에서 넘겨받은 가설과 사용자가 확정한 조건을 구분한다.
2. **근거를 확보한다.** 제작자가 배치 전에 실제 자료의 해당 부분을 보고 근거표를 먼저 쓴다. 검수자도 원본을 연다. [제작 순서와 관찰 기준](references/production.md)을 적용한다. 자료가 빈 구간은 근거부터 보완한다.
3. **비교 대상을 고정한다.** 현재 소스, 입력, 해상도, 카메라, 저장 상태를 함께 보관한다. 현재 기준판을 보존하고 별도 사본에서 작업한다. 고친 지형마다 대안을 비교한다. 증상을 숨기기 위해 검사점을 옮기거나 기준을 낮추지 않는다.
4. **빠른 검사로 반려한다.** 구조·간격·연결 → 같은 카메라 → 실제 입력 → 경로 가장자리·역방향 순으로 가장 싼 재현부터 한다. 실패는 좌표, 진행 방향, 조작, 프레임, 버전과 함께 돌려보낸다. 같은 원인으로 두 번 실패하면 원인 가정 자체를 별도 실험으로 확인한다. [1스테이지의 반려 사례](references/lessons.md)와 [2스테이지의 실제 입력 검수](references/spring.md)를 확인한다.
5. **최종 후보를 묶어 검수한다.** 채택된 세 맵과 실행 코드를 한 번에 동결한다. [검사 명령과 판정](references/verification.md)을 따른다. 단독 맵 통과 이후에도 왕복과 저장을 다시 확인한다. 화면에서 직접 읽힌 것과 광선 검사 결과를 구분한다.
6. **아트 착수 여부를 맵별로 판정한다.** [규모·탐험·초행 검수](references/space.md)를 적용한다. 각 맵 10개와 공통 7개 항목에 관찰 사실, 증거 파일, 판정을 적는다. 미해결 축소, 미측정 초행, 판정 누락이 있으면 보류한다. 최초 통과, 보상 우회와 귀환, 전투터 및 버전 간 차이를 확인한 후 문제가 남은 구간을 2~5로 되돌린다.
7. **인계한다.** [납품과 후속 검증](references/handoff.md)에 따라 소스, 근거표, 재생 계획, 실제 화면, 정북 상공도와 변경 금지 지점을 함께 묶는다. 공개가 허용된 저장소라면 푸시한 커밋의 ZIP을 새 환경에 다시 풀어 실행하고 링크를 확인한다. 결과를 보관한 후에만 이번 작업의 중복 캐시를 정리한다.

## 판정표 실행

`stage.py`의 판정 범위는 그레이박스에서 아트 착수 전까지다. 식생을 적용했다면 [별도 식생 검수](references/vegetation.md)를 마치기 전까지 결과에 **식생 검수 미완료**를 표시한다. 이동·시야 검사 통과나 나무 수만으로 환경 아트의 완성도를 승인하지 않는다.

아래 명령의 `d e f`는 예시다. 해당 단계의 실제 ID 세 개를 진행 순으로 준다. 새 스테이지가 기존 저장·전환 규약을 확장하는 경우 [이전 단계와의 차이](references/handoff.md)를 먼저 처리한다.

```sh
tool=.agents/skills/saejae-level-review/scripts/stage.py
record="$(mktemp -d)/stage2-candidate.json"
echo "$record"
python3 -B "$tool" init "$record" --stage 2 --maps d e f
python3 -B "$tool" scan "$record"
```

`init`은 빈 판정표를 만든다. 위 예시는 임시 파일을 쓴다. 장기 보존할 후보는 판정표와 대응하는 봉인 파일을 한 쌍으로 관리한다. `scan`은 배치와 소유권을 읽는 구조 검사다. 스캔 시 출력된 `runtime`을 기록한다. 각 `observation`에는 해당 맵의 구체적인 관찰을, `evidence`에는 원본 증거 경로를 적는다. [증거 계약과 재시험 조건](references/space.md)을 적용한다. 초행자가 참여하지 않았으면 `playtest=unmeasured`를 유지한다. 자동 주행으로 대체하면 안 된다.

```sh
python3 -B "$tool" status "$record"  # 보류 시 종료값 2
# 모든 사유를 해결한 새 후보에서만 실행
python3 -B "$tool" seal "$record"
python3 -B "$tool" verify "$record"
```

`status`는 보류 항목을 출력한다. 모두 채워진 경우에는 봉인과 원본이 일치해야 성공한다. `seal`은 미측정·누락·반려·다른 실행본을 거부한다. `verify`도 같은 조건과 변경 여부를 확인한다. 기술 검사 통과만으로 아트 작업을 시작하지 않는다. 과거 봉인은 해당 커밋에서만 재현하며 현재 승인으로 이월하지 않는다.

## 도구 자체의 회귀 검사

```sh
python3 -B .agents/skills/saejae-level-review/scripts/test_stage.py
python3 -B .agents/skills/saejae-level-review/scripts/test_fixture.py
python3 -B .agents/skills/saejae-level-review/scripts/test_runtime_zip.py
python3 -B .agents/skills/saejae-level-review/scripts/test_vegetation.py
python3 -B .agents/skills/saejae-level-review/scripts/test_seasonal_play.py
python3 -B .agents/skills/saejae-level-review/scripts/test_seasonal_views.py
```

마지막 세 명령은 축소목 재사용, 잘못된 식생 장부, 다른 소스 버전의 캡처 혼용, 가려진 단서의 재검사 누락을 포함한 환경 아트 검수 도구의 회귀를 확인한다. [계절별 실제 화면 대조](../../../docs/seasons/verify.md)도 별도로 실행한다.

세 번째 명령은 실제 파일 누락·변조, 외부 경로, 캐시·자료 혼입, 이전 지문과 글꼴 라이선스 누락을 검사한다.

두 번째 명령은 세 개의 가상 ID와 2·1·1 배치를 임시 폴더에서 만든다. 다른 맵의 여우, 잘못된 NPC 종류나 소속, 여분의 장인, 빠진 장면, 엉뚱한 맵 데이터 연결, 검사 파일 누락, 증거 변경이 걸러지는지 확인한다. 가상 자료는 게임이나 판정표로 남지 않는다. `seal`과 `verify`는 현재 프로젝트의 `maps/<id>.tscn` 루트를 트리 밖에서 인스턴스화하고 `src/map_root.gd`와 해당 맵의 `data_script`가 실제 연결됐는지 대조한다. 판정표 자체를 증거로 쓴 경우도 거부한다. 본편이 장면 로더를 교체하면 이 검사와 임시 예제를 함께 갱신한다.

[1스테이지 기술 검수 사례](../../../docs/art-handoff.md) · [1스테이지 판정표](../../../docs/final/stage1.json) · [2스테이지 판정표](../../../docs/final/stage2.json) · [단면, 비탈, 실제 하늘선 측정](../../../tests/viewpoints/README.md)
