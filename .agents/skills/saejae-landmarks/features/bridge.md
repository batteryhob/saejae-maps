# 홍예다리·구름다리와 다리 끝 석등

## Sub-features

- [다리 선정표](../../../../hongye/README.md)의 홍예는 A `a_l1`, B `b_l1`, F `f_l1`, K 서쪽 `k_l1`의 네 곳이다. 밑길은 각각 `a_f3`, `b_f2`, `f_f9·f_f24`, `k_fw`다. 모두 처음부터 양방향으로 열린 `links`다.
- K [동쪽](../../../../art/k/k_l2.tscn) `k_l2`는 소원성취돌을 들고 건너는 목재 구름다리다. 중앙에 교각을 두지 않는다. 발로 건너는 얕은 여울은 통행과 물길을 함께 설계하는 별도 대상이다.

## How to get to it (user POV)

길 굽이를 돌아 가까운 석등을 지나 반대편 길까지 걷고 되돌아온다. 다리 머리에서 카메라를 양쪽으로 돌린다. 아래로 내려가 아치와 비탈 사이를 왕복한다. A는 물가 쪽 어깨 바로 밑 구석에서 머리가 돌에 박히거나 되돌아 나오지 못하는지 본다. F는 마른 길과 냇물 쪽을 모두 본다.

K 서쪽에서는 굽이에서 석등 사이로 진입해 상판을 건넌 뒤 밑길에서 홍예 한 칸이 양쪽 벼랑에 닿는지 본다. 칼등 위 성황당에서 돌을 들고 동쪽으로 간다. 기둥 사이를 지나 중앙에서 아래를 보고 건넌 뒤 돌아본다. 노을을 마주 보는 쪽과 등진 쪽에서 기둥·매듭·판재가 구분되는지, 발밑과 양쪽 돌받침이 땅에 붙는지 확인한다.

## Driving it with Godot

1. 지도 `links`의 `from, to, w`와 아래 길 높이를 잰다. 홍예를 놓고 검사 기준선 위에 3 m가 남는지 본다. A는 경사가 가팔라 `REACH.a_l1=0`으로 중앙선만 검사한다. 길 양옆까지 3 m가 확보됐다고 판정하지 않는다. [B 장면](../../../../art/b/b_l1.tscn)의 `length_m`은 수평 길이다. 새 홍예는 전용 단면을 만들고 `NEEDED.art`와 [검사 목록](../../../../hongye/test_bridges.gd)의 `HONGYE`에 밑길까지 등록한다.
2. 재가공할 때는 [원본 ID와 명령](../../../../hongye/README.md)을 따른다. B·F는 [원형 맞춤](../../../../tools/hongye/fit.py)을 거치고 B는 [석축 단차](../../../../tools/hongye/course.py)를 다듬는다. A는 저장소의 `hongye/f.glb`에서 [다시 쌓는다](../../../../tools/hongye/lay.py). `lay.py`는 출력 폴더의 F 후보를 읽지 않는다. 아래 첫 블록은 무채색 B·F 원본을 가진 경우에만 쓴다. A만 재현하면 두 번째 블록으로 바로 간다. 두 경우 모두 [가공 의존성](../references/gray-to-ink.md)을 먼저 확인한다. 모델을 한 방향으로 늘리면 아치 아래 여유가 바뀐다.

```bash
bridge=$(mktemp -d "$run/bridge-XXXXXX")
: "${originals:?확인된 B·F 원본 폴더를 지정한다}"
python3 -B tools/hongye/fit.py b "$originals/b.glb" "$bridge" &&
python3 -B tools/hongye/course.py "$bridge/b.glb" "$bridge/b.glb" &&
python3 -B tools/hongye/fit.py f "$originals/f.glb" "$bridge" &&
cmp "$bridge/f.glb" hongye/f.glb
```

F를 변경했다면 채택된 F로 교체한 제작 사본에서 A를 다시 만든다. 마지막 `cmp`는 같은 F로 원래 A를 재현하는 경우에만 일치해야 한다.

