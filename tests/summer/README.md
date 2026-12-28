# 여름 세 맵의 기술 재검사

Godot 4.7.2, Python 3, Linux 기준. 저장소 루트에서 실행한다. Godot 프로젝트와 검사 자료가 함께 있는 개발 브랜치가 필요하다. `res://tests` 경로를 참조하는 시야·복귀 검사는 개발판에서 실행한다. ZIP을 별도로 확인할 때는 패드 입력 및 외형 교체 명령의 `--source`로 압축을 푼 프로젝트를 가리킨다. 출력과 프로필은 소스 밖에 둔다. 화면 검사는 Xvfb와 Mesa, 화소 비교는 Pillow가 필요하다. 관측 카메라와 모형 교체에는 실제 게임 렌더러를 사용한다.

```sh
src=$PWD
out=$(mktemp -d)
export PYTHONDONTWRITEBYTECODE=1 OPENBLAS_NUM_THREADS=1 LP_NUM_THREADS=1 LIBGL_ALWAYS_SOFTWARE=1
export HOME=$out/home
mkdir -p "$HOME" "$out/sight"
```

## 고정 시야와 실제 캐릭터

```sh
for m in g h i
do
  QA_OUT="$out/sight" QA_MAP="$m" EYE_MAPS=g,h,i godot --headless --path "$src" \
      --script "$PWD/tests/reaudit/camera_sweep.gd"
  xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' godot --display-driver x11 \
      --rendering-method gl_compatibility --resolution 1280x720 --audio-driver Dummy \
      --fixed-fps 60 --path "$src" --script "$PWD/tests/summer/on_site.gd" -- \
      "$m" "$PWD/docs/summer/qa/$m-sight.json" "$out/sight"
done
python3 tests/summer/check_views.py "$out/sight" > "$out/observed.json"
```

`camera_sweep.gd`는 현재 목표점을 계산한다. `on_site.gd`는 처음 가려진 때의 좌표를 그대로 재생한다. 출발 위치만 지정하고 72틱 기다려 바닥에 선 뒤 현재 게임 카메라로 검사한다. 5개 결함 지점과 H의 첫 턱 두 곳은 방위 0°, +12°, −12°에서 확인한다. 사진은 정면과 +12°다. 위를 보는 장면은 오른쪽 스틱 Y축을 46틱 올린다. H는 28틱, I 동벽은 46틱 시점에 촬영한다. 판정에는 매 틱을 사용한다. 저층 목표는 기본 시점에서 촬영한다.

- 원점과 의도, 수평 목표 좌표, 가시·은폐 계약, 접지, 시야 안팎과 실제 레이어 1 충돌을 따로 비교한다. 계약의 3 m는 목표에 속한 지형을 허용하는 값이다. 원래 목표까지 남은 거리도 보관한다.
- 여우는 숨은 상태의 꼬리 3개 메시마다 중심과 로컬 각 축 양 끝을 물리 광선으로 확인한다. 이 21점에는 도달 거리 허용치를 적용하지 않는다. 풀에 덮이는 화소와 처음 보는 사람의 발견 여부는 별도다. `--tail`은 실제 주행 도중에도 같은 방식으로 관측한다.
- `check_views.py`가 1을 반환하면 `review`에 대상과 이유가 나온다. 기준판 `0e99f5a`에서 재현되는 고유 대상은 5개다. 수정 뒤 목표가 바뀌면 원래 좌표와 현재 좌표 모두 검토한다.

## 지면, 등반, 유출부와 수계

```sh
for m in g h i
do
  python3 tests/spring/qa-ground/tool.py --source "$src" --field "$m" --out "$out/$m-motor" \
      --carry --all-ways check terrain cap floors slope joins walls ledges
  godot --headless --path "$src" --fixed-fps 60 --script "$PWD/tests/summer/spill.gd" -- \
      "$m" "$out/$m-spill.json"
  godot --headless --path "$src" --fixed-fps 60 --script "$PWD/tests/summer/spill.gd" -- \
      "$m" "$out/$m-lanes.json" lanes
  godot --headless --path "$src" --script "$PWD/tests/hydro/continuity.gd" -- "$out/$m-water.json" "$m" --raw
  godot --headless --path "$src" --script "$PWD/tests/hydro/placement.gd" -- "$m" "$out/$m-sites.json"
done
```

