# 3스테이지 실제 Godot 화면

[검사한 개발판](https://github.com/batteryhob/saejae-maps/tree/0f4ebd1b6dd8baec6871824fbae91e3ace676202) · [수계와 배치](water.md) · [원래 카메라 판정](before/check.json) · [같은 시점의 재검사](after/check.json)

Godot 4.7.2에서 아트 없이 촬영했다. 화면의 회색 캐릭터와 물, 암석은 지형·충돌·시야를 확인하는 대역이다. 위에서 내려다본 정사영은 위쪽이 북쪽(−Z)이다. 이미지를 누르면 원본으로 볼 수 있다.

## G · 물안개골

![G 동쪽 폭포를 향한 플레이 시점](shots/g-east.png)

|전역 정사영|높낮이를 보여 주는 사선 시점|
|---|---|
|![G 북쪽 기준](shots/g-north.png)|![G 사선](shots/g-sides.png)|

[입구](shots/g_entry.png) · [굽이](shots/g-bend.png) · [합류](shots/g-merge.png) · [상류](shots/g-upstream.png) · [하구](shots/g-mouth.png) · [기복](shots/g-relief.png)

## H · 층층폭포

![H 서쪽에서 올려다본 폭포](shots/h-west.png)

|전역 정사영|높낮이를 보여 주는 사선 시점|
|---|---|
|![H 북쪽 기준](shots/h-north.png)|![H 사선](shots/h-sides.png)|

[입구](shots/h_entry.png) · [아랫폭포](shots/h-lower.png) · [첫 폭포](shots/h-water0.png) · [여울](shots/h-water8.png) · [기복](shots/h-relief.png)

## I · 용추물목

![I 폭포 앞에서 본 플레이 시점](shots/i-water0.png)

|전역 정사영|높낮이를 보여 주는 사선 시점|
|---|---|
|![I 북쪽 기준](shots/i-north.png)|![I 사선](shots/i-sides.png)|

[입구](shots/i_entry.png) · [옆 계곡](shots/i-side.png) · [물목](shots/i-water5.png) · [폭포 옆](shots/i-water9.png) · [기복](shots/i-relief.png)

## 처음 지적된 다섯 시야

[기준판 0e99f5a](https://github.com/batteryhob/saejae-maps/tree/0e99f5a61aa45acbb017561acbf41f0be4e94080)의 관찰 XZ와 목표를 유지했다. 수치는 목표에서 처음 맞은 가림면까지의 거리다. 물체를 관통해야 목표에 닿던 다섯 곳 모두 0m가 됐다. G 장인 관찰점의 접지 높이는 약 6.55cm 바뀌었다.

|관찰 방향|수정 전|수정 후|±12° 보조 시점|
|---|---|---|---|
|G 여우길 굽이 68.51m → 0|![전](before/g_b2-g_fox.png)|![후](after/g_b2-g_fox.png)|[측면](after/g_b2-g_fox-side.png)|
|G 위쪽에서 내려다본 꼬리 20.81m → 0|![전](before/g_b3-g_fox1.png)|![후](after/g_b3-g_fox1.png)|[측면](after/g_b3-g_fox1-side.png)|
|G 장인 15.63m → 0|![전](before/g_b7-g_artisan.png)|![후](after/g_b7-g_artisan.png)|[측면](after/g_b7-g_artisan-side.png)|
|G 윗길 36.84m → 0|![전](before/g_b11-g_f7.png)|![후](after/g_b11-g_f7.png)|[측면](after/g_b11-g_f7-side.png)|
|I 동벽 윗선 5.76m → 0|![전](before/i_b6-i_w2.png)|![후](after/i_b6-i_w2.png)|[측면](after/i_b6-i_w2-side.png)|

- G에서 처음 보이는 것은 여우길 굽이다. 꼬리는 더 올라가 돌아볼 때 나타난다. 정중앙에 두면 캐릭터 머리와 겹쳐 옆으로 돌려 봐야 한다. [별도 215,026개 시점](after/g-tail.txt) 중 여우길과 인접한 두 골을 제외한 바닥에서 꼬리가 보인 시점은 0개다. 지면 격자 변을 통과한 광선 1개는 경로가 지면에 30cm 넘게 묻혀 시야에서 제외했다.
- H는 [첫 발판 하나](after/h_b10-h_w2_p1.png)가 위 보기 5틱, [다른 발판](after/h_b8-h_w4_p1.png)이 14~15틱에 들어왔다. I 동벽 윗선은 위 보기 24~25틱에 들어왔다. 60틱이 1초다. 카메라를 들지 않은 상태에서 모든 발판이 보인다는 뜻은 아니다.

## 보행과 복귀

|대상|수정 전|수정 후|
|---|---|---|
|G 동벽 접근 경사|![전](before/g-foot.png)|![후](after/g-foot.png)|
|G 하구 안전 바위|![전](before/g-out.png)|![후](after/g-out.png)|
|H 아래쪽 복귀 방향|![전](before/h-out.png)|![후](after/h-out.png)|
|I 남쪽 급류 상단|![전](before/i-out.png)|![후](after/i-out.png)|
|I 동쪽 고립 지점|![전](before/i-pit.png)|![후](after/i-pit.png)|

G 동벽의 카메라는 경사를 낮춘 만큼 접지 높이를 조정했다. G와 I 하구의 바위는 물을 통과시키고 캐릭터의 일방 낙하를 막는다. 바위 바로 아래에서 옆을 보면 화면 대부분이 바위로 차는 각도가 있다.

## 물가 6곳

[중간 검수판 114f067](checkpoint.md)과 [강변을 보강한 판](after/shore/cameras.json)을 같은 수평 좌표와 각도로 찍었다. 발 높이는 해당 판의 지면을 따른다.

|구간|보강 전|보강 후|
|---|---|---|
|G 본류|![전](checkpoint/shore/g-s4.png)|![후](after/shore/g-s4.png)|
|H 여울|![전](checkpoint/shore/h-s2.png)|![후](after/shore/h-s2.png)|
|H 폭포 아래 소|![전](checkpoint/shore/h-s2-pool.png)|![후](after/shore/h-s2-pool.png)|
|I 지류|![전](checkpoint/shore/i-s5.png)|![후](after/shore/i-s5.png)|
|I 폭포 아래 소|![전](checkpoint/shore/i-s5-pool.png)|![후](after/shore/i-s5-pool.png)|
|I 하류|![전](checkpoint/shore/i-s7.png)|![후](after/shore/i-s7.png)|
