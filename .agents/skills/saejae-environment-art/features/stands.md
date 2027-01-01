# 식생 관리의 기준: 나무, 고사목, 관목, 풀

식생을 더하거나 고치거나 옮길 때 쓴다. 바꿀 층을 고르고, 그 층의 원본을 고쳐 다시 만들고, 같은 검사와 같은 카메라로 전후를 본다. 반려 기준은 수종, 수형, 맵이 달라도 같다.

## Sub-features

층마다 모양의 원본과 자리의 원본이 따로 있다. 해당하는 원본만 고친다.

|층|모양의 원본|자리의 원본|게임에서 세우는 곳|
|---|---|---|---|
|산 나무|수형 0~2는 [trees](../../../../tools/woodland/trees/README.md), 3 이상은 [habits](../../../../tools/woodland/habits/README.md)|공통 `art/<맵>/siting.json`, D는 `art/d/site/`의 `ledger.json`과 `silhouettes.json`. 여기에 `art/<맵>/clearance.json`의 비탈 보정과 `art/shared/groves/<맵>.json`의 이식을 더한다|[공통 숲](../../../../art/shared/season/grove.gd)의 `_woodland`, [D](../../../../art/d/field.gd)의 `plant_rows`|
|고사목·잔해|산 나무의 골격과 `snag.gdshader`, 부러진 줄기와 통나무는 `burn.gd`|산 나무의 최종 자리, 땅, 불길의 범위. 새로 세우는 고사목은 [자리의 장부](../../../../art/shared/season/dusk/snag.md#자리의-장부)도 본다|[burn.gd](../../../../art/shared/season/dusk/burn.gd)의 `take`와 `plant`. K·L에만 선다|
|관목|[forms.gd](../../../../tools/woodland/shrubs/forms.gd), 색은 `looks.json`|`art/shared/shrubs/plant/<맵>.json`|[thicket.gd](../../../../art/shared/shrubs/thicket.gd)|
|풀·꽃·양치·억새|`art/shared/plants/`와 `art/d/reed/`의 그물|게임이 정해진 씨앗으로 고른다. 보충 포기는 `art/shared/edge/<맵>.json`의 `herbs`|공통 `_meadow`, D `tile`|
|장식 돌|`art/d/stone/`의 그물|`siting.json`의 `stones`, D는 `ledger.json`|공통 `_outcrops`, D `plant_rows`|

- **원본을 고쳐 다시 만든다.** 나무와 관목의 `.res`, `contact.res`, `wash.res`는 결과물이라 직접 고치지 않는다. 풀과 돌은 그물만 있고 짓는 코드가 저장소에 없다. 있는 그물을 쓰고, 새 모양이 필요하면 다시 지을 수 있는 코드와 함께 넣는다.
- **그물 하나를 열다섯 맵이 나눠 쓴다.** 철은 `_paint`(D는 `own`)가 맵 안에서 복제한 재질로 가른다. 철이나 맵에 맞춘 나무 그물을 따로 두지 않는다.
- **층을 서로 대신하지 않는다.** 성목을 줄이거나 밑동을 묻어 관목이나 어린나무로 쓰지 않고, 산 나무를 검게 칠해 잔해로 쓰지 않는다. `edge`의 `young`은 늘 비운다.
- **없으면 멈춘다.** 그물이나 자리표가 빠지면 다른 모델, 빈 표, 기본값으로 채우지 않고 빠진 것을 고친다.
- **수를 나눠 센다.** 수종과 수형, 거리별 그물, 표에 적힌 수, 화면에 선 수는 서로 다르다. K·L에서 탄 나무가 된 것과 건물에 자리를 내준 것은 누락이 아니다.

빛과 안개는 [계절](seasons.md), 먹선과 수피의 색은 [붓결](brush.md), 바람·풀의 난수·거리 전환은 [보행](movement.md), 한 장면의 판정은 [공통 화풍](style.md)을 따른다.

## How to get to it (user POV)

B 정자에 올라 시야를 가린 나무를 찾는다. D·E 기도굴의 접근로와 귀환로에서 소나무와 벚나무 밑동을 낮은 각도로 본다. G의 물가와 안쪽 숲, J의 억새벌을 걷고 O 정상에서 뒤돈다. 잔가지는 K·L의 탄 숲과 잎이 진 M~O에서 하늘이나 눈밭을 배경으로 올려다본다.

느티나무는 낮고 완만한 곳, 버드나무는 물가, 서어나무는 골, 솔과 참나무는 마른 비탈에 섰는지 본다. 나무가 길을 따라 줄 선 곳, 같은 모델이 나란한 곳, 군락 사이의 시선이 닫힌 곳을 좌표로 적는다. 전투터·여우 단서·관문·정자 쪽도 돌아본다.

## Driving it with Godot

1. **고칠 원본을 정한다.** '그대로 둘 것'이 하나라도 달라지면 반려한다.

|하려는 일|고칠 것|그대로 둘 것|이어서 할 단계|
|---|---|---|---|
|잔가지·이음새·밑동|그 수형을 짓는 코드|자리표, 자리의 장부, 다른 수형, 고사목의 수와 자리|2, 3, 5, 7|
|수형 추가|`habits/forms.py`의 함수와 `FORMS`, 설 자리를 적는 `mix.json`|나무의 수·자리·크기·방향. 수형 번호만 바뀐다|2~5, 7|
|수종 추가|`trees/`의 수종 파일, 줄기와 수관 재질, 수종 이름을 적어 둔 코드|다른 수종의 그물과 재질|2~5, 7|
|이식과 밀도|나무의 자리표|그물과 재질|4, 5, 7. K·L은 3도|
|고사목·잔해|[snag.md](../../../../art/shared/season/dusk/snag.md)의 표에서 고른 것 하나|산 나무의 그물과 자리표|3, 5, 7|
|관목|`forms.gd`, `looks.json`, `plant/<맵>.json`|나무와 풀의 그물과 자리표|6, 7|
|풀·꽃·억새|`_meadow`, `tile`, `herbs`. 새 종은 [집계기](../../../../tools/woodland/audit/census.py)의 `KINDS`·`PLAN`|나무와 관목, 난수를 부르는 차례|[보행](movement.md), 7|

수종을 더할 때는 쓰임이 가장 가까운 수종의 이름으로 코드를 찾아 빠짐없이 잇는다. 계절 교체, 산불, 배치 후보, 크기 표, 조사기의 분류가 나온다.

```bash
grep -rlw hornbeam --include='*.gd' --include='*.py' art src tools
```

2. **나무의 모양을 짓는다.** 그물 이름은 `<수종>_<거리>_<수형>.res`이고 거리는 0 근경, 1 중경, 2 원경이다. 모든 수형에 같은 기준을 쓴다.
   - **골격.** 원점, 굵은 가지, 수관의 중심, 밑동의 갈래, 재질 슬롯은 세 거리가 같다. 멀어지며 잔가지만 줄인다. 가지의 굵기와 이음은 [이음새](../../../../tools/woodland/trees/README.md#이음새)를 따르되 수종마다 다른 가지의 결은 남긴다.
   - **잔가지.** 잎이나 꽃 뭉치를 들거나 다음 가지로 이어지는 것만 둔다. 털처럼 삐친 것, 밑동의 맹아, 뭉치 속의 잔가지는 세 거리 모두 그리지 않는다. 제 가지에서 뜬 뭉치는 [받침](../../../../tools/woodland/trees/README.md#잔가지와-받침)으로 잇는다. 걷을 가지도 난수는 그대로 부르고 그리기만 건너뛰어야 나머지 가지와 잎이 제자리에 남는다.
   - **밑동.** 줄기의 아랫단이 한 그물로 벌어져 땅에 든다. 원통, 목, 뿌리, 받침을 따로 만들어 붙이지 않는다. 허리 아래에서 땅까지 줄곧 넓어지고, 땅에 닿는 윤곽은 4~6갈래다. 갈래는 길이, 너비, 사이가 고르지 않고 한쪽이 길며, 세 거리에서 수와 방향이 같다. 낮은 데서 갈라진 옆줄기는 밑동의 속을 지나 땅에 든다. 짓는 법은 [밑동](../../../../tools/woodland/trees/README.md#밑동)에 있다.
   - **땅.** 비탈에 맞추는 일은 [밑동 셰이더](../../../../art/shared/shaders/rooting.gdshaderinc)가 한다. 그물은 원점보다 10 cm 높은 평지에 선 꼴로 짓고, 아랫단은 그 땅에서 20 cm보다 깊이 내린다.
   - **재질.** 줄기 셰이더마다 `root_follow`와 `root_shade`를 잇는다. 정점 색(공통 G, 자작 R)에는 반지름을 0.30 m(자작 0.216 m)로 나눈 굵기를 적되, 밑동은 갈래의 끝까지 1로 맺는다. 작게 적으면 셰이더가 뿌리로 읽어 갈래만 따로 내린다. 밑동에 이끼나 초록을 얹지 않는다.
   - **먹선.** 새 셰이더에는 `SS_BACK`을 잇는다. 키와 반지름은 같은 수종의 가장 큰 수형을 넘기지 않는다. [먹선의 몸](brush.md)은 같은 재질을 쓰는 가장 큰 나무를 따르므로 넘기면 있던 나무의 선까지 달라진다.

```bash
trial=$(mktemp -d "$run/work/trial-XXXXXX")
cp -R "$project/." "$trial/"
python3 -B tools/woodland/trees/build.py --out "$run/work/trees" --into "$trial" pine
python3 -B tools/woodland/habits/build.py --out "$run/work/habits" --into "$trial" pine_3
for side in before after; do
  if [[ "$side" == before ]]; then game="$before/work/project"; else game="$trial"; fi
  "${GODOT:-godot}" --headless --path "$game" --script "$PWD/tools/woodland/trees/mesh.gd" -- dump "$run/work/mesh-$side"
  "${display[@]}" "${GODOT:-godot}" -w --resolution 480x480 --path "$game" --rendering-method gl_compatibility \
    --script "$PWD/tools/woodland/trees/look.gd" -- whole "$run/work/look-$side" pine
done
python3 -B tools/woodland/trees/check.py "$run/work/mesh-after" --full --against "$run/work/mesh-before" --out "$out/mesh"
python3 -B tools/woodland/trees/pairs.py "$run/work/look-before" "$run/work/look-after" "$out/look.jpg"
```

[조형 검사](../../../../tools/woodland/trees/README.md#검사)는 이음, 밑동, 가는 가지(`hair`), 뜬 뭉치(`leaf`)를 잰다. 나무가 아름다운지, 수형끼리 겹쳐 보이는지, 거리가 바뀔 때 튀는지는 재지 못하므로 `look.jpg`에서 잎을 단 모습과 벗긴 모습을 세 거리로 견준다. 수형이나 수종을 더하면 `check.py`의 `LOBES`에 그 밑동의 갈래 수를 적는다. 확인한 `.res`만 작업본으로 옮긴다.

3. **고사목은 골격만 나눠 쓴다.** 굵은 가지와 밑동은 산 나무의 그물 그대로다. 잎이 없고 껍질과 숯은 `snag.gdshader`로 칠하며, 부러진 줄기·밑동·통나무는 `burn.gd`가 제 그물로 짓는다.
   - 심은 나무가 탄 것은 그 나무의 자리와 방향을 따른다. 새로 세우는 고사목은 둘레의 나무·돌·관목, 땅, 불길의 범위, 자리의 장부로 정한다. 어느 쪽도 산 나무 그물의 점을 읽지 않으므로 잔가지나 밑동, 점의 수와 차례가 달라져도 배치는 같아야 한다.
   - 산 나무를 고쳤으면 장부는 그대로 두고 [배치 검사](../../../../tools/woodland/audit/snags.gd)를 돌린다. 걸리면 장부나 산 나무의 점을 맞추지 말고 [고치는 순서](../../../../art/shared/season/dusk/snag.md#고치는-순서)를 따른다. 장부에는 고사목에 쓸 수형이나 수종을 더할 때만 새 줄을 잰다.
   - 길, 시선, 돌, 관목과 겹치는지는 배치 검사가 보지 않는다. 굵은 가지를 고쳤거나 나무를 옮겼으면 [잔해 검사](../../../../docs/nature/charcheck.md#재현)도 돌린다. 밑동의 접지는 5단계가 본다.

배치 검사는 K·L에 서는 그물이나 나무의 자리를 고쳤을 때 전후 두 판에서 실행한다. `after`에서 앞 판의 배치와 견준다. 자리를 일부러 바꾼 판에서는 `이전 판과 다르다`가 나오는 것이 맞고, 다른 것은 걸리면 안 된다.

```bash
snags=(kl "$out/snags")
if [[ "$pass" == after ]]; then snags+=("$before/evidence/before/snags"); fi
python3 "$qa" drive "$run" tools/woodland/audit/snags.gd "${snags[@]}"
```

4. **자리를 정한다.** 비울 곳을 먼저 예약하고 나무, 돌, 관목, 풀 순으로 둔다.
   - **동선과 시선.** 길, 물, 전투터, 차는 자리, 건물과 물건 곁, 단서·관문·전망의 시선을 비운다. [siting.gd](../../../../art/shared/siting.gd)는 세 거리 가운데 가장 큰 반경과 높이를 [Land.bars](../../../../src/geo/land.gd)에 묻는다. 80%까지 줄여도 걸리면 자리를 바꾼다. 수관을 원통으로 어림한 값이라 처진 가지와 바람에 흔들린 잎은 아래 도구와 화면에서 다시 본다.
   - **군락.** 땅에 맞는 수종을 모으고 군락 사이로 골과 능선이 보이게 비운다. 같은 모델의 간격과 벼랑에 세우지 않을 수형은 [수형의 자리](../../../../tools/woodland/habits/README.md#서는-자리)를 따른다.
   - **계절과 밀도.** [스테이지의 진행](../../../../brief.md#환경-아트의-기준--ao)과 땅의 꼴을 따른다. 겨울에는 눈밭, 가을에는 억새벌의 트인 자리를 남기고 K·L에서는 산 나무를 줄이고 탄 나무를 늘린다. 맵 전체에 배율을 곱하거나 옛 수량에 맞춰 숲을 다시 뽑지 않는다. 비슷한 지형끼리 면적당 수, 성목이 끊긴 구간, 빈자리를 [식생 검수](../../saejae-level-review/references/vegetation.md)로 대조하고 일부러 비운 곳은 까닭을 적는다.
   - **이식.** 몇 그루는 `groves/<맵>.json`에 `[원래 x, 원래 z, 새 x, 새 y, 새 z]`를 적어 옮긴다. 새 y는 원래 묻힌 깊이를 지킨 높이다. 원래 행이 남아 모델, 크기, 방향, 색이 그대로다. 맵이 충돌과 함께 정한 소나무는 그림만 옮기거나 지우지 않는다.

몇 그루는 이식으로 끝낸다. 지형이 넓게 바뀌었거나 숲을 다시 짤 때만 표에서 하나를 고른다. D·E에는 일부만 맞추는 도구가 없다.

|범위|도구|지킬 것|
|---|---|---|
|A~C·F~I의 일부|[refit](../../../../tools/woodland/placement/refit/README.md)|`before`는 배치를 마지막으로 맞춘 판이다. 새로 생긴 위반만 고친다|
|G~I 전체|[summer](../../../../tools/woodland/summer/README.md)|바탕 숲만 짓는다. 배포본은 그 위에 [빈 자리](../../../../tools/woodland/placement/infill/README.md)를 더 채운 것이라 그대로 덮어쓰면 나무가 줄어든다|
|J~O 전체|[j_o](../../../../tools/woodland/j_o/README.md)|구성표 `groves.gd`를 고치고 `--publish`는 쓰지 않는다|
|A~F 전체|[placement](../../../../tools/woodland/placement/README.md)|여섯 맵을 한꺼번에 계산한다. `final/SUCCESS`에 `generation`이 적힌 결과만 쓴다|

```bash
# G의 바뀐 곳. before와 run이 다른 판이어야 한다
python3 -B "$raw/tools/woodland/placement/refit/refit.py" --before "$before/work/source" --game "$raw" --out "$run/work/refit" g
# G의 바탕 숲
python3 -B "$raw/tools/woodland/summer/bake.py" --out "$run/work/summer" g
# K의 검사와 다시 짓기
python3 -B "$raw/tools/woodland/j_o/build.py" --out "$run/work/autumn-check" --check k
python3 -B "$raw/tools/woodland/j_o/dense.py" --out "$run/work/autumn-trial" k
```

   - 맵 전체를 다시 지으면 이식표가 비워져 손으로 옮긴 행이 사라진다. 남길 행을 골라 다시 넣는다. summer와 j_o는 수형을 0~2에서만 고르므로 `mix.json`의 자리를 맞추고 [mix.py](../../../../tools/woodland/habits/mix.py)의 `--apply`로 3 이상을 다시 넣는다.
   - refit은 `report.json`에서 이동·제거·보류 이유를, summer는 `final.txt`에서, j_o는 `CHECKED`·`GROWN`에서 결과를 읽는다. `COUNT` 밖의 행이 남거나 시야 검사가 실패하면 반려한다.
   - `siting.json`, `clearance.json`, `contact.res`, `wash.res`, `art/shared/{edge,groves}/<맵>.json`은 한 벌이라 함께 옮긴다. D는 `site/ledger.json`, `contact.res`, `site/wash.res`다.

5. **접지와 음영을 다시 잰다.** 전후 각 판에서 실행한다. 그물이나 공통 배치를 바꾸면 전체 맵을, 한 맵의 자리만 바꾸면 그 맵을 잰다. 비탈 보정과 이식을 거쳐 실제로 선 나무와 선 채 탄 나무를 읽는다.

```bash
trees="$out/trees"
mkdir "$trees"
python3 "$qa" drive "$run" tools/woodland/audit/small_trees.gd abcdefghijklmno "$trees/raw"
OPENBLAS_NUM_THREADS=1 python3 -B "$project/tools/woodland/audit/small_trees.py" \
  "$trees/raw" --maps abcdefghijklmno --fine --out "$trees/report"
```

   - 종료값 2면 입력부터, 1이면 `report/review.csv`의 [경고](../../../../tools/woodland/audit/small_trees.md#회귀-기준)를 재현한다. 최종 판정은 `--fine`을 주고 `--baseline` 없이 한다. 0이어도 `focus=1`인 나무와 [실제 삼각면](../../../../tools/woodland/audit/small_trees.md#표본과-실제-삼각면)은 화면에서 본다.
   - 걸린 나무는 이식으로 자리만 옮긴다. 한 그루를 통과시키려고 공통 그물, 셰이더, 경고 조건을 바꾸지 않는다. 셰이더의 식을 고치면 [rooting.py](../../../../tools/woodland/audit/rooting.py)도 같은 식으로 고친다.
   - `Missing root support`는 오류다. 지면 격자보다 2 m 넘게 높은 벼랑 위 나무는 [rooting.gd](../../../../art/shared/rooting.gd)의 `stand`가 둘레에 충돌면의 높이를 적는다. 둘레 9 m 안에 그 점을 읽을 골짜기 나무가 없어야 한다.

골격과 자리표를 두고 모양만 고친 판은 나무의 모델, 자리, 방향이 그대로여야 한다. 고사목은 3단계의 배치 검사가 견준다.

```bash
python3 - "$before/evidence/before/trees/raw" "$trees/raw" <<'PY'
import json, sys
from pathlib import Path
names = [p.name for p in sorted(Path(sys.argv[2]).glob("*.json"))]
changed = []
for name in names:
    old, new = (json.loads((Path(folder)/name).read_text()) for folder in sys.argv[1:])
    changed += [f"{name} {part} {len(old[part])} → {len(new[part])}" for part in ("rows", "fixed", "crest")
                if sorted(old[part]) != sorted(new[part])]
if changed or not names: raise SystemExit("\n".join(changed) or "수집한 맵이 없음")
PY
```

자리, 수형, 그물의 크기가 바뀌었으면 그 둘레의 접지 음영과 수관 채색을 [다시 굽는다](../../../../tools/woodland/habits/README.md#나무-그늘). `trial`은 고친 그물과 자리표를 넣은 사본이다. D의 물 흐름처럼 나무와 무관한 곳은 그대로 남아야 한다.

```bash
python3 -B tools/woodland/habits/shade.py --before "$before/work/project" --game "$trial" --out "$run/work/shade" k
```

6. **관목은 따로 만든다.** [종별 그물과 물감](../../../../art/shared/shrubs/README.md)을 먼저 본다. 색은 `looks.json`, 자리는 `plant/<맵>.json`만 고치고, 수형을 바꿀 때만 그물을 다시 짓는다. `forms.gd`의 `KEEP`·`GROW`는 `shrub.gdshader`와 맞춘다. 국수나무 예시는 그물 18개와 측정표 6행을 확인한다.

```bash
forms=$(mktemp -d "$run/work/forms-XXXXXX")
cp -R "$project/." "$forms/"
XDG_DATA_HOME="$run/work/forms-data" "${GODOT:-godot}" --headless --path "$forms" \
  --script res://tools/woodland/shrubs/build.gd -- guksu 2>&1 | tee "$out/forms.log"
if grep 'ERROR:' "$out/forms.log"; then exit 1; fi
test "$(grep -c '^guksu ' "$out/forms.log")" -eq 6
(cd "$forms" && python3 -B "$shrubs")
```

검수한 그물·측정표·장부를 작업본에 옮기고 새 사본을 [Launch](../SKILL.md#launch)한 뒤 장부를 다시 묻는다. 나무나 돌을 옮겼을 때도 실행한다.

```bash
python3 "$qa" drive "$run" tools/woodland/shrubs/plant.gd "$maps" --check
(cd "$project" && python3 -B "$shrubs")
```

7. **같은 카메라로 전후를 본다.** 발 위치, 방향, 화각, 해상도, 철이 같은 화면끼리만 견준다. [전후 보행](../SKILL.md#drive)에 [촬영표](../../saejae-integration-qa/features/camera.md)를 더하고, 없는 구도는 계획 파일에 적어 두 판에 함께 쓴다.

```bash
"${display[@]}" python3 "$qa" capture "$run" .agents/skills/saejae-integration-qa/references/pines-water.json d
```

   - **세 거리.** 나무 그물은 플레이어 발에서 잰 거리로 바뀐다. 카메라만 당기면 원경 그물이 크게 찍히므로 [전환 거리](movement.md#sub-features) 안팎에 플레이어를 세워 같은 나무를 근·중·원경으로 찍는다. 다가가고 물러나며 가지나 밑동이 튀는 순간도 본다.
   - **고를 나무.** `trees.csv`에서 `root_again`이 0보다 크거나 `root_bare`가 큰 나무, `focus=1`인 나무, K·L의 `burnt=1`인 나무를 고른다. `x,y,z`가 실제 자리다. 비탈에서는 걸어서 닿는 낮은 쪽과 양옆에서 본다.
   - **동선과 가림.** 길, 전투터, 여우 단서, 관문, 정자를 [움직이며 확인](movement.md)한다. 단서는 [단서 가림](../../../../docs/seasons/verify.md#단서-가림)의 같은 구도로 대조한다.

### 반려 조건

세 거리 가운데 하나라도 걸리면 반려한다. 원인 하나만 고쳐 같은 시점을 다시 찍는다. 검사의 종료값 0은 화면 판정을 대신하지 않는다.

|보이는 것|먼저 볼 곳|
|---|---|
|털처럼 삐친 가지, 공중에 뜬 잎과 꽃 뭉치|조형 검사의 `hair`와 `leaf`, 그 수형을 짓는 코드|
|줄기 밑에 따로 선 원통과 받침, 꽂은 뿌리, 잘록한 목, 한 단 꺾인 턱, 갈래 없이 둘레가 고른 치마|조형 검사의 `apart`, `torn`, `flare`, `lobes`와 [밑동](../../../../tools/woodland/trees/README.md#밑동)을 짓는 코드|
|손가락이나 지문의 줄처럼 가늘게 뻗은 갈래, 밑동을 가로로 한 바퀴 두른 껍질의 먹선|같은 코드에서 갈래의 너비와 껍질의 세로 결|
|거리가 바뀔 때 달라지는 굵은 가지, 수관의 중심, 밑동의 갈래|조형 검사의 `drift`, `lobes`, `aim`|
|땅에서 뜬 밑동, 묻혔다 다시 나온 갈래, 통째로 묻혀 기둥처럼 선 줄기|5단계의 경고, 나무의 자리, 밑동 셰이더|
|밑동의 이끼나 초록, 가지 사이와 관목·풀에 두른 먹선|[붓결과 먹선](brush.md)|
|모양만 고쳤는데 달라진 나무나 고사목의 자리|나무는 난수의 차례, 고사목은 3단계의 배치 검사|
|잎이 남은 고사목, 줄인 성목으로 채운 관목 자리|각 층의 원본|
|줄 선 나무, 나란한 같은 모델, 까닭 없는 공백, 길과 단서를 막은 수관|나무의 자리표|
|옮긴 나무가 남긴 그림자|`contact.res`, `wash.res`|
|다른 맵까지 번진 색|[재질의 복제와 이탈 검사](seasons.md)|

## Gotchas

- 지물 앞 나무가 작거나 겹쳐 보이면 `trees.csv`에서 `review.csv`에 없는 이웃까지 찾아 한 그루씩 가른다. 같은 자리에서 균일 배율, 방향, 가지 굽힘을 먼저 견주고, 그래도 겹칠 때만 일반목 하나를 [Ledger.remove](../../../../tools/woodland/placement/infill/ledger.py)로 뺀다. D는 [수형표](../../../../art/d/site/silhouettes.json)가 수형 번호와 방향을 덮어쓰고 `style`로 굽힘을 정하므로 그 행도 함께 정리한다.
- 작다는 이유만으로 지우지 않는다. [비탈 보정](../../../../art/shared/clearance.gd)의 `YOUNG_STANDS`와 [군락 이동](../../../../art/shared/grove_layout.gd)의 `pose`를 거친 최종 자세부터 본다.
- 지면 격자를 벗어난 맵 경계의 밑동은 배경 산(`Sky/Distance`)에 닿는지 화면에서 본다. `floor`가 `solid`나 `crest`인 나무도 수관의 파묻힘을 격자로 잴 수 없으므로 암반 접점을 화면에서 본다.
- J~O의 `CHECKED`가 나와도 `<맵>/shared-sight.txt`를 연다. [공간 검사기](../../../../tools/woodland/j_o/sight.cpp)는 `CROSS`만 실패로 세고, 카메라에 가까운 잎 `NEAR`와 맵이 정한 소나무 `PINE`은 적기만 한다. `at`은 검사선이 닿은 점이지 발 위치가 아니다. K의 [고정 소나무](../../../../maps/k_data.gd) `k_pine2`는 `(-27, -213)` 쪽 마당의 여유와 `(100.5, 38.5)` 쪽 길의 카메라를 [직접 이동해 확인](movement.md)한다.
- 새 맵은 `siting.json`, `clearance.json`, `art/shared/edge/<맵>.json`, `groves/<맵>.json`부터 만든다. 이식이 없으면 `groves`는 `[]`, `edge`는 `herbs`와 빈 `young`이다. 수집기의 허용 맵, 분석기의 `MAPS`, 5단계의 맵 글자, 통합 QA의 대상도 함께 늘린다.
- `plant.gd`는 `--check`를 빼면 장부와 `counts.json`을 다시 쓰므로 관목을 새로 심는 일은 별도 사본에서만 한다. 먼저 맵을 열기 때문에 새 맵의 사본에는 `rows`가 빈 장부를 두고, 생성 뒤 0그루면 반려한다. `looks.json.maps`, `spots.json`, `plant.gd`의 `stage_of`·`TASTE`·`FAVOUR`도 맞춘다.
- 정자 지붕과 관문에 잎이 실제로 닿는지는 충돌 검사로 다 잡히지 않는다. 화면에서 보고 닿는 나무만 옮긴다.
