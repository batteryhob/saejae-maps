# 문경새재 · 봄, 첫 관문까지

**아트 투입 보류** · [여섯 맵 재검수](../reaudit/README.md)

[검수한 게임 코드](https://github.com/batteryhob/saejae-maps/tree/d6506a92a0008978904ea79b8d3f0383f2148d34) · [판정과 인계](handoff.md) · [검수 과정](review.md) · [패드로 걸은 길](travel/README.md)

사진은 Godot 4.7.2 그레이박스 원본이다. 첫 사진은 플레이 중 도달한 위치를 바탕으로 정지한 뒤 게임 카메라의 방향을 돌려 찍었다. 진행 장면은 플레이어의 입력을 재생하며 촬영했다. 상공도와 사선도만 외부 직교 카메라를 썼다. 설계도에는 주요 발견 위치가 표시된다.

|맵|주벽 상승|첫 사진|다른 각도|
|---|---:|---|---|
|너럭여울|약 71.9m|[조망](views/d-vista.png)|[입구](views/d-run-d_entry.png) · [위 보기](views/d-run-d_w1_hang_up.png) · [정북](views/d-north.png) · [사선](views/d-sides.png) · [동선](views/d-network.svg)|
|겹굽이벼랑|약 95.5m|[조망](views/e-vista.png)|[입구](views/e-run-de_in.png) · [위 보기](views/e-run-w1_base_up.png) · [정북](views/e-north.png) · [사선](views/e-sides.png) · [동선](views/e-network.svg)|
|감투바위재|약 105.2m|[조망](views/f-vista.png)|[입구](views/f-run-f_entry.png) · [위 보기](views/f-run-f_w1_hang_up.png) · [정북](views/f-north.png) · [사선](views/f-sides.png) · [동선](views/f-network.svg)|

## 01 너럭여울

두 물길 사이로 보이는 등성이를 따라 물벼랑을 찾는다. 서쪽 지류로 돌아오면 건너온 길을 다른 높이에서 볼 수 있다.

![너럭여울의 조망](views/d-vista.png)

조망 사진은 게임 좌표 (88.3, 86.6, 2.3)에서 찍었다. [정지 시점](views/d-vista.json) · [주행 시점과 틱](views/d-run.json) · [설계 근거](../map-d.md) · [실제 이동과 재시험](travel/d.md)

|입구에서 본 길|주벽에서 위 보기|
|---|---|
|![입구](views/d-run-d_entry.png)|![위 보기](views/d-run-d_w1_hang_up.png)|

[첫 여울](views/d-run-d_ford1.png) → [둘째 여울](views/d-run-d_ford2.png) → [벽 앞](views/d-run-d_w1_base.png) → [벽 정상](views/d-run-d_w1_rim.png) → [기도굴](views/d-run-d_cave.png) → [다음 길](views/d-run-d_exit.png)

![너럭여울 정북 상공도](views/d-north.png)

[남측 사선](views/d-relief.png) · [남서측 사선](views/d-sides.png) · [카메라와 지도 범위](views/d-ortho.json)

![너럭여울 설계도](views/d-network.svg)


## 02 겹굽이벼랑

겹친 산자락 뒤에서 주벽이 나타난다. 정상에 서서 시점을 아래로 내리면 조금 전까지 가려져 있던 곁골이 드러난다.

![겹굽이벼랑의 조망](views/e-vista.png)

조망 사진은 게임 좌표 (-22.8, 104.9, 7.1)에서 찍었다. [정지 시점](views/e-vista.json) · [주행 시점과 틱](views/e-run.json) · [설계 근거](../map-e.md) · [실제 이동과 재시험](travel/e.md)

|입구에서 본 길|주벽에서 위 보기|
|---|---|
|![입구](views/e-run-de_in.png)|![위 보기](views/e-run-w1_base_up.png)|

[첫 굽이](views/e-run-turn_1.png) → [둘째 굽이](views/e-run-turn_2.png) → [벽 앞](views/e-run-w1_base.png) → [벽 정상](views/e-run-w1_rim.png) → [능선](views/e-run-ridge.png) → [다음 길](views/e-run-ef_mouth.png)

![겹굽이벼랑 정북 상공도](views/e-north.png)

[남측 사선](views/e-relief.png) · [남서측 사선](views/e-sides.png) · [카메라와 지도 범위](views/e-ortho.json)

![겹굽이벼랑 설계도](views/e-network.svg)


## 03 감투바위재

주벽을 타거나 동쪽으로 감아 오른다. 두 길이 합쳐진 고개에 치마가 있고, 내려가 다리를 건너면 1관에 닿는다.

![감투바위재의 조망](views/f-vista.png)

조망 사진은 게임 좌표 (64.1, 104.5, -236.7)에서 찍었다. [정지 시점](views/f-vista.json) · [주행 시점과 틱](views/f-run.json) · [설계 근거](../map-f.md) · [실제 이동과 재시험](travel/f.md)

|입구에서 본 길|주벽에서 위 보기|
|---|---|
|![입구](views/f-run-f_entry.png)|![위 보기](views/f-run-f_w1_hang_up.png)|

[첫 갈림](views/f-run-f_fork_approach.png) → [벽 앞](views/f-run-f_w1_base.png) → [벽 정상](views/f-run-f_w1_rim.png) → [고갯목](views/f-run-f_pass.png) → [치마 접근](views/f-run-tick_00012571.png) → [닫힌 문](views/f-run-f_gate_shut.png) → [치마 앞](views/f-run-f_skirt_return.png) → [획득 후](views/f-run-f_skirt_taken.png) → [다리](views/f-run-f_bridge_start_2.png) → [열린 문](views/f-run-f_gate_open.png)

![감투바위재 정북 상공도](views/f-north.png)

[남측 사선](views/f-relief.png) · [남서측 사선](views/f-sides.png) · [카메라와 지도 범위](views/f-ortho.json)

![감투바위재 설계도](views/f-network.svg)

## 도면을 읽을 때

진한 녹색은 주 등반 경로에 포함된 길이고 갈색은 걸어서 돌아올 수 있는 길이다. 보라색 점선은 나머지 연결로다. 같은 구간이 여러 경로에 쓰이면 주 등반 경로부터 그린다. 색이 없는 비탈이 모두 막혀 있다는 뜻은 아니다. 돌이나 바위가 가운데 있으면 실제로 걸은 길은 선의 옆으로 벗어난다.

세 맵의 높이는 각 맵의 로컬 좌표다. 주벽 수치는 시작과 정상에서 측정한 상승량을 반올림했다. 각 맵의 최고점이나 실제 문경새재의 해발고도로 해석하지 않는다.
