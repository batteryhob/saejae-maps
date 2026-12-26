# 갈림길에서 시야가 열린 폭 재기

[세 경로의 연속 입력](../README.md)을 보완하는 **지정 위치 검사**다. 관찰점을 지정해 캐릭터와 실제 게임 카메라를 놓고 72프레임 동안 안정시킨다. 벽에 부딪혀 당겨지는 카메라를 그대로 쓴다. 달리는 동안의 카메라와 미세한 차이가 생길 수 있다.

저장소 최상위에서 Godot 4.7.2로 실행한다. 아래 셸 예시는 각 경우에 새 프로필과 출력 폴더를 만든다.

```sh
root="$PWD"
out="$(mktemp -d)"
for name in line-a line-b line-c wall-a; do
    mkdir -p "$out/$name"
    FIELD="${name##*-}" DEST="$out/$name" CASES="$root/tests/viewpoints/$name.json" \
      XDG_DATA_HOME="$out/$name/data" XDG_CONFIG_HOME="$out/$name/config" \
      XDG_CACHE_HOME="$out/$name/cache" \
      godot --headless --fixed-fps 60 --path "$root" --script "$root/tests/viewpoints/views.gd"
done
printf '%s\n' "$out"
```

이전 판과 대조할 때는 `--path`에 해당 프로젝트의 디렉터리를 넣고 현재 검사를 그대로 쓴다. 화면이 있으면 `--headless` 자리에 `--resolution 1280x720 --rendering-method gl_compatibility --disable-render-loop`를 넣어 화면도 저장할 수 있다.

- `targets`의 각 항목은 세계 좌표 또는 배치 ID다. ID의 기준점 위 1 m를 기본으로 쓰며, 도래골의 곶감은 기준점 위 0.19 m를 쓴다. 카메라에서 표본까지 가는 광선에 충돌 레이어 1이 걸리지 않으면 `clear`, 카메라 시야 안이면 `in_frame`이다. [비교 기록](../../docs/evidence/viewpoints.json)의 `in_frame_clear`는 둘 다 충족한 표본의 번호다. 번호는 0부터 센다. 캐릭터나 HUD가 덮는 경우는 실제 화면으로 확인한다.
- `line`에서 0~4와 5~9는 곁길 중간과 안쪽을 각각 가로지르는 4 m의 단면이다. 길 설계 중심 고도 위 25 cm에 1 m 간격으로 다섯 점씩 고정했다. 지형이 바뀌어도 같은 점을 본다. 나머지 표본은 벽이나 보상이다. 5개 중 몇 개가 열렸는지는 길의 면적이나 발견 확률을 뜻하지 않는다.
- `wall-a`는 난간벽 밑동 기준 높이에서 1 m 위를 따라 18점을 놓는다. 벽의 첫 두 구간을 각각 8, 10등분해 각 구간의 시작점을 취하고, 충돌면을 피하기 위해 x로 −0.25 m, z로 +0.65 m 옮겼다. `span_px`는 열린 표본 중 가장 왼쪽과 오른쪽의 화면 좌표 차이에 1280을 곱한 값이다. 사이에 가림이 있을 수 있다. 나머지 세 점은 돌출부 두 곳과 장인이다.

관찰 중 `on_floor`와 `drift_m`, `aspect`를 확인한다. 공중에 뜨거나 지정 지점에서 15 cm 넘게 밀려난 경우, 화면비가 16∶9와 다르면 직접 비교에서 제외한다. `views.gd`는 측정값을 남기며 변경의 채택 여부는 자동으로 결정하지 않는다.

## 도래골에서 새밭재까지 직선으로 닿는지 확인하기

```sh
out="$(mktemp -d)"
SPACING=0.5 REPORT="$out/headings.jsonl" XDG_DATA_HOME="$out/data" \
 XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
 godot --headless --fixed-fps 60 --path . --script "$PWD/tests/viewpoints/k43.gd"
python3 tests/network.py slope
```

- 첫 검사는 (75, −154)에 세우고 정북부터 동쪽으로 20°까지 0.5°씩 41회 달린다. 방향 전환과 점프는 없다. `b_p9` 안에 목표 고도 60.1 m와 1.9 m 미만 차이로 접지하면 `reached`, 180틱 동안 8 cm 이상 나아가지 못하면 `blocked`다. 출발점 이탈, 순간이동, 카메라 회전이나 시간 초과는 판정에서 제외하며 실행이 실패한다. 실행 성공은 판정이 끝났다는 뜻이다. `status`별 건수를 [보고서](../../docs/evidence/headings.json)와 대조한다.
- 두 번째 검사는 `b_f20`의 중앙과 좌우로 각각 0.5 m, 1 m 옮긴 선을 돌을 든 채 왕복한다. 마이너스는 오르막을 향한 왼쪽이다. 순방향과 역방향 각각 다섯 건에서 목적지 도달과 돌 소지를 검사한다. `max_underfoot`은 접지 때 관측한 발밑의 최대 기울기다. `air`는 공중에 있던 틱 수다. 두 값은 진단용이고 [결과](../../docs/evidence/slope.json)에서 따로 확인한다.

