# 최종 검수 재현

[결과](README.md) · [직전판의 상세 실행법](../art-review/reproduce.md) · [소스 ZIP 검사](../../.agents/skills/saejae-level-review/references/clean-handoff.md)

검수 브랜치 루트에서 Godot 4.7.2와 Python 3을 쓴다. 그래픽 촬영은 X11 또는 Xvfb가 필요하다. 임시 폴더와 세이브는 작업 사본 밖에 둔다. 지형과 경로 기록은 단위가 m이며 물리는 60 Hz다.

```sh
out=$(mktemp -d)
tool=.agents/skills/saejae-level-review/scripts
python3 -B tests/check.py
python3 -B tests/spring/qa-contract/run.py
python3 -B tests/reaudit/space/run.py --check docs/final/space.json
python3 -B tests/reaudit/first/test_overlap.py
python3 -B tests/reaudit/first/check.py --out "$out/first" > "$out/gate1.json"
python3 -B tests/reaudit/second/check.py --source . --out "$out/second" > "$out/gate2.json"
for stage in 1 2
do
    xvfb-run -a -s '-screen 0 1600x900x24' python3 -B tests/spring/qa-eye/capture.py --stage "$stage" --sight --out "$out/eye-$stage"
done
mkdir "$out/sweep"
for map in a b c d e f
do
    stage=1
    case "$map" in d|e|f) stage=2 ;; esac
    QA_OUT="$out/sweep" QA_MAP="$map" EYE_MAPS="$map" godot --headless --path . --fixed-fps 60 --script res://tests/reaudit/camera_sweep.gd -- --stage=$stage
    godot --headless --path . --fixed-fps 60 --script res://tests/hydro/placement.gd -- "$map" "$out/place-$map.json" --stage=$stage
done
python3 -B "$tool/test_stage.py"
python3 -B "$tool/test_fixture.py"
python3 -B "$tool/test_runtime_zip.py"
python3 -B "$tool/runtime_zip.py" docs/final/space.json --out "$out/game.zip"
```

- D 수계는 [기존 명령](../art-review/reproduce.md)의 `west.py`, `water.py`, `fixed.py`와 `continuity.gd`, `banks.gd`를 사용했다. 새 결과를 [직전판](../art-review/water/)과 비교한다. 전체 격자의 `ms`는 기계별 처리 시간이다.
- B의 `nook.py --push` 다섯 입력, `stack-0`·`stack-3`·`reverse`, 전투터와 외형 교체는 [기존 재현 순서](../art-review/reproduce.md)를 적용한다. 주행 기록은 정리 전후로 저장하고 최초로 달라진 입력·이벤트·위치·저장 단계를 구분한다.
- `space.json`의 `runtime`은 경로별 SHA-256을 정렬한 뒤 기록한다. `gate1.json`과 `gate2.json`의 `project_sha256`은 주행 도구의 규칙으로 묶는다. 두 방식의 지문은 서로 다른 값이다. 같은 도구의 기록끼리 비교한다.
- `tests/reaudit/first/check.py`는 과거의 선택 바닥 ID 경고를 `optional_floor_labels`에 남긴다. 예외를 인정하는 것은 본길 `a_f5`를 따르는 지정 입력에서만이다. 해당 기록이 생성된 게임 사본의 `floor_at`과 실제 높이, 두 폭의 겹침, 접지, 상호작용 여부를 모두 검사한다.
- `stage.py status docs/final/stage1.json`와 `stage2.json`의 예상 종료값은 2다. 초행과 실측 분량이 빠져 있는 동안 최종 봉인을 만들지 않는다.
