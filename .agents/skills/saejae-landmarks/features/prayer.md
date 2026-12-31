# 작은 성황당에서 기도굴 앞 서낭돌까지

## Sub-features

- A~O에서 성황당은 원래 `stone` 자리 20곳, 기도굴은 `*_cave`마다 1곳이다. 줍는 곳은 성황당, 쌓는 곳은 기도굴 앞 `plinth`, 기도와 저장은 `prayer`다. 세 위치와 진행 기록을 각각 유지한다.
- [원형·가공 기록](../../../../grotto/README.md)에 Higgsfield 작업 ID와 전용 명령이 있다. 재가공은 원본 해시를 확인하고 NumPy, SciPy, fast-simplification 0.2.0으로 수행한다. [사당](../../../../tools/seonghwang/build.py), [지붕](../../../../tools/seonghwang/shrine_roof.py), [서낭돌](../../../../tools/seonghwang/cairn.py), [굴](../../../../tools/grotto/build.py), [석등](../../../../tools/seokdeung/build.py)의 가공기는 서로 다르다.
- 사당의 [가공 코드](../../../../tools/seonghwang/build.py)는 원형의 +X 입구를 +Z로 돌리고 네 다리만 연장한다. 목재는 단순화 후 가려지는 정도에 따라 안쪽과 인방 밑에 먹을 올린다. 기둥과 마루의 결 방향을 나누고 높이 1.49 m를 가로지르는 면은 교차점에서 잘라 UV·음영·법선을 보존한다. 그 위에 공용 안료의 기와를 얹는다. 잘린 틈이나 기와색 번짐을 셰이더로 숨기지 않는다.

## How to get to it (user POV)

A에서 `a_stone1` 사당이 보이는 길로 들어간다. 멀리서는 사당만 보여도 되지만 가까이에서 돌을 찾고 E로 집을 수 있어야 한다. 돌아보면 초와 빈 선반이 남는다. 달리기·점프에는 손에, 등반할 때는 허리에 찬다. 지상에서 E로 내려놓는다. 내려놓기·다시 들기·맵 이동 뒤에도 사당이 따라오지 않아야 한다. 기도굴 안팎을 걷고 기도한 뒤 저장을 이어 한다. 굴 앞 서낭돌에 쌓고 다시 이어서 이전 단계의 돌과 새 돌이 정확히 남는지 본다.

## Driving it with Godot

원형을 다시 가공할 경우에만 아래 명령을 사용한다. `originals`는 기록과 해시가 일치하는 무채색 원본을 둔 프로젝트 밖의 폴더다. 기존 파일을 덮어쓰지 않고 별도 후보를 만든다. 채택한 파일을 게임에 반영한 뒤 새로 Launch한다.

```bash
: "${originals:?확인된 원본 폴더의 절대 경로를 originals에 먼저 지정한다}"
mkdir -p "$run/sculpts"
python3 -B tools/grotto/build.py "$originals/cave.glb" "$run/sculpts/cave.glb"
python3 -B tools/seonghwang/build.py "$originals/shrine.glb" "$run/sculpts/shrine.glb"
python3 -B tools/seonghwang/cairn.py "$originals/cairn.glb" "$run/sculpts/cairn.glb"
python3 -B tools/seokdeung/build.py "$originals/lantern.glb" "$run/sculpts"
```

1. [성황당](../../../../seonghwang/shrines.gd)은 `Pieces/ground/Skin/Shrines/<stone id>`에 선다. +Z가 문이다. 네 주초를 지면에 맞추고 길과 `beats`의 `see` 양쪽에서 기둥에 가리면 `DOORS`의 방위를 조정한다. I `i_stone1`은 −55°, L `l_stone1`·`l_stone2`는 30°·60°다. `summits.json`의 L·O는 `stone1`만 찍으므로 두 번째 사당은 `l_b13`·`o_b17`의 시점과 근접 촬영을 추가한다. 새 돌상과 장식물은 두지 않는다.
2. [돌 외형](../../../../seonghwang/stone.gd)의 `on_state`는 `state == "rest" and prop.journey.stone(prop.id).is_empty()`일 때만 선반 0.878 m와 반사광을 쓴다. [서낭돌](../../../../seonghwang/plinth.gd)은 `cairn` 재질의 고정 삼단 화강암을 지형에 2 cm 이상 묻고 `Stones/Wish1~4`를 스테이지 누적 수만큼 보인다. 잔돌로 둘러싸지 않는다.
3. [공용 굴](../../../../grotto/cave.tscn)은 입구 −Z, 뒷산 +Z다. [충돌 조각](../../../../pieces/a/a_cave.tscn)이 쓰는 [접합 암반](../../../../grotto/bank.gd)의 `SITES·RIDGES`를 실제 지면에 맞춘다. 입구에서 서낭돌로 걷는 줄은 `LANE` 0.6 m 비운다. 능선과 바위의 위치는 여기서 한 번 정한다. 충돌은 재질 없는 [원형 네 종](../../../../grotto/bank_rocks.tres), 외형은 [산비탈 그림](../../../../grotto/mountainside.gd)의 `STONES`를 같은 순서로 읽는다. 재질·법선·먹선 변경은 그림에 한정한다. D의 너덜바위와 판암을 바꾸면 다른 14개 맵의 기도굴도 다시 확인한다.
4. [돌바닥](../../../../grotto/skin.gd)의 `_floor`가 지면 위 1.5 cm를 따르게 하고 나무뿌리·풀·관목을 근중경에서 모두 확인한다. A·D·G·H는 기도 지점이 바깥이라 바닥이 길어진다. `prayer`의 빈 외형은 기본 표시를 숨긴다. 널판과 풀밭으로 접합부를 덮지 않는다. [초와 반사광](fire.md)을 대조한다.

