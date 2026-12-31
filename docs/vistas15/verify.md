# 건축 통합판 검수 방법

개발 저장소 루트에서 Bash, Python 3, NumPy, Pillow, Godot 4.7.2를 쓴다. 게임만 담은 ZIP은 테스트와 검수용 장면을 포함하지 않는다. 다음 명령은 테스트마다 새 폴더를 만든다.

## 1. 게임 사본과 임포트

`inventory.py`는 Git에 기록된 게임 파일을 읽는다. 게임 쪽 변경을 먼저 커밋한다. 임포트 과정에서 GLB의 안료가 JPG로 풀려 나오므로 임포트 전 목록을 보존한다.

```bash
set -euo pipefail
out=$(mktemp -d)
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
export PYTHONDONTWRITEBYTECODE=1
qa=tests/vistas15
python3 -B "$qa/inventory.py" --copy "$out/game" > "$out/files.json"
godot --headless --path "$out/game" --import
python3 -B "$qa/inventory.py" --check-tree "$out/game" > "$out/after.json"
cmp "$out/files.json" "$out/after.json"
```

다운로드한 ZIP은 개발 저장소에서 `python3 -B tests/vistas15/inventory.py --zip /path/to/game.zip`으로 검사한다. 최상단 폴더 한 겹을 제외하고 각 경로와 원본 SHA-256을 대조한다.

## 2. 실제 카메라와 관문 폭

일반 플레이 장면에서 동작한다. 검수 전용 카메라로 바꾸거나 HUD를 숨기지 않는다. Linux 가상 화면은 아래와 같이 GL Compatibility를 쓴다. Godot의 종료 코드와 로그에서 스크립트·셰이더 오류를 함께 확인한다.

```bash
cp "$qa/shots.gd" "$out/game/vista_check.gd"
cp "$qa/cross_sections.gd" "$out/game/vista_width.gd"
godot --headless --path "$out/game" --fixed-fps 60 --script res://vista_width.gd \
  -- "$out/width-game.json" > "$out/width-game.log" 2>&1
export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=1
for set in gates sites lower approaches crossing banks riverbank abutments heads; do
  case "$set" in
    riverbank) fields=a; size=960x540 ;;
    heads) fields=abf; size=960x540 ;;
    banks|abutments) fields=bf; size=800x450 ;;
    crossing) fields=a; size=896x504 ;;
    gates) fields=fi; size=1024x576 ;;
    approaches) fields=fil; size=1024x576 ;;
    sites) fields=abcdefghi; size=960x540 ;;
    lower) fields=bf; size=960x540 ;;
  esac
  dir="$out/shots/game-$set"
  mkdir -p "$dir"
  XDG_DATA_HOME="$dir/data" xvfb-run -a -s '-screen 0 1280x1024x24 -nolisten tcp' \
    godot -w --path "$out/game" --rendering-method gl_compatibility --audio-driver Dummy \
    --disable-render-loop --fixed-fps 60 --resolution "$size" --script res://vista_check.gd \
    -- "$PWD/$qa/$set.json" "$dir" "$fields" game > "$dir/engine.log" 2>&1
done
```

관문 폭을 잴 때는 석등의 돌을 포함하고 초·불꽃·바닥빛은 제외한다. F의 홍예다리 양 끝에 같은 모델을 쓴 석등 4기는 `hongye/test_bridges.gd`에서 별도로 검사한다. 촛불이 추가되기 전인 `original`과 문루·문짝 부재를 비교하는 기준은 유지한다.

각 행은 장면 이름, 발밑 X·Z, 카메라 수평·수직 각도 순서다. `unlock`은 필요한 사건을 기록해 문이 열리는 장면을 찍는다. `return`은 복귀 위치를 쓴다. 이 화면으로 퀘스트 완료나 보행을 판정하지 않는다.

`inspect_views.py "$out" game`으로 전체 대조를 재현하려면 같은 폴더에 아래 기준판의 결과도 준비한다. 각 판에서 위와 같은 검사 스크립트와 좌표를 쓰고 빈 사용자 폴더에서 시작한다. 기준판은 개발 저장소와 분리해 임포트한다. `game` 자리에 표의 이름을 넣어 파일명과 출력 경로를 구분한다.

|이름|커밋|촬영 목록|마지막 인수|단면|
|---|---|---|---|---|
|baseline|43fa847|sites, lower|reference|측정|
|original|9617af8|gates, sites|reference|측정|
|original-review|9617af8|sites의 pavilion 행만|review|생략|
|pretest|260d71c|gates|reference|생략|

