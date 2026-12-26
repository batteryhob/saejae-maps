# 첫 갈림길에서 무엇이 보이고, 왜 옆길로 갈까

> 이 문서의 ‘현재’와 비교 측정치는 [839af67](https://github.com/batteryhob/saejae-maps/tree/839af67fee2f2861724d80b72aeb6e24e0fd32ca)의 작업 기록이다. [해당 판의 입력](https://github.com/batteryhob/saejae-maps/tree/839af67fee2f2861724d80b72aeb6e24e0fd32ca/tests/plans)으로 재현한다. 도래골 곶감과 송곳니재 암릉의 후속 수정은 [아트 인계 검수](art-handoff.md)에 있다.

세 맵에서 한 곳씩 정해 **갈림 전, 방향을 튼 직후, 목적지, 본길 복귀**를 이어서 검수했다. 아래 화면은 Godot에서 캐릭터가 입구부터 달리고 시점을 바꾸며 찍은 것이다. 이전 판은 `eda5eba`다. 플레이 화면을 누르면 1280×720 원본이 열린다. ZIP을 풀고 `docs/compare.html`을 열면 같은 크기로 전환해 볼 수 있다.

|맵|본길에서 눈에 들어와야 하는 것|먼저 들러 볼 이유|위에서 보기|
|---|---|---|---|
|[감돌벼루](map-a-build.md)|기둥 왼쪽의 벽 밑동과 물 자국|더 낮은 난간벽을 올라 장인 만나기|[상공](views/a-north.png) · [동선](views/a-network.png)|
|[도래골](map-b-build.md)|오른쪽으로 꺾이는 선반과 그 뒤 오르막|곶감을 줍고 좁은 길로 새밭재에 다시 붙기|[상공](views/b-north.png) · [동선](views/b-network.png)|
|[송곳니재](map-c-build.md)|턱밑마당 왼편으로 올라가는 밝은 바닥|마당 앞에서 서쪽 골로 먼저 가거나 내려와 마당 쪽을 택하기|[상공](views/c-north.png) · [동선](views/c-network.png)|

**세 곁길을 모두 지나쳐도 산군전 입구까지 갈 수 있다.** [긴 벽으로 가는 길](../tests/plans/high-left.json)과 [다른 길](../tests/plans/gate-right.json)에서 각각 입구 신호를 한 번 받았다. [매 틱 확인한 바닥과 벽](evidence/optional.json)에 `a_f23`, `a_w6`, `b_f10`, `b_f20`, `c_f24`가 한 번도 기록되지 않았다. [돌 네 개를 모으는 경로](../tests/plans/stones-loop.json)도 마찬가지였다. 장인은 다른 길로도 만날 수 있다.

안내 화살표, 강제 카메라 회전, 새 보상은 넣지 않았다. 여우, 소원성취돌과 안개 규칙은 [별도 기록](discovery.md)에 있다.

## 감돌벼루에서 어느 벽을 탈까

갈림 **20 m 전**이다. 왼쪽 마른폭포 소에는 발치까지 이어지는 어두운 물 자국과 낮은 돌출부가 있다. 그 위로 오르면 먹금틈을 지나 장인을 만난다. 가운데 선 바위 기둥 오른쪽으로 계속 가면 큰벼루가 나온다. 두 벽의 전체 높이는 카메라를 더 올려야 비교할 수 있다.

|이전 · 왼쪽 바위에 가려진 발치|현재 · 물 자국 아래까지 이어진 바닥|
|---|---|
|[![이전 감돌벼루 접근](views/a-way-approach-old.png)](views/a-way-approach-old.png)|[![현재 감돌벼루 접근](views/a-way-approach.png)](views/a-way-approach.png)|
|[![이전 감돌벼루 선택 직전](views/a-way-choice-old.png)](views/a-way-choice-old.png)|[![현재 감돌벼루 선택 직전](views/a-way-choice.png)](views/a-way-choice.png)|

위 두 줄은 출발 후 각각 93.54 m, 102.34 m 지점이다. 갈라지는 곳까지 걸은 거리는 각각 20.00 m, 11.20 m다. 위치와 시점이 일치하는 순간을 골랐다. 플레이어 위치의 기록상 차이는 약 1 mm 이내다.

[왼쪽으로 돌기](views/a-way-branch.png) → [난간벽 올려다보기](views/a-way-reveal.png) → [정상](views/a-way-top.png) → [장인](views/a-way-reward.png) → [고갯길 합류](views/a-way-rejoin.png) · [상공](views/a-north.png) · [길 전체](views/a-network.png)

**검수 결과**　[입구에서 시작한 입력](../tests/plans/sight-a.json)으로 약 36 m의 난간벽을 올라 장인과 상호작용하고 고갯길까지 360.33 m를 이동했다. [별도 왕복](../tests/plans/gravel-a.json)에서는 벼루 밑길을 양방향으로 달린 뒤 낮아진 자갈밭을 가로질러 소에 들어갔다가 나왔다. 구간을 합해 459.07 m였다.

### 어느 부분을 손봤을 때 효과가 났나

같은 갈림 앞에서 카메라를 고정하고 벽 밑동을 따라 18점을 쟀다. 아래 폭은 1280×720 화면에서 보이는 표본 양 끝의 간격이다. 오른쪽 두 열은 골의 서로 다른 두 단면 위 25 cm에 놓은 표본 수다. 벽의 실제 폭이나 사람들이 길을 알아본 비율과는 다르다.

|H-08 시험 · 관찰 위치 (−55, −21)|화면상 간격|골 중간|골 안쪽|
|---|---:|---:|---:|
|기존판|24 px|2/5|0/5|
|바위 동쪽 면을 세우고 골 서쪽을 10 m까지 열어 자갈밭 끝을 낮춤|87 px|5/5|1/5|
|자갈밭의 두 점을 더 낮춤|87 px|5/5|1/5|
|골 서쪽만 11 m로 더 확장|74 px|4/5|0/5|
|**골 서쪽과 본길 왼편 사이 모서리까지 정리**|**153 px**|**5/5**|**5/5**|

자갈밭만 낮춰도 시선을 막던 지점은 2 cm도 움직이지 않았다. 골 서쪽만 더 넓힌 안도 버렸다. 마지막 안은 벼루 밑길의 왼쪽 가장자리가 소와 만나도록 했다. 장인을 가리는 능선, 본길 중심선, 두 등반벽의 높이와 발판은 유지했다. 굽이에서 장인의 위치까지 시선은 계속 막혀 있다.

## 도래골에서 곶감을 챙기고 어디로 돌아갈까

가운데 바위의 **왼쪽은 넓은 본길, 오른쪽은 좁은 오르막**이다. 오른쪽으로 더 돌아보면 곶감이 있는 밑턱이 나온다. 바위에 막힌 것처럼 보이던 오른쪽에 새밭재로 올라가는 길을 냈다.

|이전 · 바위 오른쪽이 닫혀 보인다|현재 · 두 오르막과 밑턱이 나뉜다|
|---|---|
|[![이전 본길](views/b-way-choice-old.png)](views/b-way-choice-old.png)|[![현재 본길](views/b-way-choice.png)](views/b-way-choice.png)|
|[![이전 오른쪽 선반](views/b-way-branch-old.png)](views/b-way-branch-old.png)|[![현재 오른쪽 선반](views/b-way-branch.png)](views/b-way-branch.png)|

감돌벼루 쪽 입구부터 401.80 m, 410.98 m 지점이다. 첫 사진보다 조금 전(x 77, z −183)에 선반 어귀를 가로지르는 5점 중 보이는 점이 1개에서 5개로 늘었다. 돌아선 자리(x 85.11, z −192.05)에서 곶감까지의 가림이 풀린다. 곶감은 **화면 가운데보다 약간 오른쪽, 낮은 바위 옆의 아주 작은 점**이다. [조금 더 다가간 모습](views/b-way-reveal.png)과 [줍기 직전](views/b-way-reward.png)도 비교했다. 앞 굽이에서 돌이나 곶감의 위치가 미리 드러나지는 않는다.

### 같은 곶감에서 두 번 돌아오기

- [기존 길](../tests/plans/sight-b.json)로 돌아설 때는 [선반](views/b-way-back.png)에서 [어귀](views/b-way-rejoin.png)를 되짚어 [본길](views/b-way-ahead.png)에 이른다. 입구부터 마지막 촬영점까지 505.35 m다.
- [새 귀로](../tests/plans/side-b.json)도 [곶감 자리](views/b-side-post.png)에서 [일부 구간을 되짚는다](views/b-side-turn.png). 선반 어귀에서 [좁은 길](views/b-side-base.png) → [오르막](views/b-side-ramp.png) → [굽이](views/b-side-crest.png) → [마지막 턱](views/b-side-lip.png) → [새밭재 어귀](views/b-side-arrival.png) → [본길](views/b-side-main.png)까지 총 510.83 m다. 두 입력의 끝점은 다르다.

[상공](views/b-north.png) · [길 전체](views/b-network.png) · [참고한 지형과 시험한 치수](map-b-build.md)

처음에는 중앙으로 달리면 올라갔지만 좌우 0.5 m와 1 m에서 걸렸다. 굽이 두 점과 폭을 바꾸고 같은 [다섯 줄을 돌과 함께 왕복](evidence/slope.json)했다. 10번 모두 발이 지면에서 떨어지지 않았고 돌을 유지했다. 중심선의 접지 각도는 최대 32.7°, 왼쪽에서는 최대 40.5°였다. 아트용 충돌로 교체할 때 x 96, z −216.5의 왼쪽 비탈을 다시 확인한다.

직진으로 굽이를 생략할 수 있는지도 살폈다. x 75, z −154에서 정북부터 동쪽 20°까지 0.5° 간격으로 [41번 직진](evidence/headings.json)한 결과 새밭재 마당에 도착한 경우는 없었다. 출발점과 각도를 고정했으며 다른 방향이나 점프는 이 검사에 포함하지 않았다.

## 송곳니재에서 마당으로 갈까, 서쪽 골로 빠질까

오른쪽 넓은 자리는 턱밑마당이다. **왼쪽 사면이 끝나는 곳의 밝은 바닥**이 뒤로 이어지면 마당에 들어가기 전에 서쪽 골을 고를 수 있다. 카메라를 들면 그 굽이 위로 뾰족한 암릉이 보인다.

|이전 · 왼쪽 모서리에 끊기는 바닥|현재 · 왼쪽으로 올라가는 바닥|
|---|---|
|[![이전 모서리](views/c-fork-early-old.png)](views/c-fork-early-old.png)|[![현재 모서리](views/c-fork-early.png)](views/c-fork-early.png)|
|[![이전 갈림](views/c-fork-fork-old.png)](views/c-fork-fork-old.png)|[![현재 갈림](views/c-fork-fork.png)](views/c-fork-fork.png)|
|[![이전 올려다보기](views/c-way-up-old.png)](views/c-way-up-old.png)|[![현재 올려다보기](views/c-way-up.png)](views/c-way-up.png)|

위의 입력 사진과 별도로 두 자리에 카메라를 고정하고 비교했다. 입구부터 약 173 m를 온 부근(x 18.25, z −130.26)에서 가까운 쪽은 2/5 → 5/5, 안쪽은 0/5 → 3/5로 바뀌었다. 다음 굽이(x 25, z −146.2)에서는 4/5 → 5/5, 1/5 → 5/5였다. **올려다보면 큰 봉우리 윤곽이 먼저 보이고 작은 봉우리는 뒷산과 겹친다.** 둘을 분명히 구분해야 길을 찾는 구성은 피했다.

[들머리](views/c-way-choice.png) → [갈림](views/c-way-branch.png) → [서쪽으로](views/c-way-reveal.png) → [덧니벽](views/c-way-wall.png) → [윗길의 곶감](views/c-way-reward.png) → [합류](views/c-way-rejoin.png) · [상공](views/c-north.png) · [길 전체](views/c-network.png)

- [첫 이동](../tests/plans/sight-c.json)에서는 도래골 쪽 입구부터 230.30 m 지점에서 서쪽 골에 닿았다. 보상은 갈림 바로 뒤에 없다. 덧니벽을 올라 499.28 m 부근에서 곶감을 챙기고 761.87 m 지점에서 윗길에 합류했다.
- [돌아오는 이동](../tests/plans/fork-c.json)에서는 [서쪽 골](views/c-fork-west.png)에서 [돌아본 틈](views/c-fork-back.png)으로 [내려가](views/c-fork-down.png) [아랫니턱](views/c-fork-wall0.png)을 거쳐 [턱밑마당](views/c-fork-yard.png)에 들었다. 마지막 [벽을 올려다본 곳](views/c-fork-cliff.png)까지 384.42 m였다. [이전 화면](views/c-fork-back-old.png)에서도 아랫니턱의 일부가 보였다.

<details>
<summary>추가로 촬영한 플레이 화면 9쌍</summary>

같은 입력에서 촬영한 장면이다. 길을 따라 걷는 중에는 멈추는 지점이 달라질 수 있다. 특히 송곳니재 서쪽 갈래 안에서 찍은 마지막 쌍은 촬영 위치가 약 0.80 m 차이 난다. 같은 자리에서 가림을 잰 수치는 별도의 고정 검사에서 얻었다.

|촬영점|이전|현재|
|---|---|---|
|감돌벼루에서 좌회전|[이전](views/a-way-branch-old.png)|[현재](views/a-way-branch.png)|
|난간벽 올려다보기|[이전](views/a-way-reveal-old.png)|[현재](views/a-way-reveal.png)|
|도래골 갈림에 다가가기|[이전](views/b-way-approach-old.png)|[현재](views/b-way-approach.png)|
|곶감이 있는 선반|[이전](views/b-way-reveal-old.png)|[현재](views/b-way-reveal.png)|
|송곳니재 첫 관찰점에서 올려다보기|[이전](views/c-fork-earlyup-old.png)|[현재](views/c-fork-earlyup.png)|
|다음 굽이에서 올려다보기|[이전](views/c-fork-look-old.png)|[현재](views/c-fork-look.png)|
|진입 직전|[이전](views/c-way-choice-old.png)|[현재](views/c-way-choice.png)|
|왼쪽으로 이동|[이전](views/c-way-branch-old.png)|[현재](views/c-way-branch.png)|
|서쪽 갈래 안|[이전](views/c-way-reveal-old.png)|[현재](views/c-way-reveal.png)|

</details>

## 검수 범위와 다음 확인

- [이동 기록과 사진](evidence/wayfinding.json) · [다른 귀환 경로](evidence/side-trips.json) · [화면을 얻는 명령](../tests/README.md). 각 경로는 이동, 시점, 상호작용 입력으로 따라갔다. 같은 입력을 화면 없이 재생했을 때의 프레임 기록과 대조했다.
- [정해진 자리에서 재는 방법](../tests/viewpoints/README.md) · [시야 표본](evidence/viewpoints.json). 이전·현재 입력 사진은 같은 시점 조작으로 촬영했으며 본문에서 나란히 배치한 사진에서 플레이어 위치 차이는 1 cm 미만이다. 사진과 별개로 같은 좌표에서 같은 목표까지 가리는 바위가 있는지 확인했다. 표본은 바닥 바로 위에 있다. 바위가 앞을 가리지 않아도 캐릭터나 미니맵이 가릴 수 있다.
- [길과 등반 검사](polish.md)에서는 구간별 검사와 입구부터 이어 달린 검사를 나눴다. 검사용 입력은 길을 안다. 처음 온 사람이 스스로 어느 길을 택할지, 곶감을 알아볼지, 전투 중에 되돌아갈 자리를 찾을지는 아직 측정하지 않았다. 아트 배치 뒤에도 같은 자리에서 길의 윤곽이 남는지 다시 비교해야 한다.