## 수관과 능선

```sh
out="$(mktemp -d)"
for field in a b c; do
    QA_MAP="$field" QA_OUT="$out" XDG_DATA_HOME="$out/$field/data" \
      XDG_CONFIG_HOME="$out/$field/config" XDG_CACHE_HOME="$out/$field/cache" \
      godot --headless --fixed-fps 60 --path . --script "$PWD/tests/canopy.gd" || exit 1
done
FIELD=c DEST="$out/crest" CASES="$PWD/tests/viewpoints/crest-c.json" \
    XDG_DATA_HOME="$out/crest/data" XDG_CONFIG_HOME="$out/crest/conf" XDG_CACHE_HOME="$out/crest/cache" \
    godot --headless --fixed-fps 60 --path . --script "$PWD/tests/viewpoints/crest.gd"
```

- `canopy.gd`는 `sight.gd`의 지형 광선을 먼저 확인한다. 보이도록 선언해 통과한 광선과 그중 관찰 카메라에도 들어오고 막히지 않은 광선을 구분한다. 두 종류 모두 물리 레이어가 비어 있는 임시 수관 삼각형과 교차하는지 확인한다. `clearance_m`은 각 바위·나무 중심부터 가장 가까운 전투터의 반지름과 수평 긴 축의 반폭을 뺀 **평면상 추정치**다. 실제 모델을 교체한 뒤에는 새 잎·가지까지 화면으로 다시 검사한다.
- `crest.gd`는 세 곳에서 기존 입력의 시점을 다시 잡고 화면의 왼쪽 부분을 위에서 아래로 2 px씩 훑는다. 각 열에서 100 m 이내 최초 지형 충돌의 [가로 px, 세로 px, 월드 x, y, z]를 기록한다. 앞쪽 능선과 뒤쪽 산의 투영을 구별하기 위한 단면이다. 100 m는 이 굽이에서만 쓴 거리다. 실제 사진에서 뒤에 있는 더 먼 산과의 구분을 다시 확인한다. 다른 구간은 `crest-c.json`의 카메라·검사 범위와 거리를 새로 정한다.

### 입력한 높이와 지형의 높이가 다를 때

아래는 송곳니재 두 봉우리와 홈을 점검한 좌표다. 맵 ID 뒤에 확인할 X Z를 한 쌍씩 준다. 결과의 Y는 맵 내부 좌표다.

```sh
out="$(mktemp -d)"
XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
  godot --headless --path . --script "$PWD/tests/viewpoints/limits.gd" -- c 18 -212.5 24.6 -209.3 31.5 -206.5
```

- `bare_y`는 길로 깎기 전의 산 높이, `final_y`는 생성한 지면 격자에서 읽은 높이다. `lowest`는 같은 점에서 길·마당·벽을 개별 조회해 낮은 제한 네 개를 뽑은 값이다. `cap`은 해당 비탈이 허용하는 상한, `inside`는 내부 바닥의 높이다. 매끈하게 하는 처리, 침식과 격자 보간이 있어 최종 높이가 첫 번째 제한과 같지 않을 수 있다.
- 1차 조정에서 (31.5, −206.5)의 암릉은 약 79.07 m였고 실제 높이는 68.13 m였다. `c_f22`와 `c_p10` 양쪽 제한이 각각 70.34 m와 70.49 m였다. 이때 한쪽만 고치면 다른 비탈이 계속 제한한다. 인접한 길의 중심선과 폭을 유지했는지 확인하고 꼭 같은 카메라에서 홈과 뒷산을 다시 본다.

### 본길과 양쪽 산 사이의 높이차

`tests/play.py`의 출력 첫 줄에서 실행 폴더를 얻는다. 아래는 `high-left`의 실제 프레임을 사용한 예다. `gate-right`도 다른 출력 폴더에서 별도로 확인한다.

```sh
out="$(mktemp -d)"
python3 -B tests/play.py tests/plans/high-left.json >"$out/run.log" || exit 1
frames="$(head -1 "$out/run.log")/000-new/frames.jsonl"
for field in a b c; do
    XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
      godot --headless --path . --script "$PWD/tests/viewpoints/valley.gd" -- \
      "$field" "$frames" "$out/$field.json" || exit 1
done
```

