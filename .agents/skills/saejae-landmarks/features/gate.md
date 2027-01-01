# 관문과 앞길 석등

## Sub-features

|맵과 관문|기둥·석축 조각|마당·진입로|해금에 필요한 기록|
|---|---|---|---|
|1스테이지 C 송곳니재 일주문|`c_posts`|`c_f13`·`c_f15`·`c_rear`|`climb`|
|2스테이지 F 주흘관|`f_gate`|`f_f10`·`f_rear`|`f_skirt`|
|3스테이지 I 조곡관|`i_gate`|`i_f7`·`i_rear`|`g_trace, h_trace, i_trace`|
|4스테이지 L 조령관|`l_gwan`|`l_gate`·`l_rear`|`l_help, j_story`|
|5스테이지 O 학둥지봉 중층 문루|`o_gate`|`o_f22`·`o_pass`|없음|

[진입 판정](../../../../src/props/gate.gd)은 `Props/BOSS`에 남는다. [문루와 문짝](../../../../gwan/gate.gd)은 `Skin`, [석축](../../../../gwan/wall.gd)은 별도 `piece`다. F·I·L·O의 문루마다 석등 세 쌍, 총 6기를 마주 세운다. 처음에는 모두 켜져 있다.

1스테이지 C의 [골안개](../../../../art/c/pass_mist.gd)는 같은 진입 판정을 받아 안개 세 겹을 걷어낸다. 문짝과 석등은 없고, [두 기둥](../../../../gwan/posts.gd)은 안개가 걷혀도 남는다. [배움과 재방문](../../saejae-integration-qa/features/transition.md)에서 조건 해금과 안개의 재생 상태를 대조한다.

[한글 현판](../../../../gwan/signboard.gd)은 F 주흘관, I 조곡관, L 조령관, O 운학문에 붙인다. 위쪽을 앞으로 45° 기울인다. 현판 바로 아래 마루에 초 세 자루를 세운다. 난간 안에서 접지를 확인하고 길에서 올려다보며 [글자판](../../../../art/shared/inscriptions.png)의 [채색](../../../../gwan/signboard.gdshaderinc)과 불빛을 본다. [서체 출처와 제작 절차](../../../../gwan/README.md)에 따라 재생성한다. C 일주문은 현판이 없다. 앞쪽 [안개](../../../../art/c/pass_mist.gdshader) 한 겹이 기둥 밑동에 걸리고 해금 시 안개가 전부 걷혀야 한다.

## How to get to it (user POV)

C에서는 마지막 굽이에서 맞배지붕과 안개를 보고 등반 후 기둥 사이를 지난다. F·I·L·O에서는 석등 사이로 걸어간다. F·I·L은 조건이 부족한 상태에서 접근해 미완료 안내를 확인한다. O는 해금 조건이 없다. 멀리서 조건을 채우고 문짝 약 27 m 앞까지 다가가면 왼짝부터 안으로 열리고 0.13초 뒤 오른짝이 움직인다. 각각 2.25초 뒤 88°까지 열려야 한다. 보스 입구로 복귀하면 즉시 열린다. 양쪽 석축을 따라 걸어 문을 우회할 수 없는지 본다.

## Driving it with Godot

1. [재생성 기록](../../../../gwan/README.md)의 무채색 원형에서 잰 지붕 단면·기둥 축을 유지한다. 수정이 필요한 부재만 `tools/gwan`에서 고친다. 깃발은 붙이지 않는다. 본체와 경첩 원점의 문짝을 따로 가공해 회전 여유를 본다. C·O의 [원형 기록](../../../../tools/gwan/references.json)과 [공통 안료와 먹선](../../../../gwan/finish.gd)을 대조한다. 아래는 재가공할 때만 쓴다.

```bash
python3 -B tools/gwan/build.py "$run/gate"
python3 -B tools/gwan/doors.py "$run/gate"
python3 -B tools/gwan/ilju.py "$run/gate"
python3 -B tools/gwan/summit.py "$run/gate"
```

2. `*-clay.glb`는 비교용이다. 채택한 `gwan.glb`, `doors.glb`, `ilju.glb`, `summit.glb`를 게임 경로에 반영한 뒤 다시 Launch한다. [외형](../../../../art/f/BOSS.tscn)과 [석축 조각](../../../../pieces/f/f_gate.tscn)은 `wall.gd`의 `FIT`를 공유한다. `x/18`이 균등 배율, `y,z`는 높이와 앞뒤 보정이다. [빈 외형](../../../../art/f/f_gate.tscn)은 석축의 회색 중복 표시를 막는다.
3. [석등 배치표](../../../../seokdeung/avenue.gd)의 `ROWS`는 관문에서 오른쪽 x, 다가오는 방향 z, 가까운 쌍부터 좌·우 순서다. 각 쌍의 연결선이 굽은 길의 중심선을 순서대로 가로지르는지 [배치 검사](../../../../gwan/test_gate.gd)의 `_check_lamps`에서 본다. 좌우 거리와 `skew`는 굽이를 따라 배치를 비교할 관측값이다. 관문 축에 맞추려고 길 밖으로 밀지 않는다. 기단마다 실제 지면을 재고 석등은 수직으로 세운다. `FOOT` 반경 0.95 m의 낮은 식생과 [창의 촛불](fire.md)을 확인한다.