```bash
ramp=$(mktemp -d "$run/ramp-XXXXXX")
python3 -B tools/hongye/lay.py "$ramp" && cmp hongye/a.glb "$ramp/a.glb"
```

K [서쪽](../../../../art/k/k_l1.tscn)은 [전용 가공기](../../../../tools/hongye/west.py)가 반지름 22.6 m인 홍예 한 칸을 쐐기 모양 돌 45개로 쌓는다. 홍예 중심은 상판 중앙에서 서쪽으로 2.20 m, 천장 꼭대기의 기준 높이는 상판 아래 2.35 m다. 석축의 요철과 농담은 저장소의 `hongye/f.glb`에서 읽는다. 별도 무채색 원본은 필요 없다.

```bash
west=$(mktemp -d "$run/west-XXXXXX")
python3 -B tools/hongye/west.py "$west/k.glb" && cmp hongye/k.glb "$west/k.glb"
```

3. [접속부](../../../../hongye/bridge.gd)는 B·F와 K 서쪽의 드러난 발판을 덮는다. A의 [충돌 조각](../../../../pieces/a/a_l1.tscn)은 [어깨 충돌](../../../../hongye/shoulder.gd)과 기존 상판을 함께 만든다. 그림의 경간을 바꿔도 어깨 단면이 자동으로 바뀌지 않는다. 나머지 세 홍예에는 이 충돌을 복제하지 않는다. [다리 끝 석등](../../../../seokdeung/bridgehead.gd)의 `spots`는 중앙 기준 x 종방향 거리, y 창의 회전각(도), z 횡방향 거리다. 네 홍예의 양 끝에 한 쌍씩, 총 16기가 지면에 곧게 서고 [시작 상태](fire.md)는 꺼짐이다.
4. K의 [동쪽 다리](../../../../hongye/gureum.gd)는 [가공기](../../../../tools/hongye/gureum.py)에서 기둥을 분리하고 절단면을 닫는다. [충돌 장면](../../../../pieces/k/k_l2.tscn)과 [상판 단면](../../../../hongye/span.gd)은 양끝 5%에서 지도의 경사를 유지하고 중앙을 5.60 m 낮춘다. 문지방은 판재 밑에서 폭 3.20 m, 이음매에서 끝 판자의 실제 폭, 비탈 끝에서 3.30 m로 맞춘다. `--fine`에서 `corners=4`와 좌우 최대 어긋남 4 mm 미만을 확인한다. 옆에서 검은 삼각형이 튀어나오거나 틈이 보이는지 양끝을 근접 촬영한다. `NEEDED.pieces`에 등록해 평평한 바닥이 남지 않게 한다. [원형과 가공 기록](../../../../hongye/README.md)을 따르고 `GUREUM`과 `NEEDED.art`를 확인한다.
5. 채택한 게임 파일로 다시 Launch한다. [메시 검사](../../../../tests/vistas15/masonry.py)는 NumPy로 `Arch/Deck` 분리, 화강암 안료, 면 중복과 모서리를 본다. 천장 중앙 4 m의 안쪽을 1 cm 간격으로 재서 폭 방향 양쪽 20 cm 이웃보다 10 cm 넘게 튀어나온 지점을 걸러낸다.

```bash
python3 -B tests/vistas15/masonry.py --negative
python3 "$qa" drive "$run" hongye/test_bridges.gd abfk --fine
python3 "$qa" drive "$run" tests/vistas15/arch_corner.gd
python3 "$qa" drive "$run" tests/vistas15/arch_foot.gd
python3 "$qa" drive "$run" tests/vistas15/bridge_walk.gd abfk
python3 "$qa" drive "$run" tests/fire_sources.gd abfk
python3 "$qa" replay "$run" tests/plans/bridge-save.json
python3 "$qa" drive "$run" hongye/test_bridges.gd
python3 "$qa" capture "$run" tests/vistas15/heads.json abf
python3 "$qa" capture "$run" tests/vistas15/crossing.json a
python3 "$qa" capture "$run" tests/vistas15/abutments.json bf
```