```bash
python3 "$qa" drive "$run" seonghwang/test_journey.gd 1
python3 "$qa" drive "$run" grotto/test_prayer.gd abc
python3 "$qa" replay "$run" tests/plans/stones-waterfall.json
python3 "$qa" capture "$run" tests/vistas15/sites.json ai
python3 "$qa" capture "$run" tests/vistas15/summits.json jlno
python3 -B tests/vistas15/eaves.py --negative
python3 "$qa" drive "$run" seonghwang/test_journey.gd 1 2 3 4 5
python3 "$qa" drive "$run" grotto/test_prayer.gd
```

접합부의 **충돌 원형까지 바꿀 때만** [원형 내보내기](../../../../tools/grotto/bake_bank.gd)를 사용한다. 새 후보를 실제 판정과 비교하고, 통로와 지형을 검토한 뒤 채택한다. 그림을 고칠 때 이 파일을 자동 갱신하지 않는다.

```bash
candidate=$(mktemp -d "$run/bank-XXXXXX")/bank_rocks.tres
python3 "$qa" drive "$run" tools/grotto/bake_bank.gd "$candidate" &&
cmp "$run/work/project/grotto/bank_rocks.tres" "$candidate"
```

`cmp`가 다르면 현재 판정과 후보의 차이를 확인한다. 후보를 반영했다면 새 사본에서 다섯 스테이지의 운반 검사를 다시 실행한다. 이때 [실제 충돌과 그림 비교](../../../../seonghwang/test_journey.gd)는 `Bank`의 충돌 삼각형과 월드 좌표로 옮긴 `Mountainside`의 면을 대조한다. 입구 장식의 개별 균열은 검사 대상이 아니다.

## Gotchas

- [1스테이지 입력 재생](../../../../tests/plans/stones-waterfall.json)의 끝에서 `c_plinth`가 4이고 소원돌 네 개가 `plinth`인지 확인한다. 고정된 삼단 기단은 쌓은 돌 수에서 제외한다. `stacked=0`일 때 `Wish1~4`는 전부 숨겨져야 한다. 저장은 스테이지별로 분리하고 소원돌을 보스 조건에 넣지 않는다.
- 지면에 놓은 돌과 원위치의 돌은 모두 `rest`다. [돌의 refresh](../../../../src/props/stone.gd)가 복귀 시 같은 상태라도 외형을 갱신하는지 확인한다. [운반 검사](../../../../seonghwang/test_journey.gd)는 각 스테이지에서 4개를 다 쌓고 빈손이 되는지 보며 저장을 건너뛴다. [기도 검사](../../../../grotto/test_prayer.gd)는 각 맵의 `stone1`만 집어 3개까지 쌓고 맵마다 저장을 두 번 다시 읽는다. 사당 앞과 굴 앞 마당에 각각 플레이어를 배치한다. 사당부터 굴까지 연속으로 걸었다는 근거로 쓰지 않는다. 서낭돌로 가는 구간의 벽 접촉 0틱, 맵별 공중 2틱 이내, 발 묻힘 10 cm 미만을 확인한다.
- 굴 옆면과 산 사이의 빛샘은 높은 능선과 뒤쪽에서 드러난다. 공용 원형 전체를 늘리기 전에 맵 방향과 접합 암반부터 고친다. 기도 판정·쌓는 판정이 가려지거나 새 보행 충돌이 추가되면 재검한다.
