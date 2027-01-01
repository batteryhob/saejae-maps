---
name: saejae-integration-qa
description: "문경새재 Godot에서 출시 후보나 변경한 맵의 첫 실행, 실제 입력과 저장 복귀, 다리 왕복, 게임 카메라와 설치 누락을 검증한다. /saejae-integration-qa로 호출하거나 제작 스킬의 증거를 모을 때 사용한다."
disable-model-invocation: true
---

# 문경새재 통합 검증

[공통 절차](../README.md#공통-절차)와 [인수 기준](../../../docs/acceptance.md)에 따라 [기능 색인](features/README.md)에서 변경점과 맞닿은 모든 동선을 고른다. 저장소 루트의 Bash에서 실행한다.

1. 수정 전 사용자가 보거나 조작할 수 있는 문제 하나를 같은 맵·입력으로 재현한다. 커밋, 로컬 변경, 계절, 카메라와 기대한 상태 변화를 적는다.
2. [지형](../saejae-terrain/SKILL.md), [환경 아트](../saejae-environment-art/SKILL.md), [지물](../saejae-landmarks/SKILL.md)의 해당 검사로 원인을 좁힌다. 공유 파일을 건드렸다면 설치 경로가 다른 맵과 미설치 맵도 대조한다.
3. 수정판은 새 폴더에 동결한다. 화면·물리 연결이나 비동기 처리가 바뀌면 [이탈과 모듈 교체 검사](features/transition.md)를 추가한다. 실패한 입력부터 다시 돌리고 연결부 양쪽, 재진입, 세 맵 간 진행을 확인한다. 인계 때는 [기존 스테이지 판정표](../saejae-level-review/SKILL.md)까지 채운다.

## Launch

Git 작업 사본, Python 3.10 이상, PATH의 Godot 4.7.2가 기준이다. 그래픽 검사는 추가로 Pillow와 OpenGL 3 호환 디스플레이가 필요하다. 예시는 Linux 기준이다.

```bash
set -euo pipefail
qa=.agents/skills/saejae-integration-qa/scripts/verify.py
run=$(mktemp -d)
project="$run/work/project"
echo "$run"
python3 "$qa" launch "$run"
```

[게임 파일 목록](../saejae-level-review/scripts/runtime_files.py)에 `tests/`, `tools/`, [공용 검수 모듈](../saejae-level-review/scripts)과 [보조 촬영표](references)를 더한다. 추적 파일과 무시되지 않은 새 파일을 복사한다. 검수 사본은 게임 배포에서 제외한다. 누락된 새 소스는 `git check-ignore -v 경로`로 확인한다. 새 프로필에 import하고 [첫 실행](features/title.md)을 통과하면 `FIRST_LAUNCH PASS` 뒤에 `READY`가 나온다. 매 드라이버는 종료하는 별도 프로세스다. 다음 명령으로 사용자의 세이브가 이어지지 않는다.

## Doctor

```bash
python3 "$qa" doctor "$run"
```

실행 성공 표시, 엔진 버전, 현재 파일과 사본의 SHA-256을 읽기 전용으로 확인한다. `.godot/imported`의 실제 모델·텍스처와 UID·클래스 목록까지 대조한다. 편집기 창과 렌더링 중 바뀌는 셰이더 캐시는 제외한다. drive·replay·capture·walk 시작 전에도 검사한다. 뜻밖의 결과가 나오면 로그를 보존하고 doctor를 다시 실행한다. 변경이나 오염이 확인되면 해당 폴더를 정리하고 새로 launch한다.

## Drive

건축·식생의 공용 검사에는 [에셋 검사](../../../tests/vistas15/check_assets.py)를 사용한다. 프로젝트 루트에서 게임 파일을 커밋한 뒤 `python3 -B tests/vistas15/check_assets.py`를 실행하면 자체 Launch와 정리를 거친다. 15맵 현장 검사는 `--full`을 붙인다. [설치표와 검사 범위](../../../docs/vistas15/asset-audit.md)에 따라 카메라와 식생 위치는 별도로 본다.

```bash
python3 "$qa" drive "$run" tests/vistas15/bridge_walk.gd a
python3 "$qa" replay "$run" tests/plans/bridge-save.json
python3 "$qa" capture "$run" tests/vistas15/heads.json a
python3 "$qa" walk "$run" h
```

- `drive`는 headless 60틱으로 .gd를 실행하고 뒤의 인자를 `--` 다음으로 넘긴다. 실행 중 출력은 LOG로 찍힌 경로의 `godot.log`에서 읽는다. 출력 경로가 필요한 드라이버에는 절대 경로를 주거나 `'{output}'`으로 전용 증거 폴더를 넘긴다.
- `replay`는 [기존 입력 재생기](../../../tests/play.py)를 사본 안에서 실행한다. 한 계획에 묶인 새 게임과 이어하기만 같은 임시 프로필을 쓴다. 도착, 단계별 시작과 끝, 전체 틱 수와 이어하기 검증 이벤트까지 확인한다.
- `capture`는 Compatibility 1280×720에서 [shots.gd](../../../tests/vistas15/shots.gd)의 `game` 모드를 쓴다. 디스플레이가 없으면 사용 가능한 Xvfb에서 `xvfb-run -a -s '-screen 0 1600x1000x24' python3 "$qa" capture "$run" tests/vistas15/heads.json a`를 쓸 수 있다. 소프트웨어 렌더링 결과로 기기 성능을 평가하지 않는다.

- `walk`는 [내부 보행 경로](../../../tools/woodland/audit/nine.gd)에서 실제 이동 입력과 게임 카메라로 각 경로의 마지막 화면을 찍는다. 세 맵씩 프로세스를 나눈다. H 한 맵을 검사해도 h·h-forest 두 경로가 있어야 한다. `walk`도 `capture`처럼 화면이 필요하다.
- `capture`에는 게임의 촬영표와 [스킬 전용 보조 구도](references/gate-l.json)를 쓸 수 있다. 입력은 실행 전 `requested.json`에 동결된다. [구도와 판정](features/camera.md)을 함께 확인한다.

전 맵을 확인할 때는 다음을 한 번 실행한다. 마지막 인자는 `$run/evidence` 아래 새 폴더 이름이다. 이미 쓴 이름은 거부한다. 생략하면 매번 새 이름을 만든다.

```bash
python3 "$qa" walk "$run" abcdefghijklmno all-maps
```

## Evidence

`$run/evidence/sources.json`의 기반 커밋·작업 트리 변경·소스 해시와 각 명령의 결과를 연결한다. [공통 기록](../saejae-level-review/templates/iteration.md#공통-기록)에 입력과 기대한 상태 변화를 연결한다. 같은 명령을 반복해도 다른 폴더에 쌓인다. 완료값 0, 엔진 오류 없음에 더해 해당 장의 횟수·상태·화면 등 **실제로 작동한 증거**를 본다. 입력과 도착, 저장 후 복귀, 고정 구도, 이동 중 시야, 사람의 미감 평가는 별도 항목이다. 건너뛴 항목과 이유를 명시한다.

`sha256`에는 [검증기](scripts/verify.py) 자체도 포함된다. 실행 규칙이 바뀌면 새 사본을 준비한다. 전달할 때는 [게임과 인계본 대조](../saejae-level-review/references/clean-handoff.md#검수한-게임과-인계본-대조)에서 임포트 전 게임 전용 `runtime`을 대조한다. 폴더와 ZIP의 검사 결과, 실제 플레이 증거를 함께 남긴다.

## Cleanup

성공과 실패 양쪽에서 사용한다. 명령 실패로 셸이 끝났으면 첫 출력에서 `run` 경로를 가져오고 `qa` 변수만 다시 설정한다. 동시 작업에는 별개 폴더를 쓰고 다른 프로세스가 쓰는 사본은 정리하지 않는다.

```bash
python3 "$qa" cleanup "$run"
test ! -e "$run/work" && find "$run/evidence" -type f | sort
```

실행 표식이 있는 폴더의 work만 한 번 지운다. 원본과 재생 로그, 카메라 원본이 남았는지 확인한다. 전달할 화면·로그만 골라 공유하고 프로필, 로컬 경로와 캐시를 배포물에서 뺀다.

## Helpers

[verify.py](scripts/verify.py)의 명령은 `python3 "$qa" --help`로 확인한다. 단일 Godot 명령의 제한 시간은 기본 600초이며 `SAEJAE_TIMEOUT`으로 조정한다. 재생은 tests/play.py의 단계별 기본 한도 1800초를 쓴다. [검수 장부와 배포물 검사](../saejae-level-review/references/verification.md)를 제품 인계에 적용하고, 경로·메뉴·장면이 바뀌면 [스킬 유지관리](../saejae-skill-maintenance/SKILL.md)로 갱신한다.
