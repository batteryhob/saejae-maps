# 기도굴과 소원성취돌

적용 범위는 A~O다. 산길 옆 작은 성황당에서 소원성취돌을 찾는다. 기도굴 앞 서낭돌에는 그 스테이지에서 쌓은 돌이 보인다. 관문 길의 석등은 [관문](../gwan/README.md)에서 관리한다.

## 자리와 시야

기도굴 중심과 기도 지점, 소원성취돌의 좌표는 유지한다. J와 N은 굴 뒷면이 산을 향하도록 방향을 맞췄다. 성황당은 같은 외형을 쓰며 [사당 배치](../seonghwang/shrines.gd)에서 길과 지형을 읽는다. 접근하는 방향과 돌이 처음 보이는 방향이 다르면 두 방향 모두 검수한다. 사당 앞에 새 돌상, 받침, 장식물은 놓지 않는다. 돌은 원래 마루에 있어야 한다. I의 첫 사당은 기둥이 시야의 가운데 오지 않도록 문을 돌렸다.

## 지도와 충돌

- A~O는 같은 [기도굴 장면](cave.tscn)과 `cave.glb`를 사용한다. 입구 원형과 실내는 공유하고, 산비탈과 맞물리는 외부 암반과 앞마당만 맵에 맞춘다.
- 지도의 `*_cave` 위치와 각도가 기준이다. `pieces/<맵>/<맵>_cave.tscn`은 해당 지도의 데이터로 원래 굴 판정을 만들고, [bank.gd](bank.gd)에서 뒤와 양옆을 잇는 암반을 추가한다. 뒤쪽 능선의 격자와 바위를 놓을 자리는 여기서 한 번만 계산한다. 입구 조각의 잔돌과 균열에는 원래의 단순한 굴 판정을 유지한다.
- [판정 원형](bank_rocks.tres)은 재질을 제거한 너덜바위와 판암 네 종류다. 각 표면의 폭·높이·깊이는 1이고 밑면 중심이 원점이다. [표현 코드](mountainside.gd)가 같은 순서로 장식 바위를 읽어 법선과 색을 정한다. `art/d/stone`의 바위를 고쳐도 충돌은 바뀌지 않는다. 실루엣을 바꾸면 입구의 여유와 화면상 발 위치를 다시 확인한다. 판정 원형을 바꾸면 15맵에서 [물리 도형과 주행](../docs/vistas15/playthrough.md)을 대조한다.
- 굴 중심을 기준으로 입구는 −Z, 뒷산은 +Z다. 산과 만나는 가장자리에서는 실제 지면 높이와 법선을 따라 암반을 부드럽게 잇는다. 맵 고도가 바뀌면 `SITES`의 뒷산 X·Z, 좌우 폭과 `RIDGES`의 높이·좌우 경사를 다시 확인한다. 안쪽이 막히지 않는지, 높은 곳에서 옆면과 뒷산 사이가 뜨지 않는지 확인한다. 굴 입구에서 서낭돌로 걷는 줄은 앞줄 바위가 0.6m(`LANE`) 비켜선다.
- [skin.gd](skin.gd)는 실제 지면 위 1.5cm에 돌바닥을 놓고 가장자리의 붓결을 따라 본래 흙과 눈을 드러낸다. 기도 위치는 빈 외형 장면으로 두어 기본 표시물이 튀어나오지 않게 한다. A·D·G·H는 기도 판정이 야외라 그 자리까지 바닥이 길어진다. 나무 위치를 확정한 뒤 암반과 겹친 뿌리를 제외하고, 돌바닥 높이의 풀과 관목을 근경과 중경 양쪽에서 제거한다.
- [성황당](../seonghwang/shrines.gd)은 20개 원위치에 남고, 운반 중에는 사당이 따라오지 않는다. 지면에서 선반으로 돌려보낼 때는 두 상태 모두 `rest`라 별도로 외형도 갱신한다.
- 굴, 사당, 서낭돌의 발치에는 [그 맵의 풀 몇 포기](../art/shared/season/fringe.gd)를 세운다. 문 앞, 돌을 쌓는 쪽, 입구는 비운다. 맵의 배치표에는 적지 않는다. 눈이 남은 A~C에서는 기와와 돌에 [그 골의 추위만큼 잔설](../art/shared/season/built.gd)을 얹는다.
- 사당의 네 기둥은 덤벙주초로 받치고, 서낭돌은 아랫돌 밑면을 지형에 맞춰 2cm 이상 묻는다. 둘 다 그림이며 판정은 전과 같다.
- [서낭돌](../seonghwang/plinth.gd)은 그 스테이지에서 쌓은 수를 0~4개로 보여준다. 사당과 [석등](../seokdeung/avenue.gd)은 별도 보행 충돌을 만들지 않는다. 관문을 여는 조건과 기도·저장 위치는 기존 맵을 따른다.

