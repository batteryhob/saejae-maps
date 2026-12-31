# 문경새재 제작 스킬

저장소 루트의 [brief.md](../../brief.md)에서 최신 결정과 역할을 확인한다. Codex에서는 이름 앞에 `$`, Claude Code에서는 `/`를 붙인다. 파일로 작업할 때는 아래 본문부터 읽는다. 원본은 이 폴더에 있고 [.claude/skills](../../.claude/skills)는 호출만 연결한다.

|호출할 이름|시작할 일|작업 예시|
|---|---|---|
|[saejae-level-review](saejae-level-review/SKILL.md)|스테이지 전체 범위와 인계 판정|새 세 맵의 판단 근거, 이전 반려와 검증 계획부터 잡아 줘|
|[saejae-terrain](saejae-terrain/SKILL.md)|[지형과 이동](saejae-terrain/features/README.md)|G 폭포가 끊기는 지점에서 상류와 하상을 따라가고 양쪽으로 다시 올라와 봐|
|[saejae-environment-art](saejae-environment-art/SKILL.md)|[자연물과 채색](saejae-environment-art/features/README.md)|D와 E에서 가까운 나무가 겹치거나 갑자기 바뀌는 구간을 같은 보행으로 비교해 줘|
|[saejae-landmarks](saejae-landmarks/SKILL.md)|[지물 제작과 배치](saejae-landmarks/features/README.md)|관문 기와 밑을 정자와 대조해 다듬고 F·I·L의 문과 석등을 확인해 줘|
|[saejae-integration-qa](saejae-integration-qa/SKILL.md)|[실행·보행·저장·게임 화면](saejae-integration-qa/features/README.md)|A 다리 양방향, 기도 후 이어하기와 복귀, 세 시점의 원본 화면을 남겨 줘|
|[saejae-skill-maintenance](saejae-skill-maintenance/SKILL.md)|스킬과 제품 사이의 차이 점검|변경된 함수와 입력 경로를 확인하고 지물 스킬의 모든 기능을 재현해 줘|

## 여러 분야가 겹칠 때

1. **지형·이동**에서 플레이어의 발 위치, 충돌, 출입구와 상태의 소유자를 먼저 확정한다. 예를 들어 하상과 낙수 연결은 수계 데이터로 고친다.
2. **환경 아트와 지물**에서 같은 기준점에 외형을 붙인다. 포말·젖은 바위는 물길을 읽고, 홍예다리의 아치는 기존 상판과 밑길을 보존한다. 지형과 지물에서 같은 저장 상태를 따로 관리하지 않는다.
3. **통합 검증**에서 기준판과 변경판을 실제 게임으로 같은 위치·방향·입력으로 비교한다. 증거 폴더는 매번 새로 만든다. 제작자가 본 화면, 실제 입력으로 도달한 구간과 아직 사람이 볼 항목을 나눠 전달한다.
4. **인계**에는 기존 스테이지 장부와 사용자의 검수 기준을 적용한다. 코드나 재현법이 달라지면 **유지관리**에서 해당 기능 장과 검증 명령을 함께 고친다.

## 형식의 기준

[기획서의 pstack 기준](../../brief.md#pstack-및-poteto-역피라미드)과 같은 Cursor 버전을 참조했다.

- [create-verification-skill](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/create-verification-skill/SKILL.md)의 실행·건강 확인·조작·증거·정리·도구, 기능 색인과 사용자 여정 형식을 네 분야에 적용했다. 기존 저장소의 Codex와 Claude Code 경로를 쓴다.
- [maintain-verification-skill](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/maintain-verification-skill/SKILL.md)의 전체 색인 대조, 기능별 소스 검토, 실사용 재검과 판정을 유지관리 절차로 쓴다.
- [architect](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/architect/SKILL.md)와 [poteto-mode](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/poteto-mode/SKILL.md)를 따라 공통 구조와 상태 소유권을 확인한 다음 자동 검사, 실제 실행, 기록, 사람의 검수 순으로 진행한다.

스킬만 점검할 때는 저장소 루트에서 `python3 -B .agents/skills/saejae-skill-maintenance/scripts/audit.py`를 실행한다. 구조 검사 통과와 플레이 검증 결과는 따로 기록한다.
