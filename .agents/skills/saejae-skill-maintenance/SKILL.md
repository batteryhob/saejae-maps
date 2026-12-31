---
name: saejae-skill-maintenance
description: "문경새재의 제작 스킬과 Godot 코드가 달라졌을 때 색인, 동선, 검증 도구와 증거를 기능별로 다시 대조한다. /saejae-skill-maintenance 뒤에 대상 스킬 또는 변경 범위를 붙인다."
disable-model-invocation: true
---

# 문경새재 제작 스킬 유지관리

[공통 절차](../README.md#공통-절차)와 [제작 스킬 목록](../README.md)에서 대상과 상태의 소유자를 찾는다. 예를 들어 `/saejae-skill-maintenance saejae-landmarks`는 지물의 모든 기능 장을 대상으로 한다. 전체 점검이면 지형·환경 아트·지물·통합 검증 네 색인을 모두 읽는다. 원형은 [pstack 유지관리 스킬](https://github.com/cursor/plugins/blob/3f7f415a493a0d5d42c8a178469f0146e8e7f6a1/harness/pstack/claude-code/skills/maintain-verification-skill/SKILL.md)이다.

## Outcomes

대상 범위와 다음 중 한 결과를 보고한다. 이 표시는 제작 절차의 유지관리 결과다. 게임의 인수 여부는 [판정표](../saejae-level-review/SKILL.md#판정표-실행)에 남긴다.

- **clean**  대상 기능 전부를 소스와 실제 실행으로 확인했다. 고칠 절차가 없다.
- **changed**  입증된 문서·색인·도구 차이를 고쳤고 변경한 절차를 다시 실행했다. 검토할 변경을 한 묶음으로 넘긴다.
- **blocked**  검증을 끝내거나 안전하게 반영할 수 없었다. 시도한 경로, 부족한 조건, 확인한 마지막 상태, 아직 남은 기능을 적는다.

## Edit scope

유지관리 작업에서 고칠 범위는 해당 스킬의 SKILL.md, features, 소유 도구와 호출 연결이다. 본문은 `.agents/skills`에 한 번 두고 Claude Code에서는 해당 파일을 읽도록 한다. 게임이나 인수 기준의 결함은 별도로 재현해 보고한다. 제품 결함 때문에 절차의 기대 결과를 낮추지 않는다. 사용자가 제작까지 함께 요청한 경우에는 별도 작업으로 구분하고 해당 제작 스킬을 적용한다.

## Pass

0. **범위부터 확인한다.** 기준 커밋과 미커밋 변경, 사용자 결정을 확인한다. 한 기능을 추가할 때도 어느 맵에서 누가 어떤 행동을 하는지 실제 소스부터 찾는다. 새 분류가 필요하면 [작성 기준](../README.md#형식의-기준)의 실행 여섯 절, 기능 색인, 사용자 여정 네 절을 사용한다.
1. **색인을 대조한다.** 루트에서 아래 명령을 실행한다. 두 번째 명령은 기준판이 있을 때만 사용한다. `main` 자리에 실제 비교 커밋을 넣을 수 있다.

```bash
audit=.agents/skills/saejae-skill-maintenance/scripts/audit.py
python3 -B "$audit"
python3 -B "$audit" --since main
python3 -B .agents/skills/saejae-skill-maintenance/scripts/test_audit.py
python3 -B -m unittest discover -s .agents/skills/saejae-level-review/scripts
python3 -B .agents/skills/saejae-level-review/scripts/test_fixture.py
```

   전체 목록의 이름과 호출 경로는 `audit.py`의 `SKILLS`, 기능 색인을 갖는 분야는 `FIELDS`에 모은다. 신규 스킬을 등록할 때 이 두 목록의 해당 항목, [선택표](../README.md#용도별-선택) 한 행, 원본과 Claude Code 연결을 함께 갱신한다. 기존 분야의 기능이면 해당 색인과 장만 추가한다. 양쪽 엔트리의 이름과 설명은 같아야 한다. 공통 실행 예시는 [통합 검수](../saejae-integration-qa/SKILL.md)에 한 번만 두고 각 분야에서는 필요한 추가 조건을 쓴다.

   검사는 등록 누락·중복, 깨진 상대 링크·절 제목·호출 경로, 명령의 대상 파일과 촬영 구도, Bash와 셸에 삽입한 Python 구문을 확인한다. `test_audit.py`는 실제 검수 사본을 만들어 식생 배치와 공간 측정 도구가 원본 저장소 없이 시작되는지도 본다. 임시 복사 공간이 필요하다. `--since`의 영향 목록은 직접 연결된 파일을 찾는 출발점이다. 연결되지 않은 새 코드와 간접 참조, 삭제된 호출자도 직접 본다. 정적 검사만으로 clean을 선언할 수 없다.

   검사 범위는 [공통 기록](../saejae-level-review/templates/iteration.md#공통-기록)에 기능 장마다 한 줄씩 적는다. 조작 경로가 여러 장을 겸하면 하나의 로그에서 해당 증거 위치를 각각 가리킨다. 문서에 있는 예시 명령 수와 실제 실행한 기능 수를 섞지 않는다.

   새 맵 또는 계절 경로가 생기면 [전체 보행 검사](../saejae-integration-qa/SKILL.md)에서 요청한 맵의 기본·추가 경로를 모두 본다. 예를 들어 H만 지정해도 숲 안쪽 장면을 확인한다. `frames.json`·실제 PNG·로그를 대조하고, 정상 종료와 각 동작의 검증 상태를 따로 기록한다.

2. **기능별로 소스를 읽는다.** 기능 장마다 독립적인 읽기 검토를 배정한다. 병렬 검토를 할 수 있으면 나누고 조정자가 실행을 맡는다. 각 결과는 사용자 행동, 상태를 쓰고 읽는 파일·함수, 달라진 내용이나 근거 있는 일치, 실제 입력 한 경로의 네 항목이다. 파일 이름·행 번호만 비교하지 않는다.
3. **결과를 합친다.** 대상 폴더의 모든 장에 검토가 있는지 확인한다. 중복 경로는 묶어도 고유 진입점과 실패 조건은 남긴다. 새 장은 [예시](../saejae-integration-qa/features/save.md)처럼 `Sub-features`, `How to get to it (user POV)`, `Driving it with Godot`, `Gotchas`로 작성한다. 추가된 기능과 실제로 없어진 기능을 각각 코드로 근거 짓는다. 임시 실행 기록은 저장소 밖에 둔다.
4. **각 기능을 실행한다.** [검증기](../saejae-integration-qa/SKILL.md)로 Launch → Doctor → 해당 기능의 Drive → Evidence → Cleanup을 따른다. 같은 판본만 공유한다. 이상이 생기면 Doctor부터 다시 하고, 사본을 더 신뢰할 수 없으면 증거를 남기고 새로 만든다. 성공한 경로도 정리 후 로그와 화면이 남아야 한다. 외부 조건으로 도달 불가한 경우 시도한 경로와 실제로 확인한 전제 조건을 기록한다. 시각 기능은 화면을 열어 비교한다.
   기도굴·관문이나 [보행 검사](../../../tools/woodland/audit/nine.gd)의 판정을 고칠 때는 [통합 검증](../saejae-integration-qa/SKILL.md)에서 launch한 `$run`과 GL 화면으로 아래 [대조 검사](scripts/test_finishes.py)를 실행한다. L의 두 경로가 정상 상태로 통과한 뒤 별도 프로세스에서 굴 입구와 관문 벽의 화강암 안료를 목재로 바꾸고 석축의 충돌 레이어를 끈다. 메모리 안에서만 바뀐다. `control`은 실패 0건, `faults`는 세 오류가 각각 두 번씩 검출되어야 한다. 다른 오류나 누락이 있으면 실패다. `FINISH TEST PASS`와 두 로그를 함께 보관한다.

```bash
python3 -B .agents/skills/saejae-skill-maintenance/scripts/test_finishes.py "$run"
```

5. **원인에 맞춰 고친다.** 설명이 틀렸으면 해당 장과 링크, 실행기가 뒤처졌으면 도구와 사용 예를 함께 갱신한다. 고친 실행기는 같은 기능을 다시 실제로 돌린다. 예를 들어 새 지물의 설치가 빠졌다면 게임의 결함이고 촬영표가 옛 좌표를 가리키면 검증 자료의 문제다. 전자를 문서에서 지워 숨기지 않는다.
6. **마무리한다.** 검사와 변경분 검토를 반복하고 실행한 기능 수와 대상 수, 화면 미확인, 미해결 제품 문제, 증거 위치와 결과를 함께 전달한다. 변경이 있을 때만 승인된 저장 절차에 맞춰 한 변경 묶음으로 남긴다. 작업 캐시, 플레이어 저장, 임시 결과는 커밋에서 제외한다.
