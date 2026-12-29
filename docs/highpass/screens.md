# 플레이 시점과 상공도

[검수 요약](README.md) · [4스테이지 한 장](stage4.jpg) · [5스테이지 한 장](stage5.jpg) · [같은 축척으로 15개 맵 비교](space.png)

Godot 4.7.2에서 촬영한 회색 지형이다. 왼쪽은 플레이어 카메라, 오른쪽은 지형을 보기 위한 사선 상공이다. 흰 길은 실제 지면이고 검은 기둥과 회색 상자는 전투·상호작용 대역이다. 아트 브랜치의 나무·풀·바위·재질을 불러오지 않았다.

## 4스테이지

[![가을 세 맵의 플레이 시점과 사선 상공](stage4.jpg)](stage4.jpg)

- **J 억새너울**. 어귀를 감싸는 산 너머로 층진 비탈이 하나씩 보인다. [셋째 벽의 첫 턱](shots/j-b7-w3_p1.png)을 찾는 구도에서는 시야 중앙을 비워 둔다.
- **K 가랑잎골**. 양쪽 골 사이로 칼등이 드러난다. [둘째 벽의 턱](shots/k-b7-w2_p5.png)과 마른 폭포를 구분한다. 골바닥 같은 위치에서 [지면을 볼 때](shots/k-b10-l2.png)와 [57.5° 위를 볼 때](shots/k-b10-up.png) 위쪽 다리가 다르게 읽힌다. 최초 표식은 실제 착지면보다 0.51 m 높아 정지 화면은 착지 높이로 다시 찍었다. 광선 검사에는 원래 표식을 유지했다.
- **L 노을고개**. 동쪽에서 서쪽으로 넘는 능선이다. [마른 못 방향의 벽](shots/l-b8-w3_p4.png)과 [두 봉우리 사이 3관](shots/l-b17-BOSS.png)을 확인할 수 있다. 서쪽 원경과 고갯마루는 하늘을 열어 뒀다.

## 5스테이지

[![겨울 세 맵의 플레이 시점과 사선 상공](stage5.jpg)](stage5.jpg)

- **M 공깃돌골**. 말발굽 모양 산 안쪽을 되돌아보는 구도다. [큰 벽 진입](shots/m-b5-w1.png)과 [공깃돌 몸통](shots/m-rock6.png)을 시선 기준으로 쓴다.
- **N 윷가락봉**. [봉우리 네 개 사이 틈](shots/n-b7-w3.png)에서 다음 벽으로 갈지 바깥 둘레로 갈지 고른다. [지나온 골](shots/n-b8-a1.png)도 높은 길에서 다시 볼 수 있다.
- **O 학둥지봉**. 봉우리 바깥을 감으며 [다음 암벽](shots/o-b6-w10.png)을 보는 길과 [두 번째 돌 쪽으로 내려다보는 자리](shots/o-b17-stone2.png)가 갈린다. 구름바다의 색과 효과는 확인하지 않았다.

## 원본 화면

입구는 맵 진입 후 전진 입력을 준 화면이다. 대표 조망은 플레이어를 관찰 위치에 세우고 접지한 뒤 촬영한 정지 화면이다. 연속 주행은 [패드 재생](verification.md)에서 별도로 확인한다. 정북도는 HUD와 거리 안개를 끈 1,440×1,440 직교 카메라이며 위가 북쪽(−Z)이다. 개별 정북도의 축척은 다르다.

|맵|전진|대표 조망|정북|기복|사선|실제 카메라와 파일 지문|
|---|---|---|---|---|---|---|
|J|[입구](shots/j-step.png)|[플레이](shots/j-b6-f1.png)|[위](shots/j-north.png)|[고저](shots/j-relief.png)|[사선](shots/j-sides.png)|[좌표 등](qa/j-cameras.json)|
|K|[입구](shots/k-step.png)|[플레이](shots/k-b8-w5_p4.png)|[위](shots/k-north.png)|[고저](shots/k-relief.png)|[사선](shots/k-sides.png)|[좌표 등](qa/k-cameras.json)|
|L|[입구](shots/l-step.png)|[플레이](shots/l-b20-a2.png)|[위](shots/l-north.png)|[고저](shots/l-relief.png)|[사선](shots/l-sides.png)|[좌표 등](qa/l-cameras.json)|
|M|[입구](shots/m-step.png)|[플레이](shots/m-b11-a1.png)|[위](shots/m-north.png)|[고저](shots/m-relief.png)|[사선](shots/m-sides.png)|[좌표 등](qa/m-cameras.json)|
|N|[입구](shots/n-step.png)|[플레이](shots/n-b11-a5.png)|[위](shots/n-north.png)|[고저](shots/n-relief.png)|[사선](shots/n-sides.png)|[좌표 등](qa/n-cameras.json)|
|O|[입구](shots/o-step.png)|[플레이](shots/o-b13-p8.png)|[위](shots/o-north.png)|[고저](shots/o-relief.png)|[사선](shots/o-sides.png)|[좌표 등](qa/o-cameras.json)|

## 아트 배치 여유와 시야

[배치 검사기](../../tests/hydro/placement.gd)가 8 m 격자에서 지면과 보호 조건을 조회했다. 저층 식생·암반·나무 열은 허용된 표본 수다. 한 자리가 여럿에 포함될 수 있고 실제로 놓을 개수는 아니다. 수관이 자란 뒤, 눈이 쌓인 뒤의 가림은 따로 확인해야 한다.

|맵|검사 칸|저층 식생|암반|나무|광선 조건 일치|기본 각도에서 보임|시점 상하 조정 필요|
|---|---:|---:|---:|---:|---:|---:|---:|
|J|[5,494](qa/j-sites.json)|1,834|1,431|419|[30/30](qa/j-sight.json)|8|4|
|K|[5,580](qa/k-sites.json)|1,026|735|198|[50/50](qa/k-sight.json)|18|7|
|L|[5,568](qa/l-sites.json)|1,121|790|304|[26/26](qa/l-sight.json)|7|8|
|M|[5,550](qa/m-sites.json)|1,684|1,203|231|[25/25](qa/m-sight.json)|6|7|
|N|[5,472](qa/n-sites.json)|1,190|788|233|[36/36](qa/n-sight.json)|4|7|
|O|[5,625](qa/o-sites.json)|967|554|322|[59/59](qa/o-sight.json)|18|21|
|합계|33,289|7,822|5,501|1,707|226/226|61|54|

보일 대상 115곳과 가릴 대상 111곳을 구분했다. 기본 각도는 목표를 향해 좌우 방향을 맞춘 뒤의 값이다. 보호 구역과의 충돌, 배치 누수, 발차기 65개 경로의 325개 표본에서 발생한 오류는 모두 0이다. O에서는 보일 39곳 중 21곳에서 위나 아래를 봐야 한다. 안내 없이 다음 턱을 찾을 수 있는지는 초행에서 확인할 항목이다.