기도굴은 음영을 계산한 뒤 입구 위에 앞뒤로 겹친 두 면을 걷어 낸다. [홍예다리와 공유하는 가공기](../tools/hongye/fit.py)가 임시 파일에서 모서리 연결, 법선, 좌표, 붓결과 화강암 안료를 검증한 뒤에만 파일을 교체한다.

판정까지 바꾸는 작업에서만 [원형 내보내기](../tools/grotto/bake_bank.gd)를 사용한다. 임포트를 마친 게임 사본을 `$game`으로 두고 저장소 루트에서 실행한다.

```bash
candidate="$(mktemp -d)/bank_rocks.tres"
godot --headless --path "$game" --script "$PWD/tools/grotto/bake_bank.gd" -- "$candidate"
diff -q grotto/bank_rocks.tres "$candidate"
```

결과가 다르면 변경한 모양과 순서를 확인한다. 의도한 판정 변경을 채택할 때만 원형을 교체하고 [굴 입구와 이동 검사](../docs/vistas15/verify.md)를 다시 실행한다.

## 성황당·기도굴·석등의 촛불

[촛대](candles.gd) 하나가 촛농, 심지와 [불꽃](flame.gdshader)을 만든다. 좌표는 각 건물의 로컬 미터 단위다. 불꽃은 심지에 고정하고 끝만 흔들며, 벽 뒤에서는 깊이 검사로 가린다.

| 장소 | 초 위치 | 빛이 닿는 곳 |
|---|---|---|
| 성황당 20곳 | 높이 0.878m인 선반의 좌우에 한 자루씩 | 내벽, 선반, 소원돌, 정면(+Z)의 땅 |
| 기도굴 15곳 | 안쪽 받침돌에 높이가 다른 세 자루 | 받침돌과 벽, 입구(−Z)를 지나는 돌바닥과 바깥 마당 |
| 문루 마루 4곳 | 높이가 다른 초 세 자루를 현판 아래 난간 안쪽에 모음 | 마루와 난간, 현판 하단 |
| 관문 석등 24기 | 높이 1.638m인 불집 중앙에 낮은 한 자루 | 창의 안쪽 턱과 여섯 창 방향의 땅 |
| 홍예다리 석등 12기 | 관문과 같은 초 한 자루 | 창의 안쪽 턱과 여섯 창 방향의 땅 |

[건물 채색](../jeongja/pavilion.gdshader)은 계절 명암을 계산한 뒤 해당 부재 안쪽에만 촛불 색을 더한다. [바닥빛](spill.gdshader)은 실제 지면을 따라 2.7cm 위에 놓고 돌바닥 다음에 그린다. [반사광](reflect.gdshader)은 실제 심지 좌표로 계산한다. 소원돌을 들거나 땅에 내려놓으면 돌에서만 반사광이 사라지고, 원위치로 돌아오면 다시 붙는다.

기존 A~C의 기도굴 광원 한 개는 인물 조명용으로 유지한다. FirstLight가 모닥불과 함께 처리하는 광원은 맵당 최대 네 개다. 공통 초는 추가 광원이나 충돌을 만들지 않으며 동적 그림자는 생기지 않는다.

## 불 켜고 끄기

지역과 날씨에 관계없이 맵에 들어올 때 촛불을 모두 켠다. 15개 맵의 촛불은 성황당 40자루, 기도굴 45자루, 관문 석등 24자루, 홍예다리 석등 12자루, 문루 마루 12자루로 총 133자루다.

