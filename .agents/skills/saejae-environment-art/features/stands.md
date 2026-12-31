# 군락과 여백을 만드는 성목·돌·관목

## Sub-features

- [공통 숲](../../../../art/shared/season/grove.gd)의 `_reserve → _woodland → _outcrops`와 [D](../../../../art/d/field.gd)의 `paths`를 구분한다. 공통은 `art/<맵>/siting.json`의 `version=2`, `map`, `trees`, `stones`를 읽고 D는 `art/d/site/ledger.json`을 쓴다.
- 모델 종류·수형, 거리별 파일, 심은 수, 실제 화면에 선 수를 따로 센다. K·L에서 탄 나무로 바뀐 수와 건물 자리를 양보한 수를 누락으로 세지 않는다.

## How to get to it (user POV)

G에서 물가와 안쪽 숲을 차례로 걷고 J의 억새벌, O 정상에서 뒤돈다. 낮고 완만한 곳의 느티나무, 물가 버드나무, 골의 서어나무, 마른 비탈의 솔과 참나무가 땅에 맞는지 본다. 나무가 도로처럼 줄 서거나 군락 사이 시선이 닫히는 곳, 똑같은 갈림줄기가 나란한 곳을 좌표로 적는다. 전투터·여우 단서·관문·정자 쪽도 돌아본다.

## Driving it with Godot

1. **모델을 먼저 정한다.** `art/shared/plants/zelkova_0_2.res`의 가운데 숫자는 거리 0~2, 끝은 수형이다. 같은 수형의 뿌리·큰 갈림·수관 중심과 재질 슬롯을 맞추고 멀어지며 잔가지만 줄인다. 자작은 `art/d/birch/`를 읽는다. 새 수종은 같은 이름 규칙의 세 단계와 줄기·수관 재질을 준비하고 `_mesh`, `_tree_models`, 계절 교체, 배치 후보 및 조사기의 분류를 함께 연결한다. 뻗은 뿌리가 있으면 근·중경의 끝점을 재서 `root_fit.gd`의 `ROOT_ENDS`에 수종·수형별로 등록한다. 등록되지 않은 키는 접지 보정을 건너뛴다. 기존 성목·돌은 배포된 그물을 재사용한다. 식재 도구로 원형이 생성되지는 않는다.
2. **바위는 역할을 가른다.** 장식은 `art/d/stone/`의 `gravel, shard, slab, talus, bedrock` 각 3형이다. `slab_2.res`의 2는 변형이다. 새 돌은 같은 원점·접지 깊이·재질로 만들고 분류를 늘릴 때 `STONE`, D, 조사기와 `footing.gd`까지 맞춘다. `_outcrops`는 경사 법선에 맞추고 크기 × 0.069 m만큼 낮춘다. 겨울 `berry`는 같은 묶음의 식생이다. 충돌·등반이 필요한 암반은 지형의 원래 조각을 보존한다.
3. **빈 곳부터 예약한다.** [siting.gd](../../../../art/shared/siting.gd)의 `allow`와 `tree_scale`은 실제 세 단계 최대 반경·높이를 [Land.bars](../../../../src/geo/land.gd)에 묻는다. 통과한 배율을 쓴다. 80%까지 줄여도 안 맞으면 자리를 바꾼다. 여름은 같은 수종·수형의 9 m 이내 반복도 피한다. 고정 소나무는 임의 삭제하지 않는다. `grove_layout.gd`의 최종 위치, `clearance.gd`, `root_fit.gd`, `footprint.gd`와 바람에 흔들리는 실제 수관까지 확인한다.
4. **범위에 맞게 다시 굽는다.** 아래는 서로 다른 예다. 수정 전 HEAD가 마지막으로 맞춘 판일 때만 원본 추출과 refit 명령을 쓴다. 지형 일부만 바뀐 A~C·F~I는 [refit](../../../../tools/woodland/placement/refit/README.md)으로 새 위반만 고친다. D·E와 전면 재설계에는 [A~F 이식 절차](../../../../tools/woodland/placement/README.md), 여름 첫 배치는 [summer](../../../../tools/woodland/summer/README.md), J~O는 [dense](../../../../tools/woodland/j_o/README.md)를 따른다.

```bash
mkdir "$run/work/original" && git archive HEAD -- project.godot main.tscn maps src fonts art pieces \
  grotto gwan hongye jeongja seokdeung seonghwang | tar -x -C "$run/work/original"
python3 -B tools/woodland/placement/refit/refit.py --before "$run/work/original" --game . --out "$run/refit" f
python3 -B tools/woodland/summer/bake.py --out "$run/summer" g
python3 -B tools/woodland/j_o/build.py --out "$run/autumn-check" --check k
python3 -B tools/woodland/j_o/dense.py --out "$run/autumn-trial" k
```

5. **후보를 대조한다.** `refit/f/report.json`에 이동·제거·보류 이유가 남는지 보고 충돌 검사 마지막에 `COUNT` 외 위반이 남으면 반려한다. 공통 맵은 검수한 사본의 `siting.json`, `clearance.json`, `contact.res`, `wash.res`, `art/shared/{edge,groves}/<맵>.json`을 한 벌로 반영한다. D의 `site/wash.res`는 물 흐름 채널도 지킨다. 옛 나무 그림자가 빈 자리에 남으면 최종 변환으로 접지와 수관 음영을 다시 굽는다.
6. **관목은 따로 만든다.** [forms.gd](../../../../tools/woodland/shrubs/forms.gd)의 여러 뿌리줄기와 낱장을 쓰고 `shrub.gdshader`와 `KEEP`·`GROW`를 맞춘다. [종별 그물과 물감](../../../../art/shared/shrubs/README.md)은 8종과 탄 떨기, 3변형 × 3거리, 잎·눈 차림(탄 떨기는 잎만)이다. `looks.json`은 종 → 계절 → 맵 예외 순이다. 아래 첫 줄은 **수형 변경 시에만 제작 사본에서** 그물과 측정표를 쓴다. 색만 바꾸면 생략한다.

```bash
godot --headless --path . --script tools/woodland/shrubs/build.gd -- guksu
```

수형을 새로 만들었다면 해당 변경을 넣은 작업본에서 [공통 절차](../SKILL.md)의 변경 후 Launch로 새 사본을 준비한다. 아래 검사는 그 사본과 현재 장부가 일치할 때 실행한다.

```bash
python3 "$qa" drive "$run" tools/woodland/shrubs/plant.gd "$maps" --check
python3 -B .agents/skills/saejae-level-review/scripts/shrub_assets.py
```

## Gotchas

- `plant.gd`에서 `--check`를 빼면 장부를 다시 쓴다. 몇 그루만 걸리면 `plant/<맵>.json`에서 해당 행만 고치고 다시 검사한다. 새 맵은 `spots.json`의 후보와 `TASTE`, `FAVOUR`를 지형·철에 맞춘다. `edge/*.json`의 `young`은 비워 둔다.
- `refit`은 기존 위반을 자동으로 없애지 않는다. 충돌 검사로 정자 지붕·관문과 잎의 실제 접촉을 다 잡을 수 없다. [움직이며 확인](movement.md)하고 닿는 후보만 옮긴다. 예전 수량에 맞추려 승인된 숲 전체를 다시 뽑지 않는다.