```bash
python3 "$qa" drive "$run" gwan/test_gate.gd l
python3 "$qa" drive "$run" gwan/test_gate.gd f i l o
python3 "$qa" drive "$run" tests/vistas15/pass_mist.gd
python3 "$qa" capture "$run" tests/vistas15/endpoints.json co
python3 "$qa" capture "$run" tests/vistas15/thresholds.json cfilo
python3 "$qa" capture "$run" tests/vistas15/inscriptions.json cfilo
python3 "$qa" drive "$run" tests/vistas15/cross_sections.gd '{output}/width.json' fil
python3 "$qa" drive "$run" tests/vistas15/gate_walk.gd
python3 -B tests/winter/run.py tests/winter/o/stone2.json --stage 5 --pad --partial --out "$run/evidence/o-stone2" --source "$run/work/project"
python3 "$qa" capture "$run" tests/vistas15/approaches.json fil
python3 "$qa" capture "$run" tests/vistas15/gates.json fi
python3 "$qa" capture "$run" .agents/skills/saejae-integration-qa/references/gate-l.json l
python3 -B tests/vistas15/eaves.py --negative
```

## Gotchas

- [문 앞과 건너편](../../../../docs/vistas15/gallery/thresholds.jpg)을 같이 본다. 석축의 양끝은 산에 물리고 회전하는 문짝과 주초 사이는 평평해야 한다. 길 뒤가 트여야 하므로 [출구 경계](../../../../src/geo/pass_limit.gd)를 불투명한 바위로 대신하지 않는다.
- O는 [석축 앞면과 산의 접점](../../../../docs/vistas15/gallery/summit-open.jpg)을 함께 본다. `gwan/test_gate.gd o`는 34 m 앞에서 좌우 석축 하단의 시야와 나무 뿌리를, `gate_walk.gd`는 양옆 능선의 두께와 문 너머 길을 검사한다. `o_f22`를 바꾸면 `o_gate` 받침과 고정 높이 식생을 다시 앉히고 접지 음영을 갱신한다. [배치 검수](../../saejae-environment-art/features/stands.md)를 따른다.
- 통로 폭을 바꾸면 `passage_width()`와 [길 채색](../../../../art/shared/season/grove.gd)을 대조한다. 주흘관 건너편은 넓은 터이므로 `art/f/BOSS.tscn`의 `tracks`로 길을 그린다. 학둥지봉은 홍예 10.80 m, 진입 판정 11 m, 아래·위층 가로보 밑까지 3.67 m와 3.30 m다.

- `gwan/test_gate.gd`에서 F·I·L의 `shut -> open`과 O의 `open on approach`를 구분한다. 네 곳 모두 `boss_reached x1`과 `lanterns 6`을 확인한다. 문짝 자체에는 충돌이 없다. 잠겼을 때의 안내와 진입은 홍예를 덮는 트리거가 맡는다. 석축은 몸과 카메라를 막아야 한다. [보행 검사](../../../../tests/vistas15/gate_walk.gd)의 `signals=1`, `wall=0`, `air=0`과 열린 각도를 확인한다. `Journey.mark`로 기록을 넣은 검사는 실제 퀘스트 완주나 저장 검증으로 보고하지 않는다.
- `open`은 해금 상태다. 문짝 동작은 `BOSS` 원점과의 거리가 `APPROACH + _threshold()` 이내여야 시작한다. `approaches.json`의 여섯 장은 각 맵의 `approach`에서 `shut`·`left=0`, `entry`에서 `open`·`left=88`인지 맵별 JSON과 그림으로 대조한다. `gates.json`은 F·I만 복귀 구도가 있다. L은 [보조 구도](../../saejae-integration-qa/references/gate-l.json)의 `b17`과 `arch`로 석축 하단과 홍예의 여유를 확인한다. 복귀는 보행·진입 검사와 실제 입구에서 따로 확인한다.
- 조령관이 묻히면 `l_sill`, `l_r_f16`, 열린 문짝 하단과 [통로 단면](../../../../tests/vistas15/cross_sections.gd)을 먼저 확인한다. `cross_sections.gd`는 단면을 기록한다. 접지 합격은 `test_gate.gd`의 `_check_yard`가 검사하는 석축 앞뒤 밑면, 문짝 하단과 지면 간격 0.2 m 이내, 마당 최소 폭 `half × 1.85` 이상까지 확인한다. 배율을 키우면 폭 13 m인 트리거 밖으로 틈이 생길 수 있다. `l_gate` 우측 폭·경사를 바꾸면 60 m 밖 물골도 달라진다. 지형과 수계를 함께 확인하기 전에는 마당을 임의로 넓히지 않는다.