맵의 `playable` 이후 `fire_sources` 그룹에서 불 한 곳씩 제어한다. 모닥불은 [지면 외형의 환경 지물](../art/shared/campfire/README.md), 나머지는 건물별 `Candles` 노드다. 문루의 초는 `Props/BOSS/Skin/Tower/Candles`에서 세 자루씩 제어한다. 한 사당이나 한 굴의 초는 함께 켜지고, 석등은 한 기씩 제어한다. `is_lit()`은 카메라 거리와 무관하게 현재 점등 상태를 반환한다.

```gdscript
# A맵의 모닥불 하나를 끄고 다리 첫 석등만 껐다가 다시 켠다.
var camp := level.get_node("Pieces/ground/Skin/Camp")
camp.set_lit(false)
var lamp := level.piece("a_l1").get_node("Skin/Seokdeung/End1/Candles")
lamp.set_lit(false)
lamp.set_lit(true)

# 이 맵에 속한 불만 일괄 소등한다.
for source in level.get_tree().get_nodes_in_group(&"fire_sources"):
    if level.is_ancestor_of(source):
        source.set_lit(false)
```

| 한 곳을 선택하는 예 | 시작 상태 |
|---|---|
| `Pieces/ground/Skin/Camp` (A는 `Camp2`도 있음) | 14곳 중 I 꺼짐, 나머지 13곳 켜짐. K·L은 없음 |
| `level.piece("a_cave").get_node("Skin/Candles")` | 켜짐 |
| `level.get_node("Pieces/ground/Skin/Shrines/a_stone1/Candles")` | 켜짐 |
| `level.get_node("Props/BOSS/Skin/Seokdeung/Left1/Candles")` (F·I·L·O) | 켜짐 |
| `level.piece("a_l1").get_node("Skin/Seokdeung/End1/Candles")` | 켜짐 |

수동 설정은 현재 맵이 열려 있는 동안 유지한다. 다시 열면 위의 시작 상태로 돌아간다. 자동 재점화는 없다. 전체 제어 지점 89곳 중 촛불 75곳과 모닥불 13곳이 켜진다. 폭우가 내리는 용추물목의 모닥불 한 곳만 꺼져 있다.

소등하면 불꽃, 바닥빛, 벽과 돌의 반사광, 인물에 닿는 조명이 함께 꺼진다. 장작과 재, 초와 받침돌은 남는다. 야간 지면 셰이더는 다음 `_process`에서 광원 상태를 읽는다.

점등 검사에는 격리된 사용자 폴더를 쓴다. 첫 명령은 기본으로 A와 F의 동작을 검사한다. 끝에 `-- abcdefghijklmno`를 붙이면 15개 맵을 확인한다.

```sh
HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/fire_sources.gd
HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/campfire.gd
```

## 기도굴 앞 서낭돌

A~O에서 [세 겹의 화강암](../seonghwang/cairn.glb)은 고정된 기단이다. [가공 도구](../tools/seonghwang/cairn.py)는 원본의 이음매를 유지하고 가운데 돌을 비껴 놓는다. 전체 폭은 1.48m, 깊이는 1.23m다. 윗돌 가운데는 높이 0.62m로 다듬는다. 플레이어가 가져오는 네 돌은 별도 노드인 `Stones/Wish1`부터 `Wish4`까지 쓰고 기존 순서와 회전을 유지한다.

정자의 화강암 재질에서 `cairn`을 켜면 아랫돌 턱에 이끼가 들고, 윗돌에는 청회색 옆면과 옅은 석영 맥이 보인다. 기단 발치에는 계절에 맞는 풀과 흙자국만 둔다. 접지나 높이를 바꿀 때는 `test_prayer.gd`로 밑면과 저장 복원을, `test_journey.gd`로 기단 채색·먹선과 첫 돌 접점, 맵 이동 뒤 누적 개수를 확인한다.

## 성황당 맞배지붕

[가공 도구](../tools/seonghwang/build.py)는 원본의 기둥과 마루를 보존하고 높이 1.49m에서 상부를 자른다. [지붕](../tools/seonghwang/shrine_roof.py)은 원형의 처마 곡선을 따라 암키와·수키와·막새와 서까래를 따로 만든다. 관문과 막새 단면을 공유하고 정자의 안료와 큰 부재의 먹선 기준을 따른다. 처마를 높이 하나로 나눠 채색하면 서까래 단면이 기와색에 잘린다.