`review`는 원본의 별도 정자 배치만 일반 카메라 앞에 설치한다. `original`의 일반 플레이에는 정자가 없다. `pretest`는 계절과 원본 관문을 합친 직후여서 길목 차이를 비교하기 쉽다. 인계판은 항상 `game`을 쓴다. 화면 안에서 모델이 가려졌는지는 PNG로 직접 본다.

`tests/vistas15/sites.json`의 정자 기준 시점은 A~I, `gates.json`의 관문 기준 시점은 F·I로 고정한다. J~O와 L 관문의 추가 촬영은 별도 목록과 새 출력 폴더를 사용한다. `game`은 촬영하는 모든 맵에서 기도굴·성황당·서낭돌의 실제 메시를 검사한다. 조망을 살려 정자를 설치한 맵은 외형 한 채와 그 맵의 `annex` 충돌 조각이 서로 연결되어야 한다. 미설치 맵은 양쪽 다 없어야 한다. F·I·L에서는 해당 맵의 `art/<맵>/BOSS.tscn`, 문루와 양쪽 문, 석등 메시 정확히 6기를 확인한다. 석등의 상세 배치는 `gwan/test_gate.gd`에서 검사한다.

## 3. 이동과 저장

검수 스크립트는 개발 사본에서 실행한다. 아래 예시는 개발 저장소의 현재 커밋에서 필요한 폴더를 따로 꺼낸다.

```bash
mkdir "$out/dev"
git archive HEAD project.godot main.tscn src maps fonts art pieces grotto gwan hongye \
  jeongja seokdeung seonghwang waymark tests tools | tar -xf - -C "$out/dev"
godot --headless --path "$out/dev" --import
for check in gwan/test_gate hongye/test_bridges jeongja/test_placement \
             seonghwang/test_journey grotto/test_prayer grotto/test_candles tests/campfire tests/fire_sources tests/waymarks/check; do
  XDG_DATA_HOME="$out/${check##*/}" godot --headless --path "$out/dev" --fixed-fps 60 \
    --script "res://$check.gd" > "$out/${check##*/}.log" 2>&1
  cat "$out/${check##*/}.log"
  if grep -q 'ERROR:' "$out/${check##*/}.log"; then exit 1; fi
done
```

정자 설치 여부는 A~O 전맵에서 검사한다. 설치한 곳은 주춧돌 접지, 길목 여유, 계단 왕복, 난간과 게임 카메라를 확인한다. 2절의 기준 자료를 준비한 뒤 같은 판의 검사 로그를 함께 대조한다.

```bash
python3 -B "$qa/inspect_views.py" "$out" game \
  --pavilion-log "$out/test_placement.log" > "$out/views.json"
```

맵을 나눠 실행한 경우 각 로그마다 `--pavilion-log`를 하나씩 붙인다. 15개 맵이 한 번씩 나와야 하며 `installed=true|false`가 실행본의 설치 상태와 일치하고 `failures=0`이어야 한다. 설치 맵은 `art/<맵>/annex.tscn`, `pieces/<맵>/annex.tscn` 두 파일과 `jeongja/sites.json`의 해당 키가 모두 필요하다. 후보 좌표만 남은 맵은 미설치로 본다. 옵션을 생략하면 15개 맵의 실행 로그 대조만 생략한다.

장거리 입력 재생은 [15맵 진행 검사](playthrough.md)의 임포트 전 게임 사본을 `--source`로 지정한다. 개발 저장소의 `tests/spring/qa-travel/play.py`를 `--pad --tail`로 실행한다. 저장과 복귀를 포함한 각 계획을 새 프로필에서 시작한다. 결과 폴더는 프로젝트 밖에 둔다.

## 4. 랜드마크가 가려지는지 확인하기

[계절 시야 검사](../seasons/verify.md)의 `gl_sight.gd`와 `seasonal_play.py --stamp`를 쓴다. 이때 검사 대상은 이번 게임 사본이다. `tests/vistas15/landmarks.py CROP --runtime GAME`은 각 맵의 재검 목록을 출력한다. 이전 기준은 J~L의 `gl-coal.json`과 나머지 맵의 `gl-weather.json`이다.

