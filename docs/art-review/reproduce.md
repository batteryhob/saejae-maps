# 기술 검수 재현

[검수 요약](README.md) · [수계](water/README.md) · [아트 배치 API](../hydro/api.md)

Godot 4.7.2 `ed1daf0bf`와 Python 3을 쓴다. 저장소 최상위에서 실행하고 결과는 저장소 밖의 새 폴더에 둔다. 보행 격자와 스테이지 검수 도구의 실행본 지문은 `0b7a240b6c3d2771fee8ed866391128def2ec7d1ac452c34bd67d382f9064e07`이다. 주행 도구는 다른 방식으로 파일을 묶어 `eca9902890d6ee915a4f0512663267a452cd7f8733274058b5d1b241d8c5a026`을 기록했다.

```sh
out=$(mktemp -d)
godot --version
python3 -B tests/reaudit/space/run.py --check docs/art-review/space.json
python3 -B tests/spring/qa-contract/run.py
python3 -B tests/hydro/west.py
python3 -B tests/hydro/water.py check --before docs/hydro/trials/6b/query6b.json --save "$out/water.json"
python3 -B tests/hydro/fixed.py > "$out/fixed.json"
godot --headless --path . --script res://tests/hydro/continuity.gd -- "$out/continuity.json"
godot --headless --path . --script res://tests/hydro/banks.gd -- "$out/banks.json"
godot --headless --path . --script res://tests/reaudit/first/overlap.gd
for map in a b c d e f
do
    stage=1
    case "$map" in d|e|f) stage=2 ;; esac
    godot --headless --fixed-fps 60 --path . --script res://tests/hydro/placement.gd -- "$map" "$out/$map.json" --stage=$stage
done
```

`water.py`와 `west.py`는 측정기다. 종료값만으로 합격시키지 않는다. `continuity.gd`는 두 줄의 표본과 단면 계획, 실제 수위, 3D 낙차를 대조한다. 작은 구간의 격자 연결 수는 별도로 출력한다. `banks.gd`는 기존 양안 기준과 바깥으로 움직인 경계를 함께 확인한다. `placement.gd`는 8 m 격자, 관찰점, 상판·보호 하상 표본을 대조한다. [배포본 대조](runs/download.json)는 검수 브랜치의 구현 커밋을 GitHub ZIP으로 다시 받아 실행 파일 48개와 서쪽 두 측선을 확인한 결과다.

## 실제 이동 입력

```sh
python3 -B tests/ridge/nook.py --source . --out "$out/grid" --map b --grid -6 -290 78 -246 2
python3 -B tests/ridge/nook.py --source . --out "$out/push" --map b --push 77 -245 69.5 -245 --push 70 -240 69.5 -245 --push 72 -250 69.5 -245 --drop 68 -246 --drop 69.5 -245
python3 -B tests/reaudit/second/check.py --source . --out "$out/s2"
for plan in gate-left gate-right high-left round-trip stones-loop
do
    python3 -B tests/spring/qa-travel/play.py "tests/plans/$plan.json" --stage 1 --pad --tail --out "$out/s1"
done
python3 -B tests/spring/qa-travel/play.py docs/art-review/runs/high-left-wide.json --stage 1 --pad --tail --out "$out/s1-side"
for plan in stack-0 stack-3 reverse
do
    python3 -B tests/spring/qa-travel/play.py "tests/spring/qa-travel/plans/cross/$plan.json" --stage 2 --pad --tail --out "$out/cross"
done
python3 -B tests/spring/qa-travel/review.py --same-source "$out"/s1/* "$out"/s1-side/* "$out"/cross/*
```

1스테이지의 `tests/reaudit/first/check.py`는 `high-left`에서 `Unexpected optional floor`로 끝난다. 이 판정을 유지한 채 각 입력을 따로 재생하고 검사기의 `summarize`를 개별 적용했다. `high-left-wide`는 추가 관찰용이다. [표시가 겹친 발 위치](runs/contact.json)를 `floor_at`과 동일한 내부 거리식으로 검사한다. [B 추가 낙점과 재현 인수](stage1/manifest.json) · [D 직행과 복귀 재현](west/README.md)

## 전투터와 외형 교체

```sh
for map in a b c
do
    python3 -B tests/handoff/probe.py --source . --fields "$map" --out "$out/swap-$map"
done
for map in d e f
do
    python3 -B tests/spring/qa-art/suite.py --field "$map" --out "$out/swap-$map"
done
for plan in tests/spring/qa-travel/plans/[def]/rock-[123].json tests/rework/plans/e-rock-4.json tests/rework/plans/f-rock-3.json
do
    python3 -B tests/spring/qa-travel/play.py "$plan" --stage 2 --pad --out "$out/kicks"
done
python3 -B tests/spring/qa-travel/review.py --same-source "$out"/kicks/*
```

B 전후 화면은 `tests/rework/view.py`에 `--map b --at ridge,77,-245,90,-32 --at nook,69.5,-245,-90,-16 --at trail,70,-240,6,-36 --at north,72,-250,152,-36`을 주고, `--source`를 직전 6B와 수정판 순으로 두 번, `--out`을 한 번 지정했다. 상공은 `tests/spring/qa-eye/capture.py --stage 1 --maps b --tilt --no-entry`를 사용했다. 플레이 시점은 고정 위치의 인게임 카메라이고 상공은 안개와 HUD를 뺀 외부 관찰이다.
