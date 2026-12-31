# 촛불·석등·모닥불의 점등과 붓결

## Sub-features

[점등 규약](../../../../grotto/README.md)에 따라 `playable` 뒤 `fire_sources` 그룹의 `set_lit(on)`과 `is_lit()`을 쓴다. 5개 스테이지의 15개 맵을 한 번씩 방문하면 제어 지점은 합계 77곳이다. 성황당과 기도굴은 초가 여러 자루여도 각각 한 곳으로 센다.

|종류|개수와 시작 상태|맵 루트 `level` 기준 제어 예|
|---|---|---|
|성황당|20곳 켜짐, 선반 좌우 두 초가 함께 작동|`level.get_node("Pieces/ground/Skin/Shrines/a_stone1/Candles")`|
|기도굴|15곳 켜짐, 안쪽 받침돌 세 초가 함께 작동|`level.piece("a_cave").get_node("Skin/Candles")`|
|관문 석등|F·I·L 합계 18기 켜짐|`level.get_node("Props/BOSS/Skin/Seokdeung/Left1/Candles")`|
|다리 석등|A·B·F와 K 서쪽 합계 16기 꺼짐|`level.piece("a_l1").get_node("Skin/Seokdeung/End1/Candles")`|
|모닥불|A 3, B 2, C 3 모두 켜짐|`level.piece("a_fire3")`|

## How to get to it (user POV)

어두운 A에서 촛불을 둔 성황당과 기도굴을 향해 걷고 닫힌 벽 뒤로 돌아간다. 열려 있는 쪽으로만 빛이 새고 뒤에서 불꽃이 비치지 않아야 한다. F에서 꺼진 다리 석등과 켜진 관문 석등을 비교한다. A의 모닥불을 표적 쪽으로 F로 찬다. 불씨가 사라지는지 보고 발차기 시점에서 8초 후 재점화를 확인한다. 수동 전환은 개발용 API라 플레이어에게 별도 스위치가 있다고 안내하지 않는다.

## Driving it with Godot

1. [촛대](../../../../grotto/candles.gd)의 `SHRINE, CAVE, LANTERN`은 각각 로컬 좌표다. 심지를 고정하고 [불꽃](../../../../grotto/flame.gdshader) 끝만 흔든다. [바닥빛](../../../../grotto/spill.gdshader), [돌 반사광](../../../../grotto/reflect.gdshader), 건축 표면의 `candle`을 함께 확인한다. 사당 +Z, 굴 −Z, 석등의 여섯 창을 따른다.
2. [모닥불 외형](../../../../art/shared/campfire/campfire.gd)에서 `Stack`은 월드 위치를 유지한다. `Logs`는 지면 법선을 따르고 `Ash`의 각 점은 땅 위 0 초과 2 cm 이내다. 발차기 때 불씨만 방향을 따른다. [불꽃의 붓결](../../../../art/shared/campfire/flame.gdshader)과 [야간 명암](../../../../art/shared/season/firstlight/light.gdshaderinc)을 분리한다. `FL_INK_REACH` 1.85 m는 엷은 먹 끝의 기준이고 야간 지면 셰이더의 직접광은 9 m, `Stack/Fire/Light`의 `omni_range`는 8 m다. 바닥 먹과 캐릭터가 받는 빛을 구분해 비교한다.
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

- K에서는 서쪽 홍예다리의 석등 4기, 성황당 1곳, 기도굴 1곳으로 `sources=6`이어야 한다. 동쪽 구름다리에는 석등이 없다. 노을에 비치는 잔불은 점등 대상에 포함하지 않는다.
- [촛농 검사](../../../../grotto/test_candles.gd)의 초마다 `contact=12/12`, 마지막에 `failures=0`을 확인한다. 촛농과 받침 간 허용 범위는 −5~+1 mm, 심지와 불꽃 사이는 1 mm 이하다. 석등은 불꽃 시작점에서 위로 12 cm 안에 윗돌이 없어야 한다.
- [모닥불 판정](../../../../src/props/fire.gd)에서 `kick`만 7 m, 좌우 35° 부채꼴의 불씨와 8초 재점화를 유발한다. 1스테이지에서 표적을 멈추면 `Journey`의 `lesson/fire`도 확인한다. 재점화 전 `set_lit(false)`는 타이머와 불씨를 취소한다. `true`는 즉시 켠다. 수동 전환으로 표적이나 여정 기록이 바뀌면 반려한다. 맵을 다시 열면 시작 상태로 돌아간다.
- [점등 검사](../../../../tests/fire_sources.gd)와 [발차기 검사](../../../../tests/campfire.gd)는 상태·재질·시간 검증이다. 직접 메서드를 호출한다. `tests/campfire.gd`의 60틱 기준으로 `Sparks`가 65틱에 보이고 78틱에 사라지는지 본다. 8초 재점화 전후의 실제 표본은 478틱 소등, 483틱 점등이다. 실제 입력은 [운반·등반 계획](../../../../tests/plans/carry-climb.json)에서 `a_fire1` 발차기 직후의 `marks.lesson`에 `fire`가 남는지 대조한다. 불꽃만 숨긴 상태를 합격시키지 않는다. 석등 한 기 변경이 다른 기에도 번지면 개별 머티리얼 인스턴스와 그룹 범위를 확인한다. 야간 지면의 `fl_fires[4]`는 모닥불과 굴에 쓰이므로 추가 배치 시 슬롯과 결과 화면을 재검한다.