1. `full`에 나온 쌍을 맵별로 모아 `gl_sight.gd`에 `--full --only=쌍1,쌍2`를 전달한다. `landmarks.py`에 `--full FULL`을 추가한다.
2. 건물이 바뀌면 자동으로 고르는 카메라 방향도 달라질 수 있다. `locked`에 나온 쌍만 `--full --only=쌍 --locked=이전기준.json`으로 다시 찍는다. `landmarks.py`에 `--locked LOCKED`를 추가한다.
3. 세 폴더의 실행판 지문과 원래 시야 쌍의 일치 여부, 가시 비율과 판정 변화를 확인한다. 자동 시점과 고정 시점을 바꿔 보고하지 않는다.

## 5. 벽을 벗어나 첫 길까지 달리기

`tests/vistas15/landings.gd`는 등반을 마친 발 위치부터 다음 길의 첫 좌표까지를 검사한다. 산길 중심선만 보면 놓치는 두 구간이다. `tests/summer/route.py`의 기존 입력을 재생한 뒤 G의 16번과 H의 41번에서 올라선 자리를 기준으로 삼았다. 끝점은 맵에서 직접 읽는다. 등반 자체와 진행 조건은 긴 여정 재생에서 확인한다.

```bash
XDG_DATA_HOME="$out/landing" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/landings.gd"
```

정자가 없는 계절판은 G 136틱, H 154틱에 도착했다. 정자를 처음 세웠을 때 직진 입력으로 벽에 부딪힌 틱은 G 19, H 184였다. 도착 반경은 15cm다. 두 구간 모두 접지를 유지하면서 벽 접촉 없이 도착해야 통과한다.

## 6. 정자 왕복과 건물 가림

[후보지 지형 측정](panorama.md)은 건물이 없을 때 계곡을 볼 수 있는 방향을 고르는 과정이다. 그 뒤 아래 검사를 실제 일반 맵에 적용한다. 게임 사본을 만들고 임포트한 다음 개발 저장소에서 실행한다.

```bash
python3 -B "$qa/architecture.py" --negative
python3 -B "$qa/eaves.py" --negative
python3 -B "$qa/masonry.py" --negative
walk="$out/walk"
mkdir "$walk"
cp "$out/game/jeongja/sites.json" "$walk/"
XDG_DATA_HOME="$walk/data" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/$qa/deck_walk.gd" -- "$PWD/$qa/headings.json" "$walk" abcdefghijklmno \
  "$PWD/docs/seasons/checks" > "$walk/engine.log" 2>&1
python3 -B "$qa/check_walk.py" "$walk"
```

- 산길이나 턱에 한 번만 세운 뒤 이동 입력으로 계단 앞, 마루, 계단 앞, 출발점까지 걷는다. 마루에 선 높이, 착지, 벽 접촉, 도달 횟수를 본다. 일반 플레이 카메라의 수평각은 `headings.json`에 기록한다. 그래픽 모드에서는 접근·마루에 더해 난간 방향으로 1.39m 걸어가 한 장 더 찍고 돌아오므로 이동 틱 수가 다르다.
- 설치되지 않은 정자는 왕복 대상에서 빼되 나머지 건물과 시야는 같은 방식으로 검사한다. `buildings_sight.gd`는 계절판의 최초·최적 시점과 목표 349쌍을 읽고 목표 중심과 주변 8방향을 잇는 선분과 건물 삼각형을 대조한다. 화면 가시율을 재는 검사가 아니다. 목표 본체와 그 주변 구조물, 다른 건물이 가로지른 경우를 분리해 실제 화면 재검 대상을 고른다.
- 맵을 나눠 실행할 때는 빈 폴더마다 위 명령을 실행하고 `check_walk.py`에 여러 폴더를 넘긴다. 같은 맵이 두 번 있거나 하나라도 빠지면 결과를 내지 않는다. 일부 통과 기록으로 전체를 승인하지 않는다.

## 7. 관문을 걸어서 통과하고 돌아오기

`gate_walk.gd`는 2절에서 단면을 잰 것과 같은 길을 걷는다. 임포트한 게임을 쓰고 각 맵의 첫 위치만 설정한다. 사건 기록을 한 항목씩 채워 조건이 부족한 동안 문이 잠겨 있는지 확인한다. 이후 실제 이동 입력으로 보스 입구까지 걸어가고 같은 길로 돌아온다. 신호는 직접 호출하지 않는다.

```bash
XDG_DATA_HOME="$out/road" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/$qa/gate_walk.gd" > "$out/road.log" 2>&1
grep '^GATE_WALK ' "$out/road.log"
if grep -q 'ERROR:' "$out/road.log"; then exit 1; fi
```

