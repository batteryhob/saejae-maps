# 홍예다리와 다리 끝 석등

## Sub-features

- [다리 선정표](../../../../hongye/README.md)의 홍예는 A `a_l1` 위와 `a_f3` 아래, B `b_l1`과 `b_f2`, F `f_l1`과 `f_f9·f_f24`다. 모두 처음부터 양방향으로 열린 `links`다.
- K의 두 긴 다리는 밑길을 막을 위험이 있어 기본 돌다리를 유지한다. 발로 건너는 얕은 여울은 통행과 물길을 함께 설계하는 별도 대상이다.

## How to get to it (user POV)

길 굽이를 돌아 가까운 석등을 지나 반대편 길까지 걷고 되돌아온다. 다리 머리에서 카메라를 양쪽으로 돌린다. 아래로 내려가 아치와 비탈 사이를 왕복한다. A는 물가 쪽 어깨 바로 밑 구석에서 머리가 돌에 박히거나 되돌아 나오지 못하는지 본다. F는 마른 길과 냇물 쪽을 모두 본다.

## Driving it with Godot

1. 지도 `links`의 `from, to, w`와 아래 길 높이를 잰다. 홍예를 놓고 밑길에 3 m가 남는지 본다. [B 장면](../../../../art/b/b_l1.tscn)의 `length_m`은 수평 길이다. 새 다리는 전용 단면을 만들고 `NEEDED.art`와 [검사 목록](../../../../hongye/test_bridges.gd)의 `HONGYE`에 밑길까지 등록한다.
2. 재가공할 때는 [원본 ID와 명령](../../../../hongye/README.md)을 따른다. B·F는 [원형 맞춤](../../../../tools/hongye/fit.py)을 거치고 B는 [석축 단차](../../../../tools/hongye/course.py)를 다듬는다. A는 저장소의 `hongye/f.glb`에서 [다시 쌓는다](../../../../tools/hongye/lay.py). 먼저 F를 확정하고 `python3 -B tools/hongye/lay.py "$run/bridge"`로 후보를 만든다. 모델을 한 방향으로 늘리면 아치 아래 여유가 바뀐다.
3. [접속부](../../../../hongye/bridge.gd)는 B·F의 드러난 발판을 덮는다. A는 [별도 어깨 충돌](../../../../pieces/a/a_l1.tscn)과 전용 상판을 함께 본다. [다리 끝 석등](../../../../seokdeung/bridgehead.gd)의 `spots`는 중앙 기준 x 종방향 거리, y 창의 회전각(도), z 횡방향 거리다. 양 끝 한 기씩 지면에 곧게 서고 [시작 상태](fire.md)는 꺼짐이다.
4. 채택한 게임 파일로 다시 Launch한다. [메시 검사](../../../../tests/vistas15/masonry.py)는 NumPy로 `Arch/Deck` 분리, 화강암 안료, 면 중복과 모서리를 본다.

```bash
python3 -B tests/vistas15/masonry.py --negative
python3 "$qa" drive "$run" hongye/test_bridges.gd abf --fine
python3 "$qa" drive "$run" tests/vistas15/arch_corner.gd
python3 "$qa" drive "$run" tests/vistas15/arch_foot.gd
python3 "$qa" drive "$run" tests/vistas15/bridge_walk.gd abf
python3 "$qa" drive "$run" hongye/test_bridges.gd
python3 "$qa" capture "$run" tests/vistas15/heads.json abf
python3 "$qa" capture "$run" tests/vistas15/crossing.json a
python3 "$qa" capture "$run" tests/vistas15/abutments.json bf
```

## Gotchas

- [판석 재질](../../../../art/shared/season/stone_link.gdshader)의 `slab_joints=false`는 홍예 보행면에만 준다. 가로지르는 검은 줄을 없애면서 K의 기본 판석이나 아치 돌 경계까지 지우지 않는다.
- `--fine`에서 상판 205점 오차 6 cm 이내, 자락 5 cm 간격과 B·F 양끝 갓돌 1 cm 간격 검사에서 누락 0, 오차 9 cm 이내를 확인한다. 초과 지점은 좌표를 따라 해당 접속부의 그림과 충돌을 각각 측정한다. 밑길 여유 부족은 다리 자체를 다시 맞춘다.
- [실제 들목 보행](../../../../tests/vistas15/bridge_walk.gd)에서 석등이 오랫동안 캐릭터를 가리면 `spots`를 옮기고 통로 폭·접지·시야를 재검한다. 장면의 샘플 위치를 바꿔 실패를 감추지 않는다.