`test_journey.gd`는 배치된 사당마다 부재의 안료와 앞뒤 서까래 단면 20개의 중심·상하좌우를 검사한다. 외형을 바꾸면 F 두 번째 성황당의 낮은 정면, 박공 옆면과 위쪽에서 기와와 이음매를 확인한다. F의 높은 길과 I의 비스듬한 진입로에서 돌이 보이는 범위도 기존 화면과 대조한다.

F와 I의 같은 카메라에서 소원돌만 보이고 숨긴 1280×720 두 장을 비교했다. RGB 중 한 채널이라도 10을 넘게 달라진 픽셀 수는 아래와 같다. 처마를 교체한 뒤 네 지점 모두 돌이 보이는 픽셀의 위치도 같았다.

| 지점 | 교체 전 | 교체 후 |
|---|---:|---:|
| F b7 · 첫 사당 | 33 | 33 |
| F b11 · 둘째 사당 위 벼랑 | 0 | 0 |
| I b8 · 첫 사당 | 68 | 68 |
| I f21 · 둘째 사당 접근길 | 79 | 79 |

F b11은 돌보다 약 44m 높은 카메라에서 사당 지붕이 보인다. 이 자리에서 돌 자체의 노출을 확인할 수는 없다. 둘째 사당의 돌은 길로 내려와 정면에서도 확인한다.

## 재생성과 검사

이미 가공한 GLB가 저장소에 들어 있다. 아래 무채색 원본은 재가공할 때만 필요하다. 정자의 목재·기와·화강암 안료와 먹선 설정을 공유한다.

| Higgsfield 원본 | 작업 ID | 가공 후 삼각형 수 |
| --- | --- | ---: |
| cave.glb | `07fc455a-0322-416f-87e2-0873c48d57a7` | 45,998 |
| shrine.glb | `ed1551a8-9f15-4b1b-a906-cb04db096ef0` | 20,868 |
| cairn.glb | `a270f412-f180-468b-b0f0-e6c9677055b9` | 16,000 |
| lantern.glb | `874ba415-e570-475b-8eb6-e3bad5151eba` | 22,000 |

Python에 numpy, scipy, fast-simplification 0.2.0이 필요하다. 각 도구는 가공 전에 원본 해시를 확인한다.

```sh
python tools/grotto/build.py originals/cave.glb grotto/cave.glb
python tools/seonghwang/build.py originals/shrine.glb seonghwang/shrine.glb
python tools/seonghwang/cairn.py originals/cairn.glb seonghwang/cairn.glb
python tools/seokdeung/build.py originals/lantern.glb seokdeung
```

저장소 루트에서 Godot 4.7.2로 실행한다. `test_journey.gd` 명령 끝에 `-- 1`을 붙이면 1스테이지만 확인할 수 있다.

```sh
godot --headless --import
godot --headless --script res://grotto/test_candles.gd
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://seonghwang/test_journey.gd
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://grotto/test_prayer.gd
```

`test_candles.gd`는 실제 모델에 초를 얹어 촛농 둘레의 접점 144곳과 심지 위치, 석등 윗돌 틈을 검사한다. `test_journey.gd`는 각 맵의 암반 연결, 통로 높이, 공통 굴 원본, 기도 자리의 돌바닥과 접근 안내, 식생 필터, 돌 들기·내려놓기·복귀, 맵 사이 운반, 서낭돌 누적, 석등 배치, 세 시설의 촛불과 바닥빛, 소원돌의 반사광 전환을 확인한다. 물건 앞까지는 테스트가 플레이어를 이동시킨다. 기도 저장은 `test_prayer.gd`가 맡는다. 사당에서 돌을 들고 굴까지 이동 입력으로 걸어가 저장하고, 이어 한 자리에서 걸어 나와 돌을 쌓은 뒤 다시 저장해 이어 한다. 서낭돌로 걷는 동안 바위에 한 틱도 쓸리지 않아야 한다. 끝에 `-- abc`를 붙이면 그 맵들만 돈다. 홍예다리와 밑길은 [별도로 검사한다](../hongye/README.md).