- 지형 모드에서는 구간마다 시작점에 놓고 돌을 들게 한다. 전환 트리거는 끄고 연결은 열어 둔다. 마당·길·접속부와 벽을 각각 검사한다. `ledges`는 정상행과 중간 쉼터에서 끝나는 갈래를 모두 오른다. 쉼터 중심의 좌우 반폭 안, 상하 0.8 m 미만을 밟았는지 본다. 정상이나 마지막 턱은 15틱 뒤에도 접지해야 한다. 길 조종이 실패하면 실제 실패 지점에서 플레이 입력으로 확인한다.
- 유출부는 상단에서 내려간 뒤 위치 초기화 없이 같은 시도에서 복귀한다. 기본은 좌우 위치 5개와 점프 여부, `lanes`는 중앙에서 내려간 뒤 복귀 방향 11개다. `down`은 하단 목표 Z의 5 m 앞을 지난 경우다. `back`은 상류에서 높이·위치·접지를 회복한 경우다. 하류 어귀가 닫혔는지, 우회 복귀가 있는지는 결과와 궤적을 함께 읽는다. 종료 코드 0만으로 통과를 판단하지 않는다.
- 낙하 후 갇힘 후보는 `tests/rework/quick.py`의 `survey`로 높이 격자를 만든 다음 `tests/ridge/trap.py --map i --out "$out/grid" --json "$out/i.json"`으로 추린다. `tests/ridge/nook.py --source "$src" --map i --out "$out/probe" --drop 167.2 -5.2`처럼 시험한다. 6 m 이동 가능한지와 정상 길까지 돌아오는지는 구별한다.

아래 복귀 검사는 실제 길에서 출발해 저점을 지나 길로 다시 나간다. 개발판에서 실행한다. H의 `h-before-banks.json`은 강변을 보강하기 전 입력이다. 현재 AB·B에서 각 한 곳씩 다음 목표로 걸어 올라갈 수 없어 원본을 실패 재현용으로 남겼다. `h.json`은 같은 저점에서 점프와 방향 입력을 사용한다. AB에서 기존 260틱을 방향 전환 전후 206틱과 54틱으로 나눴다. 모든 저점, 정지 후 거리(0.35m 이내), 최종 길 접지(30틱), 위치 초기화 0회의 검증은 같다.

```sh
godot --headless --path . --script res://tests/summer/shore/bank_spec.gd > "$out/bank.txt" 2>&1
grep -q '^BANK_UNIT failures=0$' "$out/bank.txt" && ! grep -q 'ERROR:' "$out/bank.txt"
godot --headless --path . --fixed-fps 60 --script res://tests/summer/recovery/h_back.gd -- \
    "$PWD/tests/summer/recovery/h.json" "$out/h.jsonl" all --stage=3
python3 tests/summer/recovery/check_h.py "$out/h"
NOOK='{"field":"i"}' NOOK_OUT="$out/i.json" godot --headless --path . --fixed-fps 60 \
    --script res://tests/summer/recovery/i_back.gd -- --stage=3
xvfb-run -a python3 tests/spring/qa-eye/capture.py --stage 3 --source "$src" --no-entry --no-north \
    --cases tests/summer/recovery/cameras.json --out "$out/views"
```

## 패드, 전투터, 외형 교체

```sh
python3 tests/summer/route.py > "$out/story.json"
python3 tests/summer/route.py --walk-hi > "$out/walk.json"
for plan in "$out/story.json" "$out/walk.json" tests/summer/return.json tests/summer/[ghi]/*.json tests/summer/saves/*.json
do
  python3 tests/spring/qa-travel/play.py --pad --stage 3 --tail --source "$src" --out "$out/play" "$plan"
done
for plan in tests/summer/arenas/*.json
do
  python3 tests/spring/qa-travel/play.py --pad --stage 3 --source "$src" --out "$out/combat" "$plan"
done
python3 tests/summer/arenas/report.py "$out/combat" > "$out/combat.json"
python3 tests/summer/assets/run.py --source "$src" --out "$out/swap"
python3 tests/summer/assets/verify.py "$out/swap"
```