이동 중 지상에서 약 5 m마다 직전 구간 진행 방향에 수직인 단면을 긋고, 양쪽 60 m까지 2 m마다 측정한 지면과 중앙의 고도차 중 최댓값을 각각 구한다. 음수는 0으로 둔다. `rows`의 각 행은 틱, 바닥, X, Z, 플레이어 발 높이, 왼쪽 상승고, 오른쪽 상승고다. 이동 중단·등반 때는 구간을 끊고, 간격이 5.5 m를 넘거나 중앙 바닥과 발 높이가 0.5 m 넘게 다르거나 단면이 격자를 벗어나면 `dropped`로 분리한다. 벽·다리 메시, 나무와 소품을 더하지 않은 생성 지형의 수치다. 양쪽이 높은 곳과 한쪽이 열리는 곳을 확인한 다음 반드시 플레이 화면에서 다시 본다.

### 하늘을 배경으로 선 두 봉우리

위의 `crest.gd` 출력과 같은 명칭의 플레이 화면이 필요하다. Python 3.10 이상과 Pillow로 실행한다. 아래 예시는 새 폴더에서 시작한다.

```sh
out="$(mktemp -d)"
FIELD=c DEST="$out/crest" CASES="$PWD/tests/viewpoints/crest-c.json" \
    XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
    godot --headless --fixed-fps 60 --path . --script "$PWD/tests/viewpoints/crest.gd"
python3 -B tests/shots.py tests/plans/sight-c.json --out "$out/main" --only up
python3 -B tests/shots.py tests/plans/fork-c.json --out "$out/side" --only earlyup look
python3 -B tests/viewpoints/skyline.py "$out/crest/c-views.json" \
    --play "$out/main/000-map" --fork "$out/side/000-map"
```

화면 X 370~610, 월드 Z ≤ −185 m에서 전경 벽을 빼고 비교한다. 각 지점의 왼쪽과 오른쪽에서 각각 가장 높은 지면을 찾고, 좌우 8 px 이상 떨어진 두 끝 중 더 낮은 끝에서 홈 바닥까지 가장 많이 내려간 부분을 기록한다. `gap_px`는 2 px 간격 광선으로 얻은 값이다. `image_gap_px`는 실제 사진의 같은 세 열에서 Y 20의 하늘 밝기보다 10 이상 어두워지는 첫 화소를 찾아 구한 깊이다. `upper`는 열, 첫 화소의 행, 하늘 밝기다. 두 봉우리가 분리되지 않으면 지형 깊이는 0이고 사진 깊이는 계산하지 않는다. 이 카메라와 회색 재질에 맞춘 관찰 도구다. 앞으로 아트, 조명, 배치가 달라지면 경계와 밝기를 재검토한다.

**거리 제한을 바꾼 대조 검사**　첫 관찰점에서는 100 m 이내의 두 끝과 홈을 사용해 같은 열을 대조하면 지형 38 px, 사진 31 px다. 화면 X 538에서 지형은 Y 230인데 사진은 Y 221부터 어두웠다. 더 먼 산을 포함하면 (30.9, 126.4, −281.5)가 Y 222에 들어온다. 220 m 단면에서 실제로 가장 깊게 보이는 홈은 X 532다. 이때 단면과 사진이 각각 34 px였다. 100 m와 220 m의 값을 모두 [실측 기록](../../docs/evidence/crests.json)에 보존했다.

```sh
sed 's/"limit_m": 100/"limit_m": 220/g' tests/viewpoints/crest-c.json > "$out/far.json"
FIELD=c DEST="$out/far" CASES="$out/far.json" \
    XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
    godot --headless --fixed-fps 60 --path . --script "$PWD/tests/viewpoints/crest.gd"
python3 -B tests/viewpoints/skyline.py "$out/far/c-views.json" \
    --play "$out/main/000-map" --fork "$out/side/000-map"
```

## 참고 아트와 대조할 조망점

[세 맵의 시야와 제한 사항](../../docs/vistas.md)을 읽고 디스플레이가 있는 환경에서 저장소 루트를 작업 디렉터리로 사용한다. 1스테이지 자료는 [관찰점 목록](vistas.json)과 [처음 촬영한 지형](../../docs/evidence/vistas.json)이다.

```sh
python3 -B tests/viewpoints/vistas.py --source . --out ../vista-pass --before docs/evidence/vistas.json
python3 -B tests/viewpoints/guide.py --photos ../vista-pass --out ../vista-pass/guide.html
```

