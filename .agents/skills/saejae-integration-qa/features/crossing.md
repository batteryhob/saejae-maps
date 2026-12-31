# 석등 사이로 홍예다리 건너기

## Sub-features

[보행 검사](../../../../tests/vistas15/bridge_walk.gd)의 WAYS는 A·B·F 진입로에서 맞은편 길까지 각각의 굽이를 지나는 경로다. [홍예다리](../../saejae-landmarks/features/bridge.md)의 다리 본체 및 들목 양쪽 석등을 포함한다.

## How to get to it (user POV)

A에서 XZ (-211, 1) 쪽의 굽이를 돌며 석등 사이로 들어간다. 다리와 반대편 길을 지나 (-234.5, -20.5)까지 걷고 방향을 바꿔 되돌아온다. B·F는 WAYS의 같은 맵 출발·도착점을 쓴다. 꺾이는 곳에서 캐릭터와 카메라 사이를 확인한다.

## Driving it with Godot

```bash
python3 "$qa" drive "$run" tests/vistas15/bridge_walk.gd a
python3 "$qa" drive "$run" tests/vistas15/bridge_walk.gd abf
```

첫 위치만 세팅하고 이동 입력과 회전으로 각 방향을 돈다. `bridge_walk-*/godot.log`의 맵당 두 줄에서 양쪽 끝 도착, `brushed=0`, `airborne=0`, 석등 축과 최단 XZ 거리 `near > 1.5`m, 가림 `hidden / 60 ≤ 0.2`초를 확인한다. 마지막 `[bridgehead] maps=abf failures=0`까지 대조한다.

K의 서쪽과 동쪽 구름다리에는 석등을 두지 않는다. `python3 "$qa" drive "$run" hongye/test_bridges.gd k --fine`으로 두 다리의 중앙 처짐(서쪽 4.75 m, 동쪽 5.60 m), 각 네 모서리와 양쪽 문지방, 상판과 밑길의 왕복을 확인한다. 서쪽 밑길 `k_fw`는 15 m 폭 전체를 검사한다.

## Gotchas

가림은 눈과 몸통을 잇는 선분과 석등 축 사이 거리로 추정한다. 실제 석등 지붕, 절벽과 풀의 가림은 [카메라](camera.md)와 회전 보행으로 확인한다. 처음에 놓아주는 방식으로는 자연스러운 접근 가능 여부를 알 수 없으니 [제목부터 걷는 경로](save.md)도 본다. 관통 시 길 점을 옮기기 전에 충돌 주체와 외형의 좌표를 비교한다.
