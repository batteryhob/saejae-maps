# 장승과 목재 이정표

## Sub-features

- [배치표](../../../../waymark/forks.json)는 `approach`에서 들어와 갈림점 `at`을 거쳐 `toward`로 가는 동선과 기둥의 위치를 구분한다. 장승은 선택한 길을 따라 들어갈 거리 `along`과 그 길 중심선에서 비킬 거리 `shoulder`를 미터로 받는다. 이정표는 `foot`에 둔다. [설치](../../../../waymark/forks.gd)는 `Pieces/ground/Skin/Waymarks` 아래에서 실제 지면 높이를 읽는다.
- `stone`은 해당 성황당의 소원성취돌 ID다. 돌을 줍는 곳으로 가는 마지막 갈림길마다 [나무 장승](../../../../waymark/jangseung.glb) 한 기를 둔다. B·F·I·L·O는 두 기씩, 나머지는 한 기씩으로 모두 20기다.
- `m`은 출구 쪽 본길을 따라 현 스테이지 마지막 목적지까지 남은 거리다. [목제 이정표](../../../../waymark/guide.glb)는 맵마다 두 기씩 모두 30기다. [글판](../../../../waymark/timber.gd)은 [배민 연성체 글자판](../../../../waymark/glyphs.png)으로 마지막 맵 이름과 리 단위 거리(1리 393 m, 소수 첫째 자리)를 진입로를 향한 앞면에만 쓴다.
- [길 표식의 눈](../../../../docs/vistas15/gallery/waymark-snow.jpg)은 A·B·C와 M·N·O에서 현장의 잔설량에 맞춘다. [건축물 적설 처리](../../../../art/shared/season/built.gd)에서 길 표식의 독립 셰이더 경로를 확인한다. [공용 눈 채색](../../../../art/shared/season/snowcap.gdshaderinc)은 복두와 두 날개, 글판과 기둥 윗면에 쓴다. 밑동의 흙은 [발치 검사](README.md#지물-발치와-석축의-이끼)를 따른다.

## How to get to it (user POV)

B의 서로 다른 두 장승에서 각각 몸이 휜 방향으로 걸어 [성황당](prayer.md)을 확인한다. 이정표의 화살촉을 따르면 송곳니재 쪽으로 이어져야 한다. 진입로에서 앞면의 지명과 거리를 읽는다. 이정표를 지나 돌아보며 뒷면에는 글씨 없이 나뭇결과 기둥이 보이는지 확인한다. 같은 스테이지 안에서 다음 이정표까지 이동하면 남은 리 수가 줄어야 한다.

## Driving it with Godot

```bash
python3 "$qa" drive "$run" tests/waymarks/check.gd b
python3 "$qa" drive "$run" tests/waymarks/check.gd abcdefghijklmno
```

[검사](../../../../tests/waymarks/check.gd)에서 각 맵의 `guardians`, `guides=2`, `failures=0`을 대조한다. 진입 방향의 좌우, 기둥과 길의 간격, 접지, 수면과의 겹침, 글판 재질과 반전, 갈림길 전후의 단차를 검사한다.

[앞뒷면 렌더링 검사](../../../../tests/waymarks/faces.gd)는 위에서 준비한 검수 사본을 쓴다. GL Compatibility를 사용할 수 있는 디스플레이에서 실행한다. 화면이 없는 Linux에서는 명령 앞에 `xvfb-run -a`를 붙인다.

```bash
godot --path "$run/work/project" --rendering-method gl_compatibility --audio-driver Dummy --fixed-fps 60 --disable-render-loop --script res://tests/waymarks/faces.gd
```

`[waymark_faces] labels=30 directions=2 failures=0`을 확인한다. 좌우 화살표 각각에서 글씨를 지우면 앞면만 바뀌어야 한다. 뒷면은 빈 목판과 픽셀 단위로 일치해야 한다. 같은 검사에서 눈의 양만 달리해 각 부재를 다시 그린다. 윗면 다섯 곳은 화면에 차이가 나고 장승 얼굴을 포함한 몸통과 나무못 둘은 그대로여야 한다.

## Gotchas

- [성황당별 마지막 갈림길](../../../../waymark/README.md)에서 장승이 가리키는 길 `toward`와 다른 길 `other`를 모두 확인한다. 올라온 길을 포함해 각 방향 사이가 45도를 넘는지, 양쪽 모두 실제로 갈 수 있는지 본다. 갈림길 뒤의 굽이에는 장승을 두지 않는다.
- 너럭여울에서 등반을 마치면 오른쪽 성황당 길 가장자리에 장승이 보이고 몸도 오른쪽으로 기울어야 한다. 왼쪽 길에 서서 오른쪽을 가리키면 실패다. 진입 화면과 상공에서 밑동을 대조한다. 두 갈래 중 성황당 길이 더 가깝고 보행 중심선에서 1.5m 이상 떨어져 있어야 한다.
- 장승은 성황당을 향한다. 돌을 쌓는 기도굴과 목적지를 혼동하지 않는다. 돌을 집은 뒤에도 방향과 지물은 유지한다.
- 글판의 화살촉은 다음에 걸을 길로 향하고 지명은 스테이지 마지막 맵을 쓴다. [좌우 이정표 비교](../../../../docs/vistas15/gallery/waymark-type.jpg)처럼 화살촉이 어느 쪽을 향하든 앞면 글씨는 왼쪽에서 오른쪽으로 읽혀야 한다. 뒷면에 글자나 숫자가 비치면 실패다. [글씨 제작](../../../../tools/lettering.py) 뒤에는 감투바위재처럼 긴 지명에서 숫자와 소수점, 리가 분리되는지 확인한다.
- 좌표 검사는 길을 끝까지 걸은 증거가 아니다. 갈림길 전후의 실제 카메라에서 수풀·안개·명암에 가려지지 않는지와 목적지 도달을 따로 확인한다.
