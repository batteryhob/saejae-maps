문경새재 프로젝트는 brief.md를 먼저 읽는다. 사용자 요청에 따라 Codex는 작업 지시와 검수, 결과 보고를 맡고 레벨 설계와 제작은 로그인된 데스크톱의 Claude Code에 맡긴다. 이 프로젝트의 모델은 Opus 5.6, 추론은 max다. 사용자 후속 지시를 우선한다.

탐험맵을 새로 설계하거나 수정·검수·인계할 때는 brief.md 다음에 .agents/skills/saejae-level-review/SKILL.md를 읽고 적용한다. 다음 스테이지는 새 판정표로 시작한다.

[제작 스킬 목록](.agents/skills/README.md)에서 지형과 동선은 `$saejae-terrain`, 자연물과 채색은 `$saejae-environment-art`, 건축·상호작용 지물은 `$saejae-landmarks`를 선택한다. 실제 플레이와 화면은 `$saejae-integration-qa`로 확인하고, 제작법과 검증 경로가 바뀌면 `$saejae-skill-maintenance`로 갱신한다.
