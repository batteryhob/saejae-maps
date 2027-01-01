# 군락과 여백을 만드는 성목·돌·관목

## Sub-features

- [공통 숲](../../../../art/shared/season/grove.gd)의 `_reserve → _woodland → _outcrops`와 [D](../../../../art/d/field.gd)의 `read_plan → layout.bank → tile`를 구분한다. 공통은 `art/<맵>/siting.json`의 `version=2`, `map`, `trees`, `stones`를 읽고 D는 `art/d/site/ledger.json`과 `silhouettes.json`을 쓴다. 채색은 공통의 `_paint`와 D의 `own`·`dressed`가 맵 안에서 복제한 재질에만 적용한다. [골안개](../../../../art/shared/season/vale.gd)를 입힐 때 `material_override`에 가려진 원본을 변경하지 않는다. [이탈 검사](seasons.md)로 공유 원본을 확인한다.
- 모델 종류·수형, 거리별 파일, 심은 수, 실제 화면에 선 수를 따로 센다. K·L에서 탄 나무로 바뀐 수와 건물 자리를 양보한 수를 누락으로 세지 않는다.

## How to get to it (user POV)

B 정자에 올라 시야를 가린 나무를 찾고, D·E 기도굴의 접근로와 귀환로에서 소나무와 벚나무 밑동을 낮은 각도로 본다. G에서 물가와 안쪽 숲을 차례로 걷고 J의 억새벌, O 정상에서 뒤돈다. 낮고 완만한 곳의 느티나무, 물가 버드나무, 골의 서어나무, 마른 비탈의 솔과 참나무가 땅에 맞는지 본다. 나무가 도로처럼 줄 서거나 군락 사이 시선이 닫히는 곳, 똑같은 갈림줄기가 나란한 곳을 좌표로 적는다. 전투터·여우 단서·관문·정자 쪽도 돌아본다.

## Driving it with Godot

