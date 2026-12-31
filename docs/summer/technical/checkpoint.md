# 3스테이지 중간 검수 · 114f067

**이 판본의 아트 착수는 보류했다.** 처음 지적된 시야 5곳은 해결했다. 추가로 높은 곳에서 여우가 미리 노출되고 일부 물가에서 수면이 마른 사면 위로 잘리는 것을 확인했다. 이 두 문제는 후속 검수 대상으로 남겼다.

[수정 전 0e99f5a](https://github.com/batteryhob/saejae-maps/tree/0e99f5a61aa45acbb017561acbf41f0be4e94080) · [시험판 114f067](https://github.com/batteryhob/saejae-maps/tree/114f06700dbb78543b07ea684df06cb0372b4848) · [원래 시야](before/check.json) · [수정 후 71개 판정](checkpoint/check.json) · [재현 명령](../../../tests/summer/README.md)

## 같은 자리에서 본 다섯 곳

Godot 4.7.2, 1280×720. 원래 맵에 있던 관찰 위치와 대상을 고정했다. 수치는 목표까지 남은 거리 중 첫 가림면 뒤에 있는 거리다. 지형과 물체를 통과해야 목표에 닿던 다섯 선이 모두 열렸다. 실제 카메라도 정면과 좌우 12°에서 확인했다. 플레이어 본인이 화면 가운데를 가리는 경우는 별도로 봐야 한다.

|장소와 원래 가림|수정 전|시험판|좌우 비교|
|---|---|---|---|
|G 여우길 굽이 68.51m|![전](before/g_b2-g_fox.png)|![후](checkpoint/g_b2-g_fox.png)|[좌우](checkpoint/g_b2-g_fox-side.png)|
|G 위쪽에서 아래를 본 꼬리 20.81m|![전](before/g_b3-g_fox1.png)|![후](checkpoint/g_b3-g_fox1.png)|[좌우](checkpoint/g_b3-g_fox1-side.png)|
|G 장인 15.63m|![전](before/g_b7-g_artisan.png)|![후](checkpoint/g_b7-g_artisan.png)|[좌우](checkpoint/g_b7-g_artisan-side.png)|
|G 윗길 굽이 36.84m|![전](before/g_b11-g_f7.png)|![후](checkpoint/g_b11-g_f7.png)|[좌우](checkpoint/g_b11-g_f7-side.png)|
|I 절벽 윗선 5.76m|![전](before/i_b6-i_w2.png)|![후](checkpoint/i_b6-i_w2.png)|[좌우](checkpoint/i_b6-i_w2-side.png)|

G 32/32, H 22/22, I 17/17. 보여야 하는 곳과 가려야 하는 곳을 함께 센 값이다. 장인 관찰점의 접지 높이는 6.55cm 바뀌었다. I 절벽은 기본 구도에서 윗선이 잘리며 위 보기 24~25틱에 들어온다. H의 [첫 발판 하나](checkpoint/h_b10-h_w2_p1.png)는 5틱, [다른 발판](checkpoint/h_b8-h_w4_p1.png)은 14~15틱에 들어온다.

## 진행 중 확인한 회귀

- [G 서벽](checkpoint/g-west-rim.json)에서 돌을 든 채 세 번째 발판에 올라 전진 180틱을 넣어도 붙지 못했다. 막힌 그 자리에서 오른쪽 대각선으로 돌리자 9틱에 다시 붙었다. 이어서 정상에 오르고 기도굴까지 1,075.51m를 운반해 저장했다. [실패 후 복귀 입력](../../../tests/summer/recovery/g-west-rim.json)과 처음부터 벽을 향해 각도를 준 패드 시험을 분리했다. 기력, 오르기 판정과 시간 제한은 유지했다.
- [지면 G](checkpoint/g-ground.json) · [H](checkpoint/h-ground.json) · [I](checkpoint/i-ground.json). 12개 벽에서 정상 25개와 발판 12개에 도착했다. 지면 직선 250회 중 4회는 G 기도굴 벽과 발원 바위 셋에 막혔다. 이 네 선은 통과 수에 넣지 않는다. 기도굴 상호작용과 양방향 실제 경로는 별도로 확인했다.
- [실제 패드 33개 계획](checkpoint/paths.json) · [규모와 분기별 비교](checkpoint/scale/SUMMARY.md) · [여울 21곳](checkpoint/ford-crossings.json) · [시험 표적 12곳](checkpoint/combat.json). 패드 시험과 양방향 지형 검사의 표본을 합산하지 않는다.
- [여우 셋과 돌 넷](checkpoint/saves-all.json) · [여우 없이 돌 넷](checkpoint/saves-nofox.json) · [맵 사이 운반](checkpoint/saves-cross.json). 두 번씩 실행을 종료한 뒤 저장 상태가 유지되는지 확인했다.

## 보류 근거

첫 네 길에서는 여우가 가려졌지만 [다른 바닥 전체에 시점을 넓혀 보니](checkpoint/g-tail.txt) 215,026개 중 827개에서 여우 몸의 일부까지 광선이 닿았다. 대부분 먼 높은 곳이다. 실제 첫 플레이에서 발견했다는 뜻은 아니다.

G 하류 g_s4 오른쪽 X 38.60, Z 169.52 부근은 계획 수면보다 바깥 30cm의 마른 땅이 약 37cm 낮다. I의 i_s4도 물가 일부가 비어 있다. 흐름선과 도하가 이어져도 옆 지형이 수면까지 닿는지 따로 검사한다. 실제 낙차, 암벽과 다른 물줄기의 겹침을 분리하고 건너편 마른 땅으로 새는 경우를 우선한다.

실제 초행 관찰, 계절 아트와 실전 적 AI는 이 기록에 없다. 최종 결정권은 사용자에게 있다.

## 물가를 다시 잰 결과

[검사 절차와 재현 도구](../../../tests/summer/shore/README.md) · [구간별 표본 수](checkpoint/shore/totals.json) · [대표 단면 표](checkpoint/shore/coast.csv) · [양방향 충돌과 강변 판정](checkpoint/shore/index.json) · [실제 도하 위치](checkpoint/shore/bank-matches.json)

이 판본의 20개 수로 양안에서 최대 5cm 간격으로 156,895개 표본을 검사했다. 다른 수면과의 겹침, 중간에 높아지는 둑, 폭포와 소, 하천을 가로지르는 끝 단면을 구분했다. 일반 옆면에서 물이 있는 지점과 맞닿은 마른 땅이 계획 수면보다 낮고, 30cm부터 1.5m까지 수면 높이의 절벽 충돌도 없는 사례가 14개 수로의 대표 단면 45개다. 단면 수는 결함의 개수나 길이가 아니다. i_s4 같은 별도 대조 구간도 공개 표에 포함한다.

|G 합류부|H 여울|I 본류|
|---|---|---|
|[![하류 좌우](checkpoint/shore/g-s4.png)](checkpoint/shore/g-s4.png)|[![H 좌안](checkpoint/shore/h-s2.png)](checkpoint/shore/h-s2.png)|[![I 좌안](checkpoint/shore/i-s5.png)](checkpoint/shore/i-s5.png)|
|X 38.61, Z 169.49|X −14.55, Z 18.43|X 48.45, Z 19.94|
|30cm 바깥의 지면이 36.68cm 낮음|15.68cm 낮음|39.99cm 낮음|

[H 소](checkpoint/shore/h-s2-pool.png) · [I 소](checkpoint/shore/i-s5-pool.png) · [I 서쪽](checkpoint/shore/i-s7.png) · [실제 카메라 위치](../../../tests/summer/shore/cameras.json). 표의 좌표는 대표 단면의 물가다. 카메라는 그 근처에서 캐릭터가 설 수 있는 곳에 두었다. 수심이나 단차는 사진만으로 추정하지 않았다.
