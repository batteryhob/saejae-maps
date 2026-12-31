# 문경새재 제작 스킬

[기획서](../../brief.md) → [스테이지 기준](saejae-level-review/SKILL.md#작업-범위) → 필요한 분야의 기능 장 순으로 읽는다. 예를 들어 `$saejae-terrain G 여울을 건넌 뒤 양쪽 복귀 확인`처럼 맵과 행동을 지정한다. Claude Code에서는 `/saejae-terrain`으로 같은 원본을 연다.

## 용도별 선택

|일의 범위|스킬|여기서 결정하는 것|다음에 넘길 것|
|---|---|---|---|
|기획·인계|[saejae-level-review](saejae-level-review/SKILL.md)|세 맵의 역할과 보존 규칙, 근거, 재시험과 인계 범위|[작업표](saejae-level-review/templates/iteration.md), 맵별 판정과 미측정 항목|
|지형·동선|[saejae-terrain](saejae-terrain/SKILL.md)|산·길·등반·하상·수위·도하 판정|[발판·접지·복귀 기록](saejae-terrain/features/README.md)과 배치 가능 영역|
|환경 아트|[saejae-environment-art](saejae-environment-art/SKILL.md)|식생·수면 표현·계절·날씨·채색|[면적별 분포와 보행 화면](saejae-environment-art/features/README.md), 가림과 의도한 여백|
|건축·지물|[saejae-landmarks](saejae-landmarks/SKILL.md)|정자·관문·석등·다리·기도굴·성황당·장승·목재 이정표·불의 배치와 모델|[설치·미설치 대조](saejae-landmarks/features/README.md), 통과와 상호작용|
|실행·회귀|[saejae-integration-qa](saejae-integration-qa/SKILL.md)|동일 판본 격리, 실제 입력·저장·촬영과 모듈 교체 검사|[행동별 결과](saejae-integration-qa/features/README.md), 실패 재현점과 증거|
|절차 유지관리|[saejae-skill-maintenance](saejae-skill-maintenance/SKILL.md)|코드와 절차의 차이, 호출·도구·색인 검사|고친 기능 장과 재실행 결과, 남은 제품 문제|

## 호출 예시

Codex에서는 아래처럼 부른다. Claude Code에서는 첫 글자 `$`를 `/`로 바꾼다. 한 요청이 여러 분야에 걸리면 문제를 처음 재현할 수 있는 스킬부터 열고 관련 기능 장을 연결한다.

```text
$saejae-level-review 3스테이지 세 맵의 역할과 아직 검증하지 않은 동선을 정리해
$saejae-terrain D 서쪽 지류 합류점까지 마른 길과 도하 지점을 구분해
$saejae-environment-art J에서 L로 가며 억새 군락과 탄 나무 비율이 어떻게 바뀌는지 비교해
$saejae-landmarks L 관문 앞 석등 여섯 기의 위치와 문짝이 열릴 때의 통행 폭을 확인해
$saejae-integration-qa A 홍예다리를 건너 기도한 뒤 게임을 다시 열어 반대편까지 돌아가 봐
$saejae-skill-maintenance main에서 바뀐 기능의 검사 절차와 실제 명령이 맞는지 대조해
```

## 공통 절차

1. **범위를 정한다.** [역할](../../AGENTS.md)과 최신 사용자 지시를 확인한다. 한 번에 한 원인을 다룬다. [제작 지시](saejae-level-review/templates/claude.md)에 맵·입력·증상·보존 조건·자료를 적고, 실제 상태를 쓰는 모듈을 먼저 찾는다. 새 스테이지에서만 전체 판정표를 새로 시작한다. 부분 수정은 해당 판본의 영향받는 항목을 다시 연다.
2. **비교판을 남긴다.** 변경 전 커밋과 미커밋 파일, 맵 ID와 입구, 발 위치·방향·시각·입력·저장 상태, 원자료와 실패 조건을 정한다. 변경 뒤 같은 입력으로 처음 달라지는 틱을 찾는다. 공유 코드가 바뀌면 다른 설치 맵과 미설치 맵도 포함한다.
3. **실행한다.** 분야별 본문은 `Launch → Doctor → Drive → Evidence → Cleanup → Helpers` 순서다. [실행 준비](saejae-integration-qa/SKILL.md#launch)는 비교판과 변경판에 한 번씩 한다. 같은 판본의 기능은 같은 사본에서 순차 실행한다. 동시 검사에는 서로 다른 사본을 쓴다. 이상이 생기면 [사본 검사](saejae-integration-qa/SKILL.md#doctor)부터 한다.
4. **증거를 남긴다.** 기능 장에 적힌 사용자 행동, 도달한 상태, 로그·화면을 [공통 기록](saejae-level-review/templates/iteration.md#공통-기록)에 연결한다. 직접 배치한 촬영, 짧은 보행, 타이틀 출발, 기도 후 재실행, 무안내 초행을 구분한다. [정리](saejae-integration-qa/SKILL.md#cleanup) 후 원본 증거를 다시 열어 본다.
5. **결정을 돌려준다.** 재현된 결함은 원인 모듈에서 고친 뒤 같은 조건으로 재시험한다. 관측된 차이, 미측정 항목, 취향은 따로 표시한다. 기술 검수와 사용자 최종 승인은 별도다. 반복된 실수는 해당 기능의 재현 사례와 자동 검사에 반영한다.

## 여러 분야가 겹칠 때

|관찰한 증상|첫 확인|함께 확인할 경계|
|---|---|---|
|기도돌 옆 소나무가 작거나 줄기가 겹쳐 보임|[최종 배치와 수형](saejae-environment-art/features/stands.md)|[같은 시점의 기도굴 세 구도](saejae-integration-qa/features/camera.md)에서 서낭돌과 입구의 여백을 대조한다.|
|물길은 이어지지만 폭포 앞에서 색이 가로로 끊김|[수면과 낙수의 이음부](saejae-environment-art/features/water.md)|[D·G·I 촬영표](saejae-integration-qa/features/camera.md)로 물결이 턱을 넘는 위치와 아래 소를 본다.|
|폭포가 중간에서 끊김|[하상·수면·낙수점](saejae-terrain/features/water.md)|지형상 연결되면 [수면 메시와 물안개](saejae-environment-art/features/water.md)를 확인한다.|
|홍예다리에 걸리거나 길이 가림|[상판·어깨·양끝 석등](saejae-landmarks/features/bridge.md)|[왕복 보행](saejae-integration-qa/features/crossing.md)과 [카메라](saejae-integration-qa/features/camera.md)를 분리한다.|
|D를 떠난 뒤 안개나 식재가 달라짐|[재질과 생성 시점](saejae-environment-art/features/seasons.md)|[빠른 이탈과 충돌 비교](saejae-integration-qa/features/transition.md)에서 정상·즉시 이탈을 대조한다.|
|돌을 들고 넘어간 뒤 저장 상태가 다름|[운반과 기단](saejae-landmarks/features/prayer.md)|[실제 저장과 이어하기](saejae-integration-qa/features/save.md)를 별도로 검증한다.|

## 형식의 기준

[기획서의 pstack 기준](../../brief.md#pstack-및-poteto-역피라미드)과 같은 Cursor 버전을 참조했다.

- [create-verification-skill](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/create-verification-skill/SKILL.md)의 실행·건강 확인·조작·증거·정리·도구, 기능 색인과 사용자 여정 형식을 네 분야에 적용했다. 기존 저장소의 Codex와 Claude Code 경로를 쓴다.
- [maintain-verification-skill](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/maintain-verification-skill/SKILL.md)의 전체 색인 대조, 기능별 소스 검토, 실사용 재검과 판정을 유지관리 절차로 쓴다.
- [architect](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/architect/SKILL.md)와 [poteto-mode](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/poteto-mode/SKILL.md)를 따라 공통 구조와 상태 소유권을 확인한 다음 자동 검사, 실제 실행, 기록, 사람의 검수 순으로 진행한다.

스킬만 점검할 때는 저장소 루트에서 `python3 -B .agents/skills/saejae-skill-maintenance/scripts/audit.py`를 실행한다. 구조 검사 통과와 플레이 검증 결과는 따로 기록한다.