1. **모델을 먼저 정한다.** `art/shared/plants/zelkova_0_2.res`의 가운데 숫자는 거리 0~2, 끝은 수형이다. 같은 수형의 뿌리·큰 갈림·수관 중심과 재질 슬롯을 맞추고 멀어지며 잔가지만 줄인다. 자작은 `art/d/birch/`를 읽는다. 새 수종은 같은 이름 규칙의 세 단계와 줄기·수관 재질을 준비하고 `_mesh`, `_tree_models`, 계절 교체, 배치 후보 및 조사기의 분류를 함께 연결한다. 줄기 밑과 뿌리는 원점보다 10 cm 높은 평지에 선 꼴로 만들고, 비탈에는 [밑동 셰이더](../../../../art/shared/shaders/rooting.gdshaderinc)가 앉힌다. 뿌리 끝을 흙에 넣는 일도 셰이더가 하므로 그물에서 따로 묻지 않는다. 새 줄기 재질에도 `root_follow`와 `root_shade`를 잇는다. 정점 색(공통 G, 자작 R)의 굵기는 밑동에서 1, 뿌리 끝에서 0이다. 셰이더는 굵기 1을 반지름 0.30 m(자작 0.216 m)로 읽어 고리마다 내릴 깊이를 정하므로, 뿌리의 굵기는 실제 반지름과 맞춘다. 뿌리는 줄기와 떨어진 관으로 두고 줄기 밑과 뿌리 끝의 열린 가장자리만 y −0.1 m 아래로 내린다. 원경 뿌리는 [far_roots.gd](../../../../tools/woodland/far_roots.gd)로 중경 그물에서 옮긴다. 기존 성목·돌은 배포된 그물을 재사용한다. 식재 도구로 원형이 생성되지는 않는다. 더하거나 고친 수형은 [공통 기준](#새-나무와-기존-나무에-함께-쓰는-기준)으로 판정한다.
2. **바위는 역할을 가른다.** 공통 장식은 `art/d/stone/`의 `gravel, shard, slab, talus, bedrock` 각 3형이다. D는 `stream`·`tor`도 쓴다. [기도굴의 암반 판정](../../../../grotto/bank_rocks.tres)은 별도로 관리한다. `slab_2.res`의 2는 변형이다. 새 돌은 같은 원점·접지 깊이·재질로 만들고 분류를 늘릴 때 `STONE`, D, 조사기와 `footing.gd`까지 맞춘다. `_outcrops`는 경사 법선에 맞추고 크기 × 0.069 m만큼 낮춘다. 겨울 `berry`는 같은 묶음의 식생이다. 충돌·등반이 필요한 암반은 지형의 원래 조각을 보존한다.
3. **빈 곳부터 예약한다.** [siting.gd](../../../../art/shared/siting.gd)의 `allow`와 `tree_scale`은 실제 세 단계 최대 반경·높이를 [Land.bars](../../../../src/geo/land.gd)에 묻는다. 통과한 배율을 쓴다. 80%까지 줄여도 안 맞으면 자리를 바꾼다. 여름은 같은 수종·수형의 9 m 이내 반복도 피한다. 고정 소나무는 임의 삭제하지 않는다. `grove_layout.gd`의 최종 위치, `clearance.gd`, `rooting.gd`, `footprint.gd`와 바람에 흔들리는 실제 수관까지 확인한다.
4. **범위에 맞게 다시 굽는다.** 다음 세 방법 중 하나를 고른다. [공통 절차](../SKILL.md)의 전후 사본을 쓴다. 아래 예시는 지형 일부만 바뀐 F다. A~C·F~I의 [refit](../../../../tools/woodland/placement/refit/README.md)은 배치를 마지막으로 맞췄던 판이 `before`일 때만 쓴다. 그 판과 지금의 차이에서 생긴 새 위반만 고친다.

```bash
test "$run" != "$before"
python3 -B "$raw/tools/woodland/placement/refit/refit.py" --before "$before/work/source" --game "$raw" --out "$run/work/refit" f
```

D·E 또는 A~F의 전면 재설계는 [기존 원형을 이식](../../../../tools/woodland/placement/README.md)한다. 이 명령은 여섯 맵을 모두 계산한다. Python 3.12 이상에서 건물까지 포함한 통합 사본을 직접 넣는다.

```bash
python3 -B "$raw/tools/woodland/placement/run.py" --game "$raw" --out "$run/work/placement"
test "$(cat "$run/work/placement/final/SUCCESS")" = generation
```

[여름](../../../../tools/woodland/summer/README.md)과 [J~O](../../../../tools/woodland/j_o/README.md)의 내부 복사 목록에는 `pieces`와 건물이 빠져 있다. `ground.tscn`의 `Shrines` 등 의존성이 끊기므로 일회용 사본에서만 복사 목록을 통합판에 맞춘다. 아래 준비 후 대상 철에 해당하는 명령만 실행한다.

```bash
trial=$(mktemp -d "$run/work/woodland-XXXXXX")
cp -R "$raw/." "$trial/"
python3 -B - "$qa" "$trial" <<'PY'
from pathlib import Path
import runpy, sys
root = Path(sys.argv[2])
trees = tuple(name for name in runpy.run_path(sys.argv[1])["RUNTIME"] if (root/name).is_dir())
for tool, var, old in [("summer/bake.py", "tree", '("src", "art", "fonts", "maps")'),
                       ("j_o/build.py", "top", '("art", "fonts", "maps", "src")')]:
    path = root/"tools/woodland"/tool
    text = path.read_text()
    line = f"for {var} in {old}:"
    if text.count(line) != 1: raise SystemExit(f"{path} 복사 범위 재확인")
    path.write_text(text.replace(line, f"for {var} in {trees!r}:"))
PY
```

```bash
python3 -B "$trial/tools/woodland/summer/bake.py" --out "$run/work/summer" g
```

```bash
python3 -B "$trial/tools/woodland/j_o/build.py" --out "$run/work/autumn-check" --check k
python3 -B "$trial/tools/woodland/j_o/dense.py" --out "$run/work/autumn-trial" k
```

5. **후보를 대조한다.** `work/refit/f/report.json`의 이동·제거·보류 이유, `work/summer/g/final.txt`의 나무·돌 수, J~O의 `CHECKED`와 `GROWN`을 대조한다. `COUNT` 외 위반이 남거나 J~O의 시야 검사가 실패하면 반려한다. `--publish`는 쓰지 않는다. 검수한 변경분만 옮긴다. 공통 맵은 `siting.json`, `clearance.json`, `contact.res`, `wash.res`, `art/shared/{edge,groves}/<맵>.json`을 대조한다. D는 `site/ledger.json`, `contact.res`와 물 흐름 채널이 든 `site/wash.res`를 확인한다. 옛 나무 그림자가 빈 자리에 남으면 최종 변환으로 접지와 수관 음영을 다시 굽는다.
6. **관목은 따로 만든다.** [forms.gd](../../../../tools/woodland/shrubs/forms.gd)의 여러 뿌리줄기와 낱장을 쓰고 `shrub.gdshader`와 `KEEP`·`GROW`를 맞춘다. [종별 그물과 물감](../../../../art/shared/shrubs/README.md)은 8종과 탄 떨기, 3변형 × 3거리, 잎·눈 차림(탄 떨기는 잎만)이다. `looks.json`은 종 → 계절 → 맵 예외 순이다. 수형 변경 시에만 별도 사본에서 그물과 측정표를 쓴다. 국수나무 예시는 `guksu`의 18개 그물과 측정표 6행을 확인한다.

```bash
forms=$(mktemp -d "$run/work/forms-XXXXXX")
cp -R "$project/." "$forms/"
XDG_DATA_HOME="$run/work/forms-data" "${GODOT:-godot}" --headless --path "$forms" \
  --script res://tools/woodland/shrubs/build.gd -- guksu 2>&1 | tee "$out/forms.log"
if grep 'ERROR:' "$out/forms.log"; then exit 1; fi
test "$(grep -c '^guksu ' "$out/forms.log")" -eq 6
(cd "$forms" && python3 -B "$shrubs")
```

검수한 그물·측정표·배치를 작업본에 옮긴 뒤 [공통 절차](../SKILL.md)의 변경 후 Launch로 새 사본을 준비한다. 아래 검사는 그 사본과 현재 장부가 일치할 때 실행한다.

```bash
python3 "$qa" drive "$run" tools/woodland/shrubs/plant.gd "$maps" --check
(cd "$project" && python3 -B "$shrubs")
```

7. **작은 나무와 접지를 전수 검사한다.** [검사 기준](../../../../tools/woodland/audit/small_trees.md)을 읽고 전후 각 판의 [격리 사본](../../saejae-integration-qa/SKILL.md#launch)에서 실행한다. 아래 검사는 GL 없이도 된다. [수집기](../../../../tools/woodland/audit/small_trees.gd)는 군락 이동과 비탈 보정을 거쳐 실제 심은 생목, 별도 고정목, K·L에서 선 채 탄 나무를 읽는다. 부러진 줄기·밑동·통나무·관목·풀은 이 검사로 판정하지 않는다.

```bash
trees=$(mktemp -d "$run/evidence/trees-XXXXXX")
echo "$trees"
python3 "$qa" drive "$run" tools/woodland/audit/small_trees.gd abcdefghijklmno "$trees/raw"
OPENBLAS_NUM_THREADS=1 python3 -B "$run/work/project/tools/woodland/audit/small_trees.py" \
  "$trees/raw" --maps abcdefghijklmno --fine --out "$trees/report"
```

[분석기](../../../../tools/woodland/audit/small_trees.py)의 종료값 2면 입력·누락부터 확인하고 1이면 `report/review.csv`의 `squeezed`·`buried`·`floating`·`bared`·`resurfaced`를 재현한다. 0이어도 `focus=1`인 작은 나무는 길·지물 주변에서 직접 본다. `floating`은 줄기 중심 한 점만 지면과 비교한다. `bared`는 세 거리 그물의 줄기 밑과 뿌리 끝을 [셰이더와 같은 식](../../../../tools/woodland/audit/rooting.py)으로 세워 2 cm 넘게 드러난 곳을 찾는다. `resurfaced`는 그렇게 세운 뿌리가 땅에 묻혔다가 더 먼 곳에서 3 cm 넘게 다시 나온 나무다. `again_lod`의 거리에서 `again_x,again_y,again_z`를 본다. `--fine`은 뿌리의 고리 사이를 49점으로 본다. 빼면 13점만 보는 빠른 검사라 짧게 묻힌 틈을 놓친다. 셰이더의 식을 고치면 `rooting.py`도 함께 고친다. 밑동의 모양과 이음새, 배경 산과 만나는 자리는 재지 않으므로 종료값과 별개로 [밑동 기준](#밑동을-화면에서-판정할-때)을 적용한다. `report/trees.csv`의 `x,y,z`가 실제 위치다. `seed_x,seed_z`는 모습 결정에 쓰므로 이동 전후 모델 대조에 사용한다. 이전 CSV를 `--baseline`으로 넘기면 새 경고만 실패하므로 최종 검사는 위처럼 `--fine`을 주고 기준표 없이 돌린다.

8. **지지면을 확인한다.** [밑동이 딛는 땅](../../../../art/shared/rooting.gd)은 지면 격자를 옮긴 높이 그림이고 줄기 재질마다 `dress`로 건다. 밑동이 격자보다 2 m 넘게 높으면 `stand`가 둘레 3 m의 격자점에 지형 충돌면의 높이를 대신 적는다. D 절벽 위 세 그루(`field.gd`의 `highland` 묶음)와 M 큰벽 위 한 그루가 해당한다. 그런 나무를 더할 때는 같은 점을 읽을 골짜기 나무가 둘레 9 m 안에 없는지 본다. [별도 소나무 장면](../../../../art/d/d_pine1.tscn)과 구분한다. `Missing root support`는 오류다. `floor=solid`와 `crest`는 격자로 수관 파묻힘을 판정할 수 없으므로 [실제 카메라](movement.md)에서 근·중·원경을 오가며 뿌리와 암반 접점을 확인한다.

### 새 나무와 기존 나무에 함께 쓰는 기준

수종이나 수형을 더하거나 고칠 때, 나무를 옮길 때마다 적용한다. 수종이나 수형마다 한계를 따로 두지 않는다.

- **수형.** 1단계의 원점·굵기·뿌리 규칙을 지킨다. 곁줄기는 부모 줄기 속이나 y −0.1 m 아래에서 시작한다. 가지의 벌어진 이음, 각진 꺾임, 떨어진 조각을 고치되 수종마다 다른 가지의 결은 남긴다. 수형 0~2는 [그물을 짓는 코드](../../../../tools/woodland/trees/README.md)에서 고친다. 모든 수형은 근경의 뿌리를 그 폴더의 `necks.py`로 줄기에 잇고, `check.py`에 걸리는 곳이 없어야 한다. 그물을 고치면 그 수형이 선 맵을 모두 7단계로 다시 잰다.
- **배치.** 군락 이동과 비탈 보정을 거친 최종 자리로 판정한다. 자리 후보는 13점으로 걸러도 되지만 고른 자리와 최종 배치는 `--fine`으로 판정한다. `resurfaced`가 나온 나무는 `art/shared/groves/<맵>.json`으로 자리만 옮긴다. 모델·크기·방향·`seed`는 그대로 남는다. `solid`가 적힌 나무는 충돌과 어긋나므로 그림만 옮기지 않는다. 한 그루를 통과시키려고 공통 그물, 셰이더, 경고 조건을 바꾸지 않는다.
- **세 거리.** 근·중·원경 가운데 하나라도 걸리면 반려한다. 뿌리의 수는 세 거리가 같다. 중경의 줄기나 뿌리를 고치면 원경 뿌리도 `far_roots.gd`로 다시 옮긴다.
- **실제 면.** `--fine`도 뿌리 겉에 그은 줄 위의 점만 본다. [실제 삼각면](../../../../tools/woodland/audit/small_trees.md#표본과-실제-삼각면)은 줄 사이에서 더 높이 나오거나 이어져 있을 수 있다. 최종 배치는 실제 GL과 삼각면으로 따로 재검수하고 [화면](#밑동을-화면에서-판정할-때)에서 확인한다.
- **탄 나무.** 선 채 탄 나무는 산 나무와 같은 그물과 밑동 식을 쓰므로 같은 조건으로 판정한다. [산불](../../../../art/shared/season/dusk/burn.gd)은 최종 자리를 보고 어느 나무가 탈지와 고사목을 더 세울 자리를 정한다. K·L에서 나무를 옮기면 탄 나무의 수와 자리도 달라질 수 있으므로 7단계와 [잔해 검사](../../../../docs/nature/charcheck.md)를 모두 다시 한다.

### 밑동을 화면에서 판정할 때

뿌리마다 도톰한 윗등이 땅 위로 드러나고, 끝은 뾰족하게 남지 않고 둥글게 흙으로 든다. 사용자가 고른 모양이다. 윗등까지 묻거나 갈래를 뭉개 밑동이 기둥처럼 보이면 반려한다.

1. **세 거리를 따로 본다.** 나무 그물은 플레이어 발밑에서 잰 거리로 바뀌므로 카메라만 당기면 원경 그물이 크게 찍힌다. [전환 거리](movement.md) 안팎에 플레이어를 세워 같은 나무를 근·중·원경으로 찍고, 다가가고 물러나며 뿌리가 나타나거나 사라지는 순간도 본다. 단계마다 밑동 모양이 달라 근경이 통과해도 중·원경은 따로 판정한다.
2. **지지면에 맞춰 시점을 잡는다.** `trees.csv`에서 `root_again`이 0보다 크거나 `root_bare`가 큰, 얕게 묻힌 나무부터 고른다. 비탈과 벼랑 턱은 높은 쪽에서 줄기에 가리므로 걸어서 닿는 낮은 쪽이나 건너편, 양옆에서 본다. 고정 지물과 D 절벽 위는 8단계의 암반 접점을 본다. 맵 경계에서 밑동이나 뿌리가 지면 격자를 벗어나면 `ground.height` 값 대신 화면에 보이는 배경 산(`Sky/Distance`)에 닿는지 본다. K·L에서 선 채 탄 나무는 `burnt=1`인 행에서 고른다.
3. **같은 조건으로 재검수한다.** 어느 거리에서든 밑동 둘레나 뿌리 끝이 지지면에서 떠 보이면 반려한다. 원경에서 뿌리가 사라져 밑동이 곧게 잘린 듯 보이면 실제 틈이 없어도 반려한다. 고친 뒤에는 같은 발 위치와 방향의 [게임 카메라](../../saejae-integration-qa/features/camera.md)로 세 거리를 다시 찍어 전후를 대조하고 7단계도 다시 실행한다.

### 기도굴 앞 소나무를 고칠 때

1. [게임 카메라 촬영표](../../saejae-integration-qa/features/camera.md)의 `d-grotto`로 서낭돌과 입구를 함께 본 뒤 `d-grove`와 `d-near`에서 줄기를 한 그루씩 구분한다. 기단에 가려 키가 작아 보이는지, 뒤의 줄기와 합쳐져 수관이 눌려 보이는지 살핀다. `review.csv`에 없는 이웃까지 `trees.csv`에서 찾는다.
2. 실제 좌표로 대상을 찾고 `seed_x,seed_z`와 [군락 이동표](../../../../art/shared/groves/d.json)를 대조한다. `height`와 `min_width,max_width`는 근경 그물의 높이와 16방향 투영 폭이다. `ratio`는 가로 배율을 세로 배율로 나눈 값이다. 비율이 1이어도 가지가 겹쳐 보일 수 있다.
3. 같은 자리에서 균일 배율·방향·가지 굽힘을 먼저 비교한다. D의 [식재 장부](../../../../art/d/site/ledger.json) 위에 [수형표](../../../../art/d/site/silhouettes.json)가 수형 번호와 방향을 덮어쓰고 `style`로 굽힘을 정한다. [비탈 보정표](../../../../art/d/clearance.json)의 이전 회전도 확인한다. [Ledger.remove](../../../../tools/woodland/placement/infill/ledger.py)로 일반목을 빼면 해당 수형표의 행은 별도로 정리한다.
4. [실제 배치 수집기](../../../../tools/woodland/placement/runtime/survey.gd)에 `d`, `d.bin` 경로, `contact.res` 경로를 순서대로 준다. `--contact`만 쓰면 D의 물 흐름과 음영 재생성 자료가 빠진다. [음영 생성기](../../../../tools/woodland/placement/runtime/bake.py)로 전후 후보를 대조하고 `contact.res`의 밉맵과 `site/wash.res`의 수관·뿌리 음영(B·A)을 확인한다. 식재만 고쳤다면 물 흐름(R·G)은 같아야 한다. [충돌 검사](../../../../tools/woodland/placement/solver/solve.cpp)와 7단계를 다시 실행하고 세 구도에서 빈 자리에 옛 그림자가 남지 않았는지 본다.

너럭여울에서는 왼쪽 소나무의 위치와 수형 번호를 유지하면서 높이 4.69→6.09 m, 최대 폭 7.19→5.72 m로 조정했다. 뒤에서 겹친 4.99 m 나무만 빼고 6.24 m 나무는 유지했다. 이 수치는 해당 구도의 비교 기록이다. 다른 자리에서는 주변 나무와 지물의 크기, 접근할 때 보이는 틈을 기준으로 판단한다.

## Gotchas

- 작은 나무라는 이유만으로 일괄 삭제하지 않는다. [비탈 보정](../../../../art/shared/clearance.gd)의 `YOUNG_STANDS`와 [군락 이동](../../../../art/shared/grove_layout.gd)의 `pose`를 거친 최종 자세부터 살핀다. 성목을 줄여 관목을 채우지 않는다. 식재를 바꾸면 5단계의 접지·음영과 [전후 식생 조사](movement.md)로 주변 공백과 가림도 확인한다.

- J~O의 `CHECKED`가 나와도 `<맵>/shared-sight.txt`를 연다. [공간 검사기](../../../../tools/woodland/j_o/sight.cpp)는 `CROSS`만 `crossed`에 합산한다. `NEAR`는 카메라 근접 후보, `PINE`은 맵이 지정한 소나무라서 별도로 적는다. 각 행은 물체와 검사 종류의 조합이고 `at`는 검사선이 닿은 점이다. 걸어갈 발 위치로 그대로 쓰지 않는다. 예를 들어 K의 [고정 소나무](../../../../maps/k_data.gd) `k_pine2`는 `(-27, -213)` 쪽 마당의 몸통 여유와 `(100.5, 38.5)` 쪽 길의 카메라를 [직접 이동해 확인](movement.md)한다. 표식이 있으면 명령이 끝난 뒤에도 해당 행과 화면을 인계한다.

- 새 맵은 `siting.json`과 `clearance.json`의 `trees, stones`, `art/shared/edge/<맵>.json`과 `groves/<맵>.json`까지 먼저 만든다. 이식이 없으면 `groves`는 `[]`로 두고 `edge`는 `herbs`와 빈 `young`을 둔다. `dense.py`는 `adults.json`과 기존 돌 장부가 있어야 한다. 새 ID를 넣을 때는 작은 나무 수집기의 허용 맵, 분석기의 `MAPS`, 7단계의 두 명령과 통합 QA 대상까지 함께 갱신한다.
- 관목 생성기 자체가 먼저 맵을 연다. 첫 생성용 사본에만 `plant/<맵>.json`의 `rows`를 빈 배열로 준비하고 실제 생성 후 0그루면 반려한다. `looks.json.maps`와 `spots.json` 후보, `plant.gd`의 `_understory` 안 `stage_of` 표와 `TASTE`·`FAVOUR`까지 맞춘다. `--check`를 빼면 `plant/<맵>.json`과 `counts.json`을 다시 쓰므로 생성은 별도 사본에서만 한다. 몇 그루만 걸리면 해당 행만 고치고 다시 검사한다.
- `refit`은 기존 위반을 자동으로 없애지 않는다. 충돌 검사로 정자 지붕·관문과 잎의 실제 접촉을 다 잡을 수 없다. [움직이며 확인](movement.md)하고 닿는 후보만 옮긴다. 예전 수량에 맞추려 승인된 숲 전체를 다시 뽑지 않는다.