`saves/all.json`은 여우 세 마리와 돌 네 개, 두 차례 이어하기와 맵 왕복을 포함한다. `nofox.json`은 여우를 생략한다. `cross.json`은 운반 중 저장, 다른 맵에서 발도, 저장과 재시작 뒤 회수를 검사한다. `python3 tests/summer/saves/evidence.py <실행폴더>`로 프로필 하나의 증거를 요약한다.

전투터는 6개 패드 계획에 12곳을 나누어 넣었다. 거리·앞뒤·좌우·재사용과 기절 해제, 16방향 회피, 연결 길의 전투 반경 밖으로 나갔다 돌아오는 입력을 확인한다. 외형은 별도의 사본에서 원본, 수면만, 지면만, 지면과 외부 수면 동시, 지면 내장 수면과 대역 모델, 원복 순으로 비교한다. 실제 적 AI와 계절 아트는 포함하지 않는다.

G 동벽 접근 길은 `recovery/g/carry-all.json`과 `recovery/g/empty-all.json`으로 확인한다. 같은 진입점과 벽 발치 사이를 서쪽 경유와 기존 동쪽 경유로 나눠 각각 달리기·걷기 왕복한다. 중앙선의 돌 운반은 `carry-center.json`으로 별도 확인한다. 위의 패드 재생 명령에 각 파일을 넣고 `python3 tests/summer/recovery/g/contact.py <실행폴더>`로 읽는다. 반환점 두 곳 외에 구간 중간의 부유 틱과 접지 경사도 확인한다.

## 이동 중 가림 및 진로가 막힌 원인

`approach.gd`는 `g-stone.jsonl`, `g-splash.jsonl`, `g-main.jsonl`, `i-east.jsonl`을 읽는다. 각 파일은 해당 `<맵>/<계획>.json` 재생의 `000-map/frames.jsonl`을 그대로 쓴다. 윗길 중간에서 합류하는 본길과 첫 굽이부터 걷는 돌 운반을 구분한다.

```sh
for m in g i
do
  godot --headless --path "$src" --script "$PWD/tests/summer/approach.gd" -- \
    "$m" "$out/rays" "$out/$m-approach.json"
done
godot --headless --path "$src" --script "$PWD/tests/summer/exposure.gd" -- \
  "$out/exposure.json" 'g_f1=g_fox1,g_f2=g_fox1,g_f3=g_fox1,g_bank=g_fox1,g_fox=g_fox1,g_f2=g_artisan,g_smith=g_artisan'
```

`exposure.gd`는 목표를 향해 카메라를 돌려 본다. 길을 따라 폭 전체에 약 1 m 간격으로, 마당은 1.5 m 격자로 바닥을 찍고 실제 충돌체에서 가림을 확인한다. 지면에서 0.35·0.7·1·1.4 m 높이 중 한 군데라도 가리지 않으면 센다. 여우 모형의 21점, 화면 안에 들어온 시점은 `on_site.gd`와 패드 입력 기록에서 별도로 본다.

`floors`의 기계적인 직선 조종에는 발원 바위와 하구까지 거슬러 가는 하상 중심선, 기도굴 구조물을 가로지르는 마당 지름도 포함된다. `blocked`일 때 멈춘 프레임의 충돌체를 `contacts`에 남긴다. 실패한 입력은 숨기지 않고 ID와 접촉 위치를 실제 플레이 경로와 대조한다. `slope`는 기본 최급경사선에 G 동벽 접근로를 추가해 양쪽 가장자리와 중앙의 역방향을 함께 회귀 검사한다.

하구 복귀 기록에는 기존 `back` 판정 다음의 연속 입력도 남긴다. 강변이 시작점보다 1.9 m 이상 높으면 원래 기준에 실패할 수 있다. `walked_back`은 그 자리에서 뛰어오르지 않고 출발점까지 0.8 m 이내로 걸어오는 검사다. H에서 중앙이 막힌 경우에는 하류로 물러서 양옆 6 m 지점을 차례로 겨눈다. `via_bank`는 그 뒤 중앙에 돌아와 접지하는지 표시한다. 이동 후 기다리는 동안도 매 틱 위치를 대조한다. 실패를 없애려고 원래 판정값을 덮어쓰지 않는다.

