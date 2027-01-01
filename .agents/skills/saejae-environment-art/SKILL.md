---
name: saejae-environment-art
description: "문경새재 실제 Godot 맵에 계절별 산수화 채색, 먹선, 숲·바위·풀 군락, 수면·폭포·날씨를 입히거나 수정하고 게임 카메라로 전후를 검수할 때 사용한다."
disable-model-invocation: true
---

# 문경새재 환경 아트 제작과 재현

`/saejae-environment-art E 벼랑 앞의 나무와 바위 먹선 점검`처럼 맵과 바꿀 경험을 지정한다. 먼저 [brief.md](../../../brief.md), [탐험맵 절차](../saejae-level-review/SKILL.md), [역할](../../../AGENTS.md), [제작 지침](../../../CLAUDE.md), [반려 기록](../../../docs/acceptance.md)을 읽는다. 사용자 최신 결정과 역할 분담을 적용한다. 산의 높이·물리·길은 [지형](../saejae-terrain/SKILL.md), 정자·기도굴·등불은 [인공물](../saejae-landmarks/SKILL.md)로 분리한다.

## Launch

[공통 절차](../README.md#공통-절차)에서 대상 맵·입력·비교판을 정한다. 저장소 루트의 Bash에서 [통합 QA의 Launch](../saejae-integration-qa/SKILL.md#launch)를 한 번 실행해 `qa`, `run`을 준비한다. 변경 전후에 같은 범위를 쓴다. 예시는 D의 별도 구현과 같은 철의 E·F를 함께 본다.

```bash
set -euo pipefail
maps=def
pass=before
before="$run"
```

## Doctor

- 전후 각 사본에서 [Doctor](../saejae-integration-qa/SKILL.md#doctor)를 통과한 뒤 4단계의 공통 블록을 실행한다. `forest_test.gd` 로그의 `Forest checks` 실패 수가 0인지 확인한다. 이는 거리 단계 계산만 검증한다.
- `command -v xvfb-run`과 GL Compatibility 구동을 확인한다. 데스크톱에서 직접 돌릴 때는 아래 `display=(...)` 한 줄을 `display=()`로 바꾼다. 보행 PNG에는 Python Pillow가 필요하다. GL 실패, 검은 화면, 셰이더 오류, 누락된 장면은 해결 후 다시 찍는다. 화면을 못 본 경우 시각 검수는 미확인이다.
- 새 배치 계산에는 `g++ --version`, `python3 -c 'import numpy, scipy'`도 확인한다. 집계기와 식생 도구는 PATH의 `godot`과 `xvfb-run`을 직접 부른다. `READY`와 다른 엔진이면 맞춘 뒤 다시 시작한다. 배치·집계용 원본은 아래와 같이 임포트 전 파일만 별도 복사한다.

## Drive

1. **실패 장면을 먼저 고정한다.** [참고 그림 대조법](../saejae-level-review/references/art-direction.md)으로 발밑 진행선, 비대칭인 양옆 덩어리, 골의 여백과 능선 중 지킬 것과 고칠 것 하나씩을 짚고, [공통 화풍](features/style.md)의 표에서 어긋난 약속을 고른다. 새 맵은 같은 철의 게임 화면과 새 지형의 원래 시야를 잡는다. 기존 맵은 발견한 좌표·방향·이동 입력에서 문제를 재현한다.
2. **설치 경로를 확인한다.** [계절 적용](features/seasons.md)에서 맵 ID와 장면을 대조한다. `GroundArt`가 원래 지형의 면을 받도록 한다. 다른 철의 장면을 통째로 복사하지 않는다. 새 ID라면 계절 표, 배치 자료, 관목, 경로와 검사 대상까지 연결하고 누락이 실패로 드러나는지 확인한다.
3. **큰 형태부터 잡는다.** 나무·고사목·관목·풀은 [식생 관리의 기준](features/stands.md)에서 고칠 원본과 그대로 둘 것부터 정한다. 수관의 모임과 빈 공간을 만든 뒤 [발밑과 거리 전환](features/movement.md)을 다듬는다. [먹선과 채색](features/brush.md)에서 선과 색을 따로 시험한다. [물가와 낙차](features/water.md), 날씨, 인공물과 만나는 자리까지 이어 본다.
4. **같은 경로로 다시 걷는다.** 변경 전 아래 블록을 실행하고 해당 장의 증거를 남긴다. 수정 뒤에는 같은 셸에서 [Launch](../saejae-integration-qa/SKILL.md#launch)로 새 `run`을 만들고 `pass=after`만 바꿔 다시 실행한다. `before`는 처음 경로를 유지한다. 공통 코드·에셋의 최종 검사는 양쪽 모두 `maps=abcdefghijklmno`로 넓힌다. 새 맵은 보행 경로를 먼저 등록한다.

```bash
python3 "$qa" doctor "$run"
python3 "$qa" drive "$run" tools/woodland/audit/forest_test.gd
project="$run/work/project"
raw="$run/work/source"
python3 -B - "$qa" "$run" "$raw" <<'PY'
import json, runpy, sys
from pathlib import Path
driver, run, dest = sys.argv[1:]
Path(dest).mkdir()
hash_copy = runpy.run_path(driver)["fingerprint"](Path(dest), copy=True)
if hash_copy != json.loads((Path(run)/"evidence/sources.json").read_text())["sha256"]:
    raise SystemExit("다른 판이 복사됨")
PY
display=(xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp')
gl=("${display[@]}" "${GODOT:-godot}" -w --path "$project" --rendering-method gl_compatibility --audio-driver Dummy --disable-render-loop --fixed-fps 60)
saejae_art_gl() {
  local log=$1 profile
  shift
  profile=$(mktemp -d "$run/work/gl-XXXXXX")
  XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
    "${gl[@]}" "$@" >"$log" 2>&1 || { tail -n 25 "$log" >&2; return 1; }
  if grep -E '^((SCRIPT|SHADER|USER) )?ERROR:' "$log" >&2; then return 1; fi
}
out="$run/evidence/$pass"
"${display[@]}" python3 "$qa" walk "$run" "$maps" "$pass"
shrubs="$raw/.agents/skills/saejae-level-review/scripts/shrub_assets.py"
if [[ "$pass" == after ]]; then
  python3 -B - "$shrubs" "$before/evidence/before" "$out" "$maps" <<'PY'
from pathlib import Path
import json, sys
sys.path.insert(0, str(Path(sys.argv[1]).parent))
from seasonal_play import compare
left, right, maps = sys.argv[2:]
groups = [maps[i:i+3] for i in range(0, len(maps), 3)]
pairs = compare(Path(left), Path(right), groups)
(Path(right) / "comparison.json").write_text(json.dumps(pairs, indent=2))
PY
fi
if [[ "$maps" == abcdefghijklmno ]]; then
  (cd "$project" && python3 -B "$shrubs" --logs "$out") >"$out/shrubs.json"
fi
```

5. **최소 수정으로 원인을 분리한다.** 외형만 바뀐 판은 [보행 대조](../saejae-level-review/scripts/seasonal_play.py)의 `compare`가 발 위치와 이동 거리를 대조한다. 경로가 달라지면 지형과 물리 변경부터 확인한다. `comparison.json`의 `same_image`는 같은 화면 여부이며 미술 판정은 [공통 화풍의 순서](features/style.md#driving-it-with-godot)로 따로 한다. 실제 맵의 `NINE` 실패 수 0, 각 경로의 PNG와 화면에 보이는 풀·수관을 확인한다. 꺼진 기능 하나를 복구하거나 한 후보만 바꾼 뒤 처음 실패한 장면과 인접 경로를 다시 본다. 호전이 없거나 보행·시야가 나빠지면 본인이 바꾼 후보만 되돌린다. 새로 발견한 실패는 재현 가능한 입력과 다음 검사로 남긴다.

## Evidence

- `$before/evidence/before`와 수정 후 `$run/evidence/after`에 각각 같은 맵·경로·해상도의 PNG·보행 회전 영상·로그를 남긴다. [계절 검수](../../../docs/seasons/verify.md)의 구도와 입력만 참조하고 통합판은 [건축 검수](../../../docs/vistas15/verify.md)도 대조한다. 자동 경로는 내부 위치에 배치한 뒤 걷는다. 시작부터 그곳까지 갈 수 있는지, 전투·등반 중에도 단서가 읽히는지는 평상시 입력으로 별도 확인한다.
- [식생 검수](../saejae-level-review/references/vegetation.md)와 [작업표](../saejae-level-review/templates/iteration.md)에 면적당 수량, 군락별 공백과 가림, 수종·수형 반복, 접지, 움직임의 떨림, 계절 차이를 기록한다. 의도한 여백과 실제 누락은 같은 자리의 장부·실제 그물·화면 세 가지로 가르고, [반려 조건](features/stands.md#반려-조건)에 걸린 식생은 돌려보낸다.
- 맵별로 재현한 실패, 고친 파일, 다시 확인한 결과, 남은 미확인을 인계한다. 사용자가 한 번에 열 수 있는 전후판과 영상을 직접 열어 재생해 본다. 사적 원화는 공개하지 않는다. 기술 검사와 사용자의 미술 승인을 구별한다.

## Cleanup

```bash
python3 "$qa" cleanup "$run"
if [[ "$run" != "$before" ]]; then
  python3 "$qa" cleanup "$before"
fi
git status --short
git diff --check
```

[공통 정리 범위](../saejae-integration-qa/SKILL.md#cleanup)를 적용한다. 실패로 셸이 끝났으면 루트에서 `qa=.agents/skills/saejae-integration-qa/scripts/verify.py`를 두고 출력해 둔 각 경로를 `cleanup`에 넘긴다. 정리 전에 `work`의 채택 후보와 필요한 검사 결과를 보존한다. 적용하지 않은 후보와 프로필은 납품물에서 제외한다.

## Helpers

- [작업별 색인](features/README.md)과 각 명령은 위 GL 블록을 실행한 뒤 사용한다. `project`는 임포트된 게임, `raw`는 같은 판의 임포트 전 소스, `out`은 결과 폴더다. 두 사본을 편집하지 않는다. 고친 그물이나 자리표는 새로 복사한 사본에서 시험한다.
- [통합 QA](../saejae-integration-qa/SKILL.md)로 회귀 검사와 인계를 이어 간다. 실행 경로·장부·계절 표가 바뀌면 `/saejae-skill-maintenance`로 해당 절차와 재현 예도 갱신한다.
