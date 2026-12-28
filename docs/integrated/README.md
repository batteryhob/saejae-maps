# 새재 초입과 봄 1관의 여섯 맵

> 아래는 당시 기록이다. [2026-12-28 후속 기술 검수](../art-review/README.md)에서 새 실행본과 남은 조건을 확인한다.

[새 관찰점 31곳의 실제 게임 화면 60장](angles/README.md)

**하상 추가 조정 전 검수본 · 아트 착수 보류**

[여섯 맵의 계절 배치와 수로 변경](seasons.md) · [아트팀에 전달할 D맵 변경점](../hydro/README.md) · [이동 기록과 실패 구간](paths.md) · [검수본 7ebf47a](https://github.com/batteryhob/saejae-maps/tree/7ebf47a9685b2b9b1132b3897b60121bf5b9a399) · [기준판 c999ca3](https://github.com/batteryhob/saejae-maps/tree/c999ca317247564ad048f87db1ae87e5c8aed750)

2026년 12월 27일 복구 직후 GitHub의 검수본 ZIP을 새로 받았다. 배치 파일 여섯 개가 작업 사본과 바이트 단위로 일치했다. Godot 4.7.2에서 [빈 프로필 임포트와 타이틀 진입](raw/import-return.txt)을 다시 확인했다. [공간 측정](space.json)에서 실행본 지문 `296f1c452353`도 재현했다. 이 기록에는 이후 D맵 실험을 포함하지 않았다. 모든 이동 시험은 경로를 아는 자동 입력이다. 첫 플레이와 10시간 분량은 미측정이다.

## 복구한 파일에서 확인한 내용

[검사 명령과 결과 요약](raw/recovery.json) · [1스테이지 판정](../evidence/stage1-integrated.json) · [2스테이지 판정](../evidence/stage2-integrated.json)

- 세 맵의 여우가 각각 두 지점을 표시했다. 발견 직전과 직후 밝힌 칸은 감돌벼루 82→82, 도래골 92→92, 송곳니재 65→65였다.
- 대표 암벽 세 곳의 접촉과 올려보기 검사에서 각각 95.127 m, 66.656 m, 84.918 m가 기록됐다. 모든 등반 경로의 수직 높이를 뜻하지 않는다.
- 퀘스트 13건, 무결성 41건, 저장 슬롯 89건 모두 실패가 없었다. 깨진 저장을 거부하도록 한 입력도 포함한다.
- F 약초 턱 보정 뒤 복구본에서도 [2스테이지 관문 접근 네 경로](raw/def-gates-296f1c45.json)가 모두 통과했다. 도보와 등반에서 각각 치마를 바로 찾거나 잠긴 문을 본 뒤 되돌아왔다. [보정 전](raw/def-gates-j2.json)과 네 경로 모두 관문 열림을 확인한 틱과 기록된 이동 거리가 같았다. A의 높은 길 식별, F의 추락 뒤 EF 전환, D 하상 변경 후 물길과 마른 길의 경계가 남았다.

## 보행 가능 지형의 수평 투영

1.5 m 격자에서 같은 검사로 추정한 면적이다. 수직 등반 거리나 실제로 걸은 범위를 뜻하지 않는다. 2스테이지 합계는 1스테이지보다 24.54% 작던 상태에서 3.84% 작아졌다. E와 F는 각각 B와 C보다 작다. [검사기](../../tests/reaudit/space/run.py)와 [공개판 수치](../reaudit/space.json)에서 계산 기준을 볼 수 있다.

|맵|기준 ㎡|검수본 ㎡|검수본 주동선 밖 ㎡|전투터|벽|
|---|---:|---:|---:|---:|---:|
|A 감돌벼루|31,088.25|31,671.00|16,251.75|3|6|
|B 도래골|33,032.25|33,770.25|16,200.00|2|7|
|C 송곳니재|49,367.25|50,274.00|36,578.25|3|7|
|D 너럭여울|34,497.00|37,912.50|18,753.75|3|4|
|E 겹굽이벼랑|22,119.75|30,512.25|19,917.00|4|6|
|F 감투바위재|29,018.25|42,846.75|28,892.25|3|6|

![여섯 맵을 같은 축척에 배치한 정북 도면](space.png)

## 플레이와 상공 비교

각 맵의 첫 화면은 입력 재생 중 장면이다. 정북 상공과 지정 시점의 쌍은 왼쪽이 기준판, 오른쪽이 검수본이다. 지정 시점에서는 같은 방향을 보고 캐릭터가 지면에 발을 붙인 뒤 촬영했다. 지형과 카메라 충돌이 달라지므로 두 카메라의 좌표가 완전히 같지는 않다. [19쌍의 실제 좌표와 각도](cameras.json)를 함께 기록했다.

## A · 감돌벼루

폭포 윗길에서 역방향으로 출발할 때 23 m 떨어지던 지점을 고쳤다. 양쪽에서 돌을 든 채 328개 목표를 각각 통과했다. 높은 길에서는 본길과 선택 바닥이 겹쳐 22틱 동안 기존 식별 검사가 실패했다.

![감돌벼루 입력 재생](views/a-play.jpg)

[높이와 지형](views/a-relief.jpg) · [사선 조망 두 방향](views/a-sides.jpg) · [배치 파일](../../maps/a_data.gd)

지정 시점 중 카메라 위치 차이는 최대 0.614 m다.

|시점|기준판|검수본|
|---|---|---|
|정북 상공|![감돌벼루 기준](views/a-north-before.jpg)|![감돌벼루 검수본](views/a-north-after.jpg)|
|폭포 윗길에서 서쪽을 본다|![감돌벼루 기준](views/a-lip-w-before.jpg)|![감돌벼루 검수본](views/a-lip-w-after.jpg)|
|벼루 아래의 물 빠지는 바위틈|![감돌벼루 기준](views/a-outlet-before.jpg)|![감돌벼루 검수본](views/a-outlet-after.jpg)|
|폭포소에서 절벽을 올려다보는 방향|![감돌벼루 기준](views/a-pool-before.jpg)|![감돌벼루 검수본](views/a-pool-after.jpg)|

## B · 도래골

산삼을 챙긴 뒤 새밭재로 빠지는 길과 서쪽으로 돌아가는 길을 모두 돌을 든 채 이용했다. 두 경로는 약 639 m와 822 m다.

![도래골 입력 재생](views/b-play.jpg)

[높이와 지형](views/b-relief.jpg) · [사선 조망 두 방향](views/b-sides.jpg) · [배치 파일](../../maps/b_data.gd)

지정 시점 중 카메라 위치 차이는 최대 0.911 m다.

|시점|기준판|검수본|
|---|---|---|
|정북 상공|![도래골 기준](views/b-north-before.jpg)|![도래골 검수본](views/b-north-after.jpg)|
|마당 앞에서 벼랑턱이 끝나는 지점|![도래골 기준](views/b-ledge-before.jpg)|![도래골 검수본](views/b-ledge-after.jpg)|
|새밭재로 이어지는 방향|![도래골 기준](views/b-join-before.jpg)|![도래골 검수본](views/b-join-after.jpg)|

## C · 송곳니재

서쪽 입구를 넓히고 위쪽 바위의 틈을 벌렸다. 갈림을 양방향으로 지났지만 정상에서 왼쪽으로 돌려도 서쪽 어귀의 바닥은 가려진다.

![송곳니재 입력 재생](views/c-play.jpg)

[높이와 지형](views/c-relief.jpg) · [사선 조망 두 방향](views/c-sides.jpg) · [배치 파일](../../maps/c_data.gd)

지정 시점 중 카메라 위치 차이는 최대 1.261 m다.

|시점|기준판|검수본|
|---|---|---|
|정북 상공|![송곳니재 기준](views/c-north-before.jpg)|![송곳니재 검수본](views/c-north-after.jpg)|
|두 표식을 받고 접근한 갈림과 같은 시점|![송곳니재 기준](views/c-fork-before.jpg)|![송곳니재 검수본](views/c-fork-after.jpg)|
|서쪽 길에서 내려오며 다시 보는 갈림|![송곳니재 기준](views/c-return-before.jpg)|![송곳니재 검수본](views/c-return-after.jpg)|
|정상에 닿기 전 왼쪽으로 돌린 시점|![송곳니재 기준](views/c-summit-before.jpg)|![송곳니재 검수본](views/c-summit-after.jpg)|

## D · 너럭여울

서쪽 지류와 본류가 만나고 남쪽 바위 밑으로 물골이 이어진다. 남쪽 끝에서 돌을 들고 양방향으로 약 243 m씩 걸었다. 아래 화면에서는 새 수면이나 수심을 확인할 수 없다. [지류 265개 단면](../reaudit/water/README.md)과 [어귀의 통행](../outlet/south.md)을 따로 본다.

![너럭여울 입력 재생](views/d-play.jpg)

[높이와 지형](views/d-relief.jpg) · [사선 조망 두 방향](views/d-sides.jpg) · [배치 파일](../../maps/d_data.gd)

지정 시점 중 카메라 위치 차이는 최대 0.425 m다.

|시점|기준판|검수본|
|---|---|---|
|정북 상공|![너럭여울 기준](views/d-north-before.jpg)|![너럭여울 검수본](views/d-north-after.jpg)|
|첫 여울 전의 굽이|![너럭여울 기준](views/d-ford-before-before.jpg)|![너럭여울 검수본](views/d-ford-before-after.jpg)|
|합수목 직전 왼쪽 길|![너럭여울 기준](views/d-fork-near-before.jpg)|![너럭여울 검수본](views/d-fork-near-after.jpg)|
|서쪽에서 돌아본 합류부|![너럭여울 기준](views/d-back-junction-before.jpg)|![너럭여울 검수본](views/d-back-junction-after.jpg)|
|골 옆에서 올려다본 수원|![너럭여울 기준](views/d-spring-side-before.jpg)|![너럭여울 검수본](views/d-spring-side-after.jpg)|
|폭포 아래 소로 들어서는 길|![너럭여울 기준](views/d-falls-in-before.jpg)|![너럭여울 검수본](views/d-falls-in-after.jpg)|
|남쪽 유출 방향|![너럭여울 기준](views/d-south-start-before.jpg)|![너럭여울 검수본](views/d-south-start-after.jpg)|

## E · 겹굽이벼랑

수목 11그루와 바위 8개를 가정한 시험에서는 정상에서 돌아왔다. 등반선이나 시야를 가린 여덟 위치는 아트 배치에서 피한다. 도래골보다 보행 추정 면적이 작다.

![겹굽이벼랑 입력 재생](views/e-play.jpg)

[높이와 지형](views/e-relief.jpg) · [사선 조망 두 방향](views/e-sides.jpg) · [배치 파일](../../maps/e_data.gd)

지정 시점 중 카메라 위치 차이는 최대 0.136 m다.

|시점|기준판|검수본|
|---|---|---|
|정북 상공|![겹굽이벼랑 기준](views/e-north-before.jpg)|![겹굽이벼랑 검수본](views/e-north-after.jpg)|
|골이 갈리는 자리|![겹굽이벼랑 기준](views/e-fork-before.jpg)|![겹굽이벼랑 검수본](views/e-fork-after.jpg)|
|정상 쪽 시선|![겹굽이벼랑 기준](views/e-top-before.jpg)|![겹굽이벼랑 검수본](views/e-top-after.jpg)|
|같은 곳에서 시선을 내린 뒤|![겹굽이벼랑 기준](views/e-turn-before.jpg)|![겹굽이벼랑 검수본](views/e-turn-after.jpg)|

## F · 감투바위재

약초 턱 안쪽 경사를 최대 49.4°에서 36°로 낮춰 회수와 귀환을 확인했다. 서쪽 마른골의 착지면은 위에서 14점 중 최대 한 점만 보였다. [추락 후 복귀 추가 시험 두 건](../spur/return/README.md)에서 E로 전환한 뒤 각각 13.8 m를 더 걸었다. 원래 입력 두 건의 실패 기록은 유지했다.

![감투바위재 입력 재생](views/f-play.jpg)

[높이와 지형](views/f-relief.jpg) · [사선 조망 두 방향](views/f-sides.jpg) · [배치 파일](../../maps/f_data.gd)

지정 시점 중 카메라 위치 차이는 최대 0.158 m다.

|시점|기준판|검수본|
|---|---|---|
|정북 상공|![감투바위재 기준](views/f-north-before.jpg)|![감투바위재 검수본](views/f-north-after.jpg)|
|첫 전투터로 돌아와 망바위를 본다|![감투바위재 기준](views/f-home-before.jpg)|![감투바위재 검수본](views/f-home-after.jpg)|
|본길과 다시 만나는 굽이|![감투바위재 기준](views/f-join-before.jpg)|![감투바위재 검수본](views/f-join-after.jpg)|

[사계절 시안에서 확인한 지점](season.md) · [처음 온 사람의 길 찾기 검수](../../tests/first_play/README.md)
