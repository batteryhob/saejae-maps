# 장승과 목재 이정표

## Sub-features

- [배치표](../../../../waymark/forks.json)는 `approach`에서 들어와 갈림점 `at`을 거쳐 `toward`로 가는 동선과 기둥의 발밑 `foot`을 구분한다. [설치](../../../../waymark/forks.gd)는 `Pieces/ground/Skin/Waymarks` 아래에서 실제 지면 높이를 읽는다.
- `stone`은 해당 성황당의 소원성취돌 ID다. 돌을 줍는 곳으로 가는 마지막 갈림길마다 [나무 장승](../../../../waymark/jangseung.glb) 한 기를 둔다. B·F·I·L·O는 두 기씩, 나머지는 한 기씩으로 모두 20기다.
- `m`은 출구 쪽 본길을 따라 현 스테이지 마지막 목적지까지 남은 거리다. [목제 이정표](../../../../waymark/guide.glb)는 맵마다 두 기씩 모두 30기다. [글판](../../../../waymark/timber.gd)은 [붓글씨 원본](../../../../waymark/glyphs.png)으로 마지막 맵 이름과 리 단위 거리(1리 393 m, 소수 첫째 자리)를 양면에 쓴다.

## How to get to it (user POV)

B의 서로 다른 두 장승에서 각각 몸이 휜 방향으로 걸어 [성황당](prayer.md)을 확인한다. 이정표의 화살촉을 따르면 송곳니재 쪽으로 이어져야 한다. 글판 앞뒤로 돌아서 지명이 뒤집히지 않는지, 같은 스테이지 안에서 다음 표지까지 이동하면 남은 리 수가 줄어드는지 읽는다.

## Driving it with Godot

```bash
python3 "$qa" drive "$run" tests/waymarks/check.gd b
python3 "$qa" drive "$run" tests/waymarks/check.gd abcdefghijklmno
```

[검사](../../../../tests/waymarks/check.gd)에서 각 맵의 `guardians`, `guides=2`, `failures=0`을 대조한다. 진입 방향의 좌우, 기둥과 길의 간격, 접지, 수면과의 겹침, 글판 재질과 반전, 갈림길 전후의 단차를 검사한다.

## Gotchas

- [성황당별 마지막 갈림길](../../../../waymark/README.md)에서 장승이 가리키는 길 `toward`와 다른 길 `other`를 모두 확인한다. 올라온 길을 포함해 각 방향 사이가 45도를 넘는지, 양쪽 모두 실제로 갈 수 있는지 본다. 갈림길 뒤의 굽이에는 장승을 두지 않는다.
- 장승은 성황당을 향한다. 돌을 쌓는 기도굴과 목적지를 혼동하지 않는다. 돌을 집은 뒤에도 방향과 지물은 유지한다.
- 글판의 화살촉은 다음에 걸을 길로 향하고 지명은 스테이지 마지막 맵을 쓴다. 방향을 뒤집을 때 글자까지 반전되지 않게 한다.
- 좌표 검사는 길을 끝까지 걸은 증거가 아니다. 갈림길 전후의 실제 카메라에서 수풀·안개·명암에 가려지지 않는지와 목적지 도달을 따로 확인한다.
