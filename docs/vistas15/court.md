# 기도굴·성황당·서낭돌·홍예다리와 식생 연결 (court)

담당은 A~I의 기도굴, 성황당, 서낭돌, B·F 홍예다리와 이들이 함께 쓰는 식생·계절 코드다. 맵 데이터, 저장 형식, 카메라, 원래 있던 배치표는 고치지 않았다. 관문과 F·I 길목은 `pass`, 정자는 `pavilion`이 맡는다.

## 1. 원본 근거

|무엇|어디서|
|---|---|
|새 에셋|`art/jeongja-vistas` 9617af8. 비교 기준 324fe9e, 통합 바탕 43fa847|
|통합 때 빠져 있던 연결|`art/{a..i}/ground.tscn`의 `Shrines`, `art/d/field.gd`, `art/shared/season/grove.gd`, `tools/woodland/audit/validate.gd`|
|굴과 다리가 지켜야 할 것|`grotto/README.md`, `hongye/README.md`, `seonghwang/test_journey.gd`, `hongye/test_bridges.gd`|
|기도 자리의 등|`src/view/blockout.gd` 838행 `_lamp(6.0, 0.7)`. 그레이박스 기도굴에는 등이 있었는데 새 외형의 빈 `*_prayer.tscn`이 이를 지웠다|
|물건 곁이 맨땅인 까닭|`src/geo/land.gd` 412행. 낮은 풀은 물건에서 3 m 떨어진다. 그래서 새 건물이 모두 맨 마당에 놓인다|
|걷는 폭|`src/player/player.gd`의 몸 반지름 0.35 m, 걸을 수 있는 경사 40°|
|계절|`docs/nature/rainlight.md`, `docs/nature/monsoon.md`, 사용자의 스테이지별 빛 기준(brief.md 첫머리)|

## 2. 고치기 전 실측

|항목|값|
|---|---|
|서낭돌 밑면과 땅의 틈|아홉 맵 모두 둘레 한쪽이 뜸. 최대 A 0.153, B 0.103, C 0.134, D 0.132, E 0.082, F 0.110, G 0.099, H 0.129, I 0.063 m|
|굴 입구에서 서낭돌로 걷는 줄과 바위 사이|B 0.02 m라 몸이 쓸림. 나머지 여덟 맵은 1.09~2.07 m|
|사당 기둥|21 cm 묻혀 있음. 기둥 자리의 땅은 원점에서 −0.117~+0.054 m라 뜬 기둥 없음|
|성목·관목과 굴·사당·서낭돌·다리|아홉 맵에서 겹침 0. 암반 밑에 묻힌 바위 A 3, F 2, G 2|
|성목과 관문|F 3그루, I 2그루의 가지가 통로나 석축에 걸림|
|홍예다리|B 상판 오차 0.046, F 0.053 m. 아래 공간 7.13 / 7.62·9.04 m. 홍예 발은 벼랑에 0~0.04 m로 붙음|
|장마 채색|건축 셰이더 전체를 줄기로 분류해 G~I의 화강암과 기와가 황토빛으로 물듦|

## 3. 바꾼 것

|파일|내용|
|---|---|
|`art/{a..i}/ground.tscn`, `art/d/field.gd`, `art/shared/season/grove.gd`, `tools/woodland/audit/validate.gd`|빠져 있던 연결을 계절판 위에 다시 이었다. 계절판에서 새로 생긴 구획 심기와 새벽·장마 처리는 그대로다|
|`art/shared/footprint.gd`|새 파일. 나무와 풀을 심을 때 건물이 자리를 비워 달라고 알리는 한 곳. `grove.gd`와 `field.gd`가 함께 쓴다. 암반 밑에 숨는 바위도 여기서 거른다|
|`grotto/bank.gd`|굴 입구에서 서낭돌로 걷는 줄을 앞줄 바위가 0.6 m 비켜선다. B에서 돌 하나가 문설주 쪽으로 물러났다. 다른 여덟 맵의 암반은 바뀌지 않는다|
|`art/shared/season/built.gd`, `snowcap.gdshaderinc`|새 파일. 건물에 골안개 지도를 넣고, 눈이 남은 A~C에서는 기와와 돌에 그 자리의 추위만큼 잔설을 얹는다. A는 거의 덮고 C는 기와골과 돌 윗면에 조금 남는다|
|`art/shared/season/fringe.gd`|새 파일. 굴 바위 밑, 입구 위 턱, 사당 뒤와 옆, 서낭돌 둘레에 그 맵의 풀과 꽃을 세운다. 입구, 사당 문 앞, 돌을 쌓는 쪽은 비운다|
|`art/shared/season/monsoon/wet.gd`, `light.gdshaderinc`|건축 재질을 안료로 갈라 화강암과 기와는 바위처럼, 나무는 줄기처럼 적신다. 관문과 정자도 같은 채색을 쓰므로 함께 고쳐진다|
|`art/shared/season/firstlight/firstlight.gd`, `light.gdshaderinc`|굴 안의 등은 벽을 뚫지 않고 입구로만 새어 나온다|
|`grotto/candles.gd`, `grotto/skin.gd`|굴 안 뒷벽 밑에 촛불 세 자루. A~C에만 등이 있다|
|`seonghwang/plinth.gd`|서낭돌의 허리 밑을 그 자리의 땅에 묻었다. 윗면과 쌓는 자리는 그대로다|
|`seonghwang/shrines.gd`|네 기둥 밑에 덤벙주초|
|`hongye/bridge.gd`|계절 처리를 `built.gd`로 옮겼다. 형태와 충돌은 그대로다|
|`hongye/test_bridges.gd`|새벽·장마가 셰이더를 사본으로 바꿔 끼우므로 재질을 경로 끝으로 견준다|
|`grotto/test_prayer.gd`|새 시험. 아래 4절|