## Gotchas

- K 서쪽은 `k_fw` 왼쪽 8 m와 오른쪽 7 m를 합친 전폭에서 석축과 실제 충돌을 확인한다. `width_m=15`, `min_clearance ≥ 3` m여야 한다.
- K 동쪽은 `Span/Deck`에 정자 마루 안료, `Posts`와 `Ropes`에 먹선, 세 곳에 모두 노을과 골안개가 들어가야 한다. `--fine`에서 판 사이와 양쪽 진입로의 누락이 하나라도 있으면 해당 좌표를 다시 잰다. `thresholds`에서 두 들목 모두 `buried=0`, `missing=0`, `max_error ≤ 0.06` m, `post_margin > 0`인지 확인한다. 중앙 5점에서 높이가 134.4 m이고, 들목 기둥 꼭대기는 마루 위 2.45 m 이하여야 한다. 중간 밧줄은 마루를 따라가고 양쪽 40칸의 매듭 사이에서 물결처럼 꺾이지 않아야 한다. 두 방향에서 내려갔다 올라오며 돌이 손에 붙어 있는지 본다. 화면의 밧줄은 통행을 막지 않는다.

- [갓돌과 박석](../../../../hongye/paving.gd)의 중심 두께와 장수를 확인한다. 갓돌은 양쪽 다 32~44 cm, 안쪽 박석은 16~26 cm 이내다. 위에서 서로 맞물리는 모양과 [돌 틈의 흙빛](../../../../hongye/paving.gdshader)을 보고 옆으로 돌아 아치 윗선과 갓돌의 두께를 확인한다. 밝은 점이나 검은 가로줄이 이어지지 않아야 한다. 갓돌의 수직면과 석축이 같은 화강암 재질을 쓰고 햇빛과 그늘 양쪽에서 한 가지 돌로 보이는지 확인한다.
- 갓돌 양쪽 바깥의 가는 청먹을 근접 시점과 보행 시점에서 확인한다. 석축과 겹치는 모따기에도 선이 보이고 멀어질수록 옅어진다. [다리 검사](../../../../hongye/test_bridges.gd)는 `Paving/Meok`의 정점을 5 mm 격자에서 갓돌과 대조하고 양쪽 모서리 표식과 박석의 먹선 혼입을 검사한다.
- [판석 재질](../../../../art/shared/season/stone_link.gdshader)의 `slab_joints=false`는 홍예 보행면에만 준다. 가로지르는 검은 줄을 없애되 아치의 쐐깃돌 경계는 살린다.
- `--fine`에서 상판 205점과 홍예 박석 2 cm 간격 검사의 오차 6 cm 이내, 자락 5 cm 간격과 B·F·K 서쪽 양끝 갓돌 1 cm 간격 검사에서 누락 0, 오차 9 cm 이내를 확인한다. 초과 지점은 좌표를 따라 해당 접속부의 그림과 충돌을 각각 측정한다. 밑길 여유 부족은 다리 자체를 다시 맞춘다.
- A 어깨의 `arch_corner.gd`에서 `head_hits`, `missed_returns`, `airborne`이 모두 0이어야 한다. `arch_foot.gd`는 별도로 여섯 곳을 걷고 달린다. 복귀 누락·벽 속 접촉 0, `front_m`과 `deepest_m`이 각각 1 mm 이내인지 본다.
- [들목 보행](../../../../tests/vistas15/bridge_walk.gd)은 양방향에서 석등별 `near > 1.5` m, 가림 추정 누계 `hidden ≤ 12`틱을 확인한다. 초과 시 `spots`를 옮기고 통로 폭·접지·시야를 재검한다. A는 [실제 저장과 복귀](../../saejae-integration-qa/features/save.md) 두 실행에서 다리를 양쪽으로 다시 지나는지 본다.