- 첫 번째 명령은 새 임시 폴더에 게임과 `art/`, `pieces/`를 복사해 캐시부터 다시 생성한다. 기본 런타임 목록 밖에 별도 재질·셰이더 폴더를 도입했다면 복사 목록에 추가한다. 결과는 프로젝트 밖의 새 디렉터리에 남긴다. 두 번째 명령은 그 사진에 검수용 구역을 켜고 끄는 HTML을 만든다. `--embed`를 추가하면 사진까지 한 파일에 담는다. 어느 쪽도 사진 파일을 수정하지 않는다.
- 새 단계는 두 명령 모두 `--cases`로 그 단계의 JSON을 지정한다. 먼저 `--before` 없이 실행하고 다음 실행에 첫 결과 디렉터리의 `vistas.json`을 `--before`로 지정한다. 각 행의 경로·틱·바닥·XYZ는 실제 입력의 `frames.jsonl`에서 확인한다. `cliff`는 [대표 절벽 입력](../cliff/README.md)이다. 좌표만 맞춘 화면을 해당 틱의 주행 장면이라고 부르지 않는다.
- 카메라 방향은 해당 위치에서 따로 맞춘다. 지형과 카메라의 충돌은 평소대로 둔다. 캐릭터가 서 있는지와 지정 지점에서 0.5 m 넘게 움직이지 않았는지 검사한다. `body_xy`는 발과 발 위 1.8 m를 투영한 두 좌표다. 실제 모자·장비의 외곽선과 구분한다.
- `range_m`은 1280×720에서 x와 y 각각 20 px부터 40 px마다 쏜 32×18개의 1번 레이어 광선 거리다. 반올림한 정수 m이며 비어 있으면 −1이다. `bands`는 화면 x [400,880), y [160,480)에 들어간 96개 중 20 m 미만, 20~60 m 미만, 60~140 m 미만, 140 m 이상, 맞지 않음 순서다. 구분값은 비교를 위한 거리 구간이다. `median_hit_m`은 맞은 값 중 가운데 값으로 짝수면 큰 쪽을 쓴다. `max_drop_m`은 그중 발높이보다 낮게 맞은 가장 큰 낙차다. 물의 낙차나 이동 가능한 거리를 뜻하지 않는다.
- `reserve`의 `rect`는 이미지 왼쪽 위를 원점으로 한 x 최소, y 최소, x 최대, y 최대의 0~1 값이다. 카메라 위치가 2 cm, 각도·화면비·시야각이 0.01을 초과해 달라지거나 거리 격자가 바뀌면 비교를 중단하고 원인을 확인한다. PNG가 달라졌다는 사실만으로 실패시키지 않는다. 무충돌 식생과 원경, 안개, 미니맵, 그림자와 옷자락은 광선 검사만으로 검증할 수 없다. 두 장을 실제로 보고 붕괴한 윤곽, 시야 침범과 접근 중 가림을 확인한다.

### 1스테이지 조망 후보를 추린 실험

서로 별도로 실행한 [대표 벽 주행](../cliff/README.md)과 [두 관문행](../README.md)의 `frames.jsonl` 경로를 아래 세 변수에 담는다. 여러 구간이 있는 계획에서는 이 실험에서 사용한 첫 연속 주행 기록을 쓴다. 파일 해시는 [입력값](../../docs/evidence/vista-checks.json)과 대조한다.

```sh
python3 -B tests/viewpoints/scout.py --out ../vista-search \
  --trace cliff 11 "$CLIFF_FRAMES" --trace high-left 24 "$LEFT_FRAMES" --trace gate-right 24 "$RIGHT_FRAMES"
```

이동 중 지상에 선 프레임만 남기고 바닥이나 맵이 바뀌거나 이전 표본에서 직선거리 11 m 또는 24 m 이상 떨어지면 추가했다. 매달렸다가 올라서는 구간을 더 자주 보려고 첫 입력의 간격을 줄였다. 발 위 2 m에서 수평 5°마다 고도각 −18°, −9°, 0°, 9°, 18°로 최대 620 m까지 물리 광선을 쏜다. 카메라의 실제 위치와는 다르다.

`directions`는 가까운 뒤쪽 벽을 피하고, 중심이 트여 있으며 양옆에는 가까운 사면이 있고 거리 구간이 많은 지점을 먼저 살핀다. `choose`는 서로 36 m 이상 떨어진 최대 여섯 곳을 택한다. 식의 가중치와 구간은 후보 촬영 수를 제한하는 실험 설정이다. 원자료의 치수나 통과 기준으로 쓰지 않는다. `candidates.json`은 `vistas.py --cases`에 전달할 수 있다. 이후 관찰자가 사진을 대조하고 `reserve`, `basis`, `edge`를 직접 기록해야 비교 화면을 만들 수 있다. 맵이 바뀌면 새 입력으로 위치를 다시 찾고 앞의 시험만으로 누락된 조망점을 별도로 확인한다.