[규모·우회·재합류 대조](scale.md)는 공간 측정과 27개 패드 계획, 타이틀부터 통과한 입력 기록을 한 실행본으로 대조한다.

[여울 21곳의 양안 횡단](fords.md)은 실제 입력에서 밟은 수심과 위치를 남긴다. 양방향 지면 검사의 발 위치는 `floors.jsonl.positions`에 별도로 저장한다.

G 하구의 추가 시험은 여러 캐릭터와 고정 난수 시드를 사용한다. 두 지형 모두에서 바위와 겹치지 않는 시작점 123곳을 골랐다. `cross.json`은 회차당 120회다. 최초 20회차와 전체 100회차의 누적 성공 건수를 구분한다. `return.json`은 수정본에서 한 번 이상 실제로 디딘 곳 중 하구에 가까운 226곳을 별도로 확인한다. 종료 코드와 함께 `passed`와 `stuck`을 확인한다.

```sh
p="$PWD/tests/summer/recovery/g/outlet"
for check in cross return
do
  godot --headless --fixed-fps 60 --path "$src" --script "$p/$check.gd" -- \
    "$p/$check.json" "$out/g-$check.json"
done
```

## G 서벽 세 번째 쉼터 재부착

직전 입력은 세 번째 발판에서 정면만 180틱 밀어도 매달리지 못했다. 원래 돌을 들고 같은 위치까지 간 뒤에만 대각선을 더한다. `g/carry-wall-pad.json`과 `saves/all.json`의 서벽 마지막 재부착은 전진 0.94와 오른쪽 0.34를 사용한다. 이전 경로와 차이는 이 한 명령이다. 시점·체력·스태미나·위치·저장 상태를 조작하지 않는다.

`recovery/g-west-rim.json`은 실패한 전진 180틱을 생략하지 않는다. 손과 허리의 돌을 확인하고 같은 접지 상태에서 전진 0.60, 오른쪽 0.80으로 재부착한다. 정상까지 올라 기도굴에 바치고 저장해야 끝난다. 원래 입력은 `git show 0e99f5a:tests/summer/g/carry-wall-pad.json`으로 꺼낼 수 있다. 예전 입력의 실패는 새 입력의 성공과 구분해 남긴다.

```sh
python3 -B tests/spring/qa-travel/play.py --pad --tail --stage 3 --source "$src" \
  --out "$out/g-rim" tests/summer/recovery/g-west-rim.json
```

아홉 곳의 보조 화면은 수정 전 `recovery/cameras.json`, 수정 후 `recovery/after.json`을 쓴다. G 동쪽 경사를 내린 만큼 한 곳(g-foot)의 발 높이를 따라 내린다. 고정 시야 시험은 이 파일을 쓰지 않는다.

## 물가와 하구를 서로 다른 입력으로 확인하기

[강변 대표 단면](shore/README.md)에서 보통 물길과 폭포·소·다른 물과의 겹침을 구분한다. I 상단 i_s4는 별도로 95~119m의 양쪽 가장자리를 잰다. 동쪽 벽 앞과 윗길에서 걸을 수 있는지, 실제 등반 뒤에 쉼터와 정상에 닿는지 함께 본다. 물가가 닫혀도 절벽 발치를 침범하면 해당 구간을 다시 확인한다.

```sh
godot --headless --path "$src" --script "$PWD/tests/summer/shore/i_edge.gd" -- 95 119
python3 -B tests/ridge/leap.py --source "$src" \
  --cases tests/summer/recovery/i-outlet.json --out "$out/i-leap.json"
```

I 하구는 낙하하면 같은 길로 오르거나 옆 둑으로 돌아오지 못한 구간이다. 위의 난수 시드로 달리기·점프·구르기 400회를 재생한다. H 급류에서는 아래로 내려설 수 있다. H에서는 급류 정면으로 바로 오르지 못하면 옆 기슭으로 이동해서 원래 길에 복귀하는지 본다. 두 경우 모두 리셋이나 세이브 로딩은 복귀로 세지 않는다.