## 4. 검증

Godot 4.7.2, 60 Hz, 시험마다 빈 HOME. 게임 사본은 43fa847에 위 변경을 얹은 것이다. `bank.gd`는 마지막에 고쳤다. 모양이 바뀌는 맵은 B뿐이라 그 뒤에는 기도 시험 아홉 맵, 여정 시험 1스테이지, B의 관목 장부만 다시 돌렸다.

|시험|결과|
|---|---|
|`grotto/test_prayer.gd` (새 시험)|A~I 실패 0. 이동 입력으로 사당에서 돌을 들고, 굴에 들어가 기도하고, 굴 안을 밟고, 저장을 이어 한 뒤 걸어 나와 쌓고, 다시 저장해 이어 한다. 걸은 485~617틱 가운데 뜬 틱 0, 발과 땅의 차이 0.017 m 이하, 돌바닥에 묻힌 깊이 0.016 m 이하. 저장 파일의 맵·기도 자리·돌, 이어 한 자리와 방향, 손에 든 돌, 쌓은 층까지 맞다|
|`seonghwang/test_journey.gd`|A~I 실패 0. 돌 들기·내려놓기·제자리 복귀, 맵 사이 운반, 누적, 통로와 돌바닥|
|`hongye/test_bridges.gd`|A·B·F 실패 0. B 16.1 m, F 26.1 m 왕복 보행 접지|
|`tools/woodland/shrubs/plant.gd -- abcdefghi --check`|관목 1,920그루 가운데 규칙에 어긋난 것 0|
|B 서낭돌 길|바위까지 0.02 → 0.57 m, 쓸린 틱 39 → 0. 산길에서 굴 앞을 돌아 서낭돌까지 273 → 261틱으로 새 에셋을 넣기 전과 같다. 같은 시험을 고치기 전 바위에서 돌리면 실패한다|
|그림|아홉 맵의 굴·사당·서낭돌·다리를 게임 카메라와 가까이 둔 카메라로, 고치기 전과 후에 같은 자리에서 찍어 견주었다. 스크립트·셰이더 오류 0|
|`pass`가 올린 F·I 길목과 합친 상태|F·I 기도 실패 0. 문 앞을 가리던 나무가 옆으로 비켜섰다. 길목(폭 12 m, 높이 4.5 m까지)에 가지가 드는 나무는 문 뒤 길가의 소나무 F 2, I 2그루뿐이고 뿌리는 가운데에서 5.0~7.0 m 떨어져 있다. 비에 젖은 I 관문의 화강암은 황토빛에서 청회색으로 돌아왔다|

B의 굴 앞 7.0~7.8 m에는 원래 지형의 44.7° 흙턱이 있다. 그 비탈에 사람을 놓고 시작하면 캡슐이 0.14 m 뜬 채라 4틱 동안 떠 있어서, 시험의 시작점만 6.75 m로 당겼다. 산길에서 걸어 들어가면 뜬 틱은 0이다.

## 5. 함께 쓰는 연결

- 자리를 비워야 하는 건물은 조각의 `Skin`이나 그 바로 밑 노드에 `reserves_tree_root(world)`나 `clear_floor_plants(tables, starts, removed, tile)`를 둔다. `footprint.gd`가 맵을 열 때 찾아낸다.
- 건물의 계절은 `await Built.settle(stage, self)` 한 줄이다. 처마 밑이라 눈을 빼려면 그림에 `indoors` 메타를 붙인다.
- 발치의 풀은 `Fringe.sow(stage, self, rows)`다. 배치표와 난수를 건드리지 않아 이미 심은 포기는 바뀌지 않는다.

## 6. 남은 것

- 촛불은 원본에 없던 것이다. 원치 않으면 `grotto/skin.gd`의 `add_child(Candles.light(...))` 한 줄을 지우면 된다.
- 굴 바닥에 걸린 배치표의 풀은 9617af8의 방식대로 맵을 열 때 뺀다. `census.py`는 그만큼을 "표에만 있음"으로 적는다.
- C와 I의 기도 자리는 굴 밖을 본다. 다른 일곱 맵은 안을 본다. 맵 데이터의 `yaw`라 고치지 않았다.
