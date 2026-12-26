---
name: saejae-level-review
description: 문경새재 1~5스테이지 탐험맵 설계 지시, 그레이박스 제작 추적, 근거 검토, 동선·등반·보상·전투터 검증, 반려와 재시험, 아트 투입 판정 및 다음 스테이지 인계에 사용한다. Use for Saejae Godot level production, iterative QA and art handoff.
---

# 문경새재 탐험맵 제작과 검수

저장소에서 `brief.md`부터 읽는다. 사용자 최신 결정과 `AGENTS.md`, `CLAUDE.md`를 확인하고 `docs/acceptance.md`에서 이전 반려 이유를 읽는다. 이 스킬의 기준 경로는 `.agents/skills/saejae-level-review`다. 셸 예제는 저장소 루트 기준이다. 결과·캐시·임시 저장은 프로젝트 밖의 새 작업 폴더에 둔다.

## 역할과 작업 단위

- **Codex**가 원자료와 기획을 대조하고 작업 범위, 고정할 조건, 반려 사유를 보낸다. 검사, 실행, 증거 수집, 기술 인계, 최종 판정도 맡는다.
- **로그인된 Claude Code**가 실제 레벨 설계와 구현을 맡는다. 이 프로젝트는 Opus 5.6과 추론 max를 쓴다. 별도 후보 사본마다 `claude -p --model claude-opus-5-6 --effort max` 실행과 응답 모델을 확인한다. 세션 정보와 인증 자료는 저장소에 넣지 않는다. 사용할 수 없으면 가능한 검수는 계속하고 제작이 막힌 이유를 따로 보고한다.
- 한 스테이지에 서로 다른 탐험맵 세 개를 둔다. 한 번에 한 구간, 한 원인, 한 후보를 수정한다. 병렬 제작자는 서로의 파일·프로필·검사를 덮어쓰지 않는다. 한 맵을 통과시키고 나머지 두 맵을 빠뜨리지 않는다.
- 본편 상태·실제 몹·보스·미니게임·최종 아트는 합의한 범위를 따른다. 연동 규약은 `docs/contracts.md`, 교체 규약은 `docs/replacement.md`에서 확인한다.

## 실행 순서

1. **요청과 범위를 고정한다.** 이전 스테이지의 비교판과 승인 상태, 이번 스테이지의 세 맵 ID와 입출구, 새로 검증할 가설을 적는다. [작업표](templates/iteration.md)를 복사한 뒤 빈 판정표를 만든다. 콘셉트에서 넘겨받은 가설과 사용자가 확정한 조건을 구분한다.
2. **근거를 확보한다.** 제작자가 배치 전에 실제 자료의 해당 부분을 보고 근거표를 먼저 쓴다. 검수자도 원본을 연다. [제작 순서와 관찰 기준](references/production.md)을 적용한다. 자료가 빈 구간은 근거부터 보완한다.
3. **비교 대상을 고정한다.** 현재 소스, 입력, 해상도, 카메라, 저장 상태를 함께 보관한다. [제작 지시문](templates/claude.md)으로 Claude에 별도 사본을 맡긴다. 고친 지형마다 대안을 비교한다. 증상을 숨기기 위해 검사점을 옮기거나 기준을 낮추지 않는다.
4. **빠른 검사로 반려한다.** 구조·간격·연결 → 같은 카메라 → 실제 입력 → 경로 가장자리·역방향 순으로 가장 싼 재현부터 한다. 실패는 좌표, 진행 방향, 조작, 프레임, 버전과 함께 돌려보낸다. 같은 원인으로 두 번 실패하면 원인 가정 자체를 별도 실험으로 확인한다. [1스테이지의 반려 사례](references/lessons.md)와 [2스테이지의 실제 입력 검수](references/spring.md)를 확인한다.
5. **최종 후보를 묶어 검수한다.** 채택된 세 맵과 실행 코드를 한 번에 동결한다. [검사 명령과 판정](references/verification.md)을 따른다. 단독 맵 통과 이후에도 왕복과 저장을 다시 확인한다. 화면에서 직접 읽힌 것과 광선 검사 결과를 구분한다.
6. **아트 착수 여부를 맵별로 판정한다.** [규모·탐험·초행 검수](references/space.md)를 적용한다. 각 맵 10개와 공통 7개 항목에 관찰 사실, 증거 파일, 판정을 적는다. 미해결 축소, 미측정 초행, 판정 누락이 있으면 보류한다. 최초 통과, 보상 우회와 귀환, 전투터 및 버전 간 차이를 확인한 후 문제가 남은 구간을 2~5로 되돌린다.
7. **인계한다.** [납품과 후속 검증](references/handoff.md)에 따라 소스, 근거표, 재생 계획, 실제 화면, 정북 상공도와 변경 금지 지점을 함께 묶는다. 공개가 허용된 저장소라면 푸시한 커밋의 ZIP을 새 환경에 다시 풀어 실행하고 링크를 확인한다. 결과를 보관한 후에만 이번 작업의 중복 캐시를 정리한다.

## 판정표 실행

아래 명령의 `d e f`는 예시다. 해당 단계의 실제 ID 세 개를 진행 순으로 준다. 새 스테이지가 기존 저장·전환 규약을 확장하는 경우 [이전 단계와의 차이](references/handoff.md)를 먼저 처리한다.

```sh
tool=.agents/skills/saejae-level-review/scripts/stage.py
record=docs/evidence/stage2-candidate.json
python3 -B "$tool" init "$record" --stage 2 --maps d e f
python3 -B "$tool" scan "$record"
```

`init`은 빈 판정표를 만든다. `scan`은 배치와 소유권을 읽는 구조 검사다. 스캔 시 출력된 `runtime`을 기록한다. 각 `observation`에는 해당 맵의 구체적인 관찰을, `evidence`에는 원본 증거 경로를 적는다. [증거 계약과 재시험 조건](references/space.md)을 적용한다. 초행자가 참여하지 않았으면 `playtest=unmeasured`를 유지한다. 자동 주행으로 대체하면 안 된다.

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
```

두 번째 명령은 세 개의 가상 ID와 2·1·1 배치를 임시 폴더에서 만든다. 다른 맵의 여우, 잘못된 NPC 종류나 소속, 여분의 장인, 빠진 장면, 엉뚱한 맵 데이터 연결, 검사 파일 누락, 증거 변경이 걸러지는지 확인한다. 가상 자료는 게임이나 판정표로 남지 않는다. `seal`과 `verify`는 현재 프로젝트의 `maps/<id>.tscn` 루트를 트리 밖에서 인스턴스화하고 `src/map_root.gd`와 해당 맵의 `data_script`가 실제 연결됐는지 대조한다. 판정표 자체를 증거로 쓴 경우도 거부한다. 본편이 장면 로더를 교체하면 이 검사와 임시 예제를 함께 갱신한다.

[1스테이지 기술 검수 사례](../../../docs/art-handoff.md) · [현재 보류 판정표](../../../docs/evidence/stage1-review.json) · [단면, 비탈, 실제 하늘선 측정](../../../tests/viewpoints/README.md)

## 참고 아트가 있는 작업

[원본 전달 확인과 사계절별 검사](references/art-direction.md)를 제작 지시 전에 읽는다. 같은 조망을 실제 게임 카메라로 다시 찍을 수 있도록 [1스테이지 조망 기록](../../../docs/vistas.md)의 입력 기준과 판정 과정을 활용한다. 새 스테이지의 구도와 숫자는 해당 지형에서 다시 정한다.