F·I·L 각각 열린 왼쪽 문짝 88°, 보스 입구 진입 1회, 벽 접촉과 접지 이탈 0회, 마지막 출발점 복귀를 확인한다. 기믹 전체를 처음부터 진행한 시간과 혼동하지 않는다. 따로 `gwan/test_gate.gd`에서 각 관문의 지면·진입 조건·복귀를 확인한다. 석등은 각 6기다. 세 쌍이 산길 중심선과 실제로 교차하는지 순서대로 검사하고, 길 가운데부터 좌우 거리(m)와 길의 직각 방향에서 벗어난 각도(°)를 기록한다.

## 8. 저장과 다리

- `tests/carry_save.gd`에서 정상 ID와 누락·불명 ID를 섞은 입력을 대조한다. `tests/highpass/contract/run.py`의 `--live 4 5 --only slots mistake`는 J~O의 실제 맵 데이터를 유지한 채 임시 프로필에서 슬롯과 잘못된 스테이지 번호를 검사한다. `tests/spring/qa-contract/slots.gd`는 `--stage=2`로 연다.
- A 왕복은 `tests/plans/bridge-save.json`의 두 실행을 한 쌍으로 재생한다. 서로 다른 프로세스에서 같은 프로필을 쓴다. 시작부터 기도, 이어하기에서 처음 자리까지 각각 저장값·좌표·이동 입력과 엔진 오류를 본다.

```bash
export XDG_DATA_HOME="$out/bridge/data"
for phase in 000-new 001-resume; do
  dir="$out/bridge/$phase"
  mkdir -p "$dir"
  python3 -c 'import json,sys; print(json.dumps(json.load(open("tests/plans/bridge-save.json"))["runs"][int(sys.argv[1])]))' "${phase%%-*}" > "$dir/run.json"
  godot --headless --path "$out/dev" --fixed-fps 60 --script "$PWD/tests/transit.gd" \
    -- --log="$dir" > "$dir/engine.log" 2>&1
  if grep -q 'ERROR:' "$dir/engine.log"; then exit 1; fi
  python3 -c 'import sys,json; r=json.load(open(sys.argv[1])); print(r["distance_m"]); assert not r["error"]' "$dir/result.json"
done
```

홍예의 상판 표본은 다리당 205개다. 지형 위로 드러난 접속부를 기본 20cm 간격으로 검사한다. 갓돌을 다듬은 뒤에는 아래 5cm 간격 검사까지 실행한다. B·F의 양 끝에서는 다리 축을 기준으로 갓돌 양쪽을 1cm 간격으로 따로 잰다. 실제 지면 바로 위의 발판까지 포함한 값이 `kerb`다. `landing`의 `holes`와 `excess`가 모두 0이어야 한다. `lamps=[2, 2]`는 다리 앞뒤에 길을 사이에 두고 선 석등 한 쌍씩을 뜻한다. `deck_gap`은 석등 기단의 외접원과 상판 사이의 최소 거리다. F의 관문 앞 석등은 이 수에 포함하지 않는다. `heads`의 양방향 진입 화면과 `lower`, `riverbank`의 밑길 화면도 함께 본다.

```bash
XDG_DATA_HOME="$out/abutment" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/hongye/test_bridges.gd" -- abfk --fine > "$out/abutment.log" 2>&1
grep -E 'lamps=|landing samples=|kerb samples=|failures=' "$out/abutment.log"
XDG_DATA_HOME="$out/lamps" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/$qa/bridge_walk.gd" > "$out/lamps.log" 2>&1
grep '^\[bridgehead\]' "$out/lamps.log"
if grep -q 'ERROR:' "$out/abutment.log" "$out/lamps.log"; then exit 1; fi
```

아치 아래에서는 A의 물가 길 중심선, B와 F는 길 중심과 양옆 1m를 측정한다. 높이뿐 아니라 양방향 실제 이동 중 접지와 벽 접촉도 확인한다.

## 9. D 정자의 식생과 빠른 이탈

맵의 모든 준비 처리가 끝나고 `Journey.map_entered`로 조작을 허용한 순간부터 센다. 이보다 앞서 내부 `playable` 신호를 받는 중에 해제를 요청하는 경우와 첫 물리 프레임에서 해제하는 경우는 [장면 교체 두 가지](playthrough.md)로 따로 검사한다. 게임에서는 `Journey.travel`이 전환할 때 0.35초를 더 기다린다.

