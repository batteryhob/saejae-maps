# 촛불·석등·모닥불의 점등과 붓결

## Sub-features

[점등 규약](../../../../grotto/README.md)에 따라 `playable` 뒤 `fire_sources` 그룹의 `set_lit(on)`과 `is_lit()`을 쓴다. A~O의 제어 지점은 합계 89곳이다. 초 개수나 한 장면의 개수와 구분한다.

|종류|개수와 시작 상태|맵 루트 `level` 기준 제어 예|
|---|---|---|
|성황당|20곳 켜짐, 선반 좌우 두 초가 함께 작동|`level.get_node("Pieces/ground/Skin/Shrines/a_stone1/Candles")`|
|기도굴|15곳 켜짐, 안쪽 받침돌 세 초가 함께 작동|`level.piece("a_cave").get_node("Skin/Candles")`|
|문루 마루|F·I·L·O 네 곳, 세 자루씩 함께 켜짐|`level.get_node("Props/BOSS/Skin/Tower/Candles")`|
|관문 석등|F·I·L·O 합계 24기 켜짐|`level.get_node("Props/BOSS/Skin/Seokdeung/Left1/Candles")`|
|다리 석등|A·B·F 합계 12기 켜짐|`level.piece("a_l1").get_node("Skin/Seokdeung/End1/Candles")`|
|모닥불|A 두 곳, B~J와 M~O 각 한 곳. I만 꺼짐|`level.get_node("Pieces/ground/Skin/Camp")`, A의 두 번째는 `Camp2`|

## How to get to it (user POV)

어두운 A에서 촛불을 둔 성황당과 기도굴을 향해 걷고 닫힌 벽 뒤로 돌아간다. 열려 있는 쪽으로만 빛이 새고 뒤에서 불꽃이 비치지 않아야 한다. F에서 다리와 관문 석등이 모두 켜지는지 확인한다. 폭우가 내리는 I에서도 성황당과 기도굴, 관문 석등과 문루의 초는 켜져 있어야 한다. 모닥불 자리에는 장작과 재만 보여야 한다. K·L에는 모닥불이 없다. J의 세 번째 마당과 M의 네 번째 마당에서 [낙엽더미와 눈더미](../../../../art/shared/piles/README.md)를 모닥불과 같이 본다. N과 O는 다섯 번째 마당이다. 보행 시점에서 불빛이 없어도 더미의 윤곽이 읽히고 두 지물 앞에 사람이 각각 설 수 있어야 한다. 수동 전환은 개발용 API라 플레이어에게 별도 스위치가 있다고 안내하지 않는다.

## Driving it with Godot

1. [촛대](../../../../grotto/candles.gd)의 `SHRINE, CAVE, LANTERN, MARU`은 각각 로컬 좌표다. 심지를 고정하고 [불꽃](../../../../grotto/flame.gdshader) 끝만 흔든다. [바닥빛](../../../../grotto/spill.gdshader), [돌 반사광](../../../../grotto/reflect.gdshader), 건축 표면의 `candle`을 함께 확인한다. 사당 +Z, 굴 −Z, 석등의 여섯 창을 따른다. 문루는 초 세 자루의 밑면이 나무 마루에 닿는지 확인한다. 세 심지의 평균 위치를 기준으로 마루와 난간에 진한 빛을, 위쪽 현판에 옅은 빛을 칠한다. 소등하면 세 부재의 빛이 함께 사라져야 한다.
2. [모닥불 외형](../../../../art/shared/campfire/campfire.gd)에서 `Stack`은 월드 위치를 유지한다. `Logs`는 지면 법선을 따르고 `Ash`의 각 점은 땅 위 0 초과 2 cm 이내다. [불꽃의 붓결](../../../../art/shared/campfire/flame.gdshader)과 [야간 명암](../../../../art/shared/season/firstlight/light.gdshaderinc)을 분리한다. `FL_INK_REACH` 1.85 m는 엷은 먹 끝의 기준이고 야간 지면 셰이더의 직접광은 9 m, `Stack/Fire/Light`의 `omni_range`는 8 m다. 바닥 먹과 캐릭터가 받는 빛을 구분해 비교한다.
3. 한 곳만 끄고 이웃의 재질과 반사를 비교한다. 일괄 전환은 현재 맵 자손으로 거른다. 소등 뒤 초·받침·장작·재는 남고 불꽃·바닥빛·벽·돌·인물 반사는 사라진다. A~C의 [야간 갱신](../../../../art/shared/season/firstlight/firstlight.gd)은 다음 `_process`까지 기다린다.

```gdscript
for source in level.get_tree().get_nodes_in_group(&"fire_sources"):
    if level.is_ancestor_of(source):
        source.set_lit(false)
        assert(not source.is_lit())
```

```bash
python3 "$qa" drive "$run" grotto/test_candles.gd
python3 "$qa" drive "$run" tests/fire_sources.gd abfk
python3 "$qa" drive "$run" tests/campfire.gd
python3 "$qa" replay "$run" tests/plans/carry-climb.json
python3 "$qa" drive "$run" tests/fire_sources.gd abcdefghijklmno
```

## Gotchas

- K에서는 성황당과 기도굴만 점등 대상이다. 두 구름다리에는 석등이 없어 `sources=2`여야 한다.

- [촛농 검사](../../../../grotto/test_candles.gd)의 초마다 `contact=12/12`, 마지막에 `failures=0`을 확인한다. 촛농과 받침 간 허용 범위는 −5~+1 mm, 심지와 불꽃 사이는 1 mm 이하다. 석등은 불꽃 시작점에서 위로 12 cm 안에 윗돌이 없어야 한다.
- [마당 배치 기준](../../../../art/shared/campfire/README.md)에 따라 적 후보와 2.5~5 m, 계절 지물과 2.5 m 넘게 띄운다. 적 후보는 데이터에만 있다. 마당마다 불을 하나씩 복제하지 않는다.
- [배치 검사](../../../../tests/campfire.gd)는 [점등 검사](../../../../tests/fire_sources.gd)도 실행한다. `[campfire]`와 `[fire_sources]`의 맵별 개수와 `failures=0`을 모두 본다. 맵에 들어올 때 촛불 75곳의 133자루와 모닥불 13곳이 켜진다. 89곳 중 I의 모닥불 한 곳만 꺼진다. 수동으로 끈 불은 자동으로 다시 켜지지 않는다. 맵을 다시 열면 시작 상태로 돌아간다.
- J~O의 `[piles]` 출력에서 `heaps`는 차례로 4·5·4·5·6·6이다. `Props/<id>/Skin`에 외형이 하나씩 있어야 하며 점등·충돌·상호작용은 없다. 다른 맵의 `heaps`는 0이다.
- 불꽃만 숨긴 상태를 합격시키지 않는다. 석등 한 기 변경이 다른 기에도 번지면 개별 머티리얼 인스턴스와 그룹 범위를 확인한다. 야간 지면의 `fl_fires[4]`는 모닥불과 굴에 쓰이므로 추가 배치 시 슬롯과 결과 화면을 재검한다.