```bash
XDG_DATA_HOME="$out/d-exit" godot --verbose --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/$qa/leave_d.gd" > "$out/d-exit.log" 2>&1
grep '^D_EXIT ' "$out/d-exit.log"
if grep -Eq 'ERROR:|Leaked instance|WARNING: .*leaked' "$out/d-exit.log"; then exit 1; fi
```

공유 원본의 셰이더·먹선·골안개·식생 지도·봄 설정은 진입 전과 같아야 한다. 장면에서 잠깐 분리된 노드는 다시 식생을 심지 않아야 한다. 실제 D에서는 0틱, 1틱, 4틱에 나가 보고 떠난 뒤 노드가 해제되는지 확인한다. 4틱 동안 머물 때는 식생이 생성돼 있어야 한다.

## 10. 홍예 모형 대조와 아치 아래 구석

실제 플레이 촬영은 2절에 있다. 아래 첫 검사는 배경과 계절의 영향을 빼고 Godot에서 기도굴과 세 다리의 조명·관찰 각도를 맞춘다. `cave.png`를 화강암의 색과 붓결 기준으로 쓴다. `detail`은 세 모델 모두 세로 3.9m가 보인다. `span`은 개구부 전체를 보되 지형 속에 묻히는 부분까지 드러나므로 끝을 잘라낸 자리나 빈 곳을 게임 화면의 구멍으로 해석하지 않는다.

```bash
mkdir -p "$out/model"
xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' \
  godot -w --path "$out/game" --rendering-method gl_compatibility --audio-driver Dummy \
    --disable-render-loop --fixed-fps 60 --resolution 960x540 \
    --script "$PWD/$qa/stonework.gd" -- "$out/model" > "$out/model.log" 2>&1
XDG_DATA_HOME="$out/corner" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/$qa/arch_corner.gd" > "$out/corner.log" 2>&1
grep '^\[corner\]' "$out/corner.log"
if grep -q 'ERROR:' "$out/model.log" "$out/corner.log"; then exit 1; fi
```

아치의 낮은 끝은 밑길 양쪽에서 출발해 15개 지점으로 걸어가고 달려간다. 각 지점에서 가운데로 돌아온다. 매 틱 화면에 그려지는 머리 상자의 모서리와 중심을 지나는 축을 돌 삼각면과 양방향으로 대조한다. 접촉, 접지 이탈, 복귀 실패 중 하나라도 있으면 중단한다. 캐릭터가 바뀌면 새 머리 형상에 맞춰 다시 검증한다.

## 11. A 물가 석축의 발치

```bash
XDG_DATA_HOME="$out/foot" godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/$qa/arch_foot.gd" > "$out/foot.log" 2>&1
grep '^\[foot\]' "$out/foot.log"
if grep -q 'ERROR:' "$out/foot.log"; then exit 1; fi
```

- `reference_clearance_m`은 발 위치 (−218.2180, 1.5206, −10.9521)에서 충돌 캡슐의 축과 다리 삼각면 사이 최단 거리에서 반경을 뺀 값이다. 음수이면 겹친다. 지도나 플레이어의 규격이 바뀌면 이 지점이 여전히 유효한지 먼저 확인한다.
- 여섯 곳에서 각각 걷기와 달리기로 65틱 동안 석축을 향해 밀고, 20cm 이내로 되돌아온다. 움직이는 동안 발·종아리·허벅지와 골반 메시의 모서리를 다리의 두 표면과 양방향으로 대조한다. 모서리가 닿은 틱(`contact_ticks`), 접점이 충돌 범위 안에 들어온 틱(`inside`), 그중 걸을 수 없는 기울기의 면에 닿은 틱(`wall_inside`)은 서로 중복되므로 더하지 않는다. 손과 무기는 검사 대상에서 제외한다.
- 기준점 겹침, 경사 40°를 넘는 옆면의 몸 안쪽 교차, 접근·복귀 실패를 허용하지 않는다. 걷는 면과의 미세한 접점은 따로 기록한다. 진행 방향 표본(`front_m`)과 몸 안쪽 접점 깊이(`deepest_m`)는 각각 1mm까지 검사한다. 발끝이 몸 밖으로 뻗은 경우는 접촉 수와 실제 화면을 함께 본다. 모든 애니메이션에서 발이 닿지 않는다는 보장은 없다.
- 이 검사는 길을 벗어나 석축 쪽으로 계속 미는 조건이다. 접지 이탈은 이전과 대조하고, 정상 통행과 머리 높이는 8절과 10절에서 따로 검사한다.
