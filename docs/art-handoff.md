# 1스테이지 · 아트 투입 보류와 기술 검수 기록

> 당시 1스테이지 보류 기록이다. 이후의 [A~F 재검](final/README.md)과 [15맵 통합](vistas15/README.md)에서 변경 내역을 확인한다.

**세 맵 모두 아트 착수 보류.** [재검수와 해결할 문제](reaudit/README.md)를 우선한다. 아래 화면과 시험은 fe85634의 기술 기록이다. 이 기록만으로 지형을 확정하거나 아트 제작을 시작하지 않는다.

2026-12-26 · Godot 4.7.2 · 실행본 `db9d792f6725` · [맵별 판정과 미측정 항목](acceptance.md)

[종전 26개 항목 기록](evidence/history/stage1-review.json) · [확인한 실행본과 증거의 해시](evidence/history/stage1-review.lock.json) · [재현 명령](../tests/README.md) · [다음 스테이지 검수 스킬](../.agents/skills/saejae-level-review/SKILL.md)

|구간|플레이어 시점|정북 상공|경로와 고저차|
|---|---|---|---|
|01 감돌벼루|[![마른폭포 소 어귀](views/a-way-choice.png)](views/a-way-choice.png)|[![감돌벼루 상공](views/a-north.png)](views/a-north.png)|[동선](views/a-network.png) · [사선](views/a-relief.png) · [근거](map-a-build.md)|
|02 도래골|[![밑턱에서 오른쪽을 볼 때](views/review/sight-b-branch.png)](views/review/sight-b-branch.png)|[![도래골 상공](views/b-north.png)](views/b-north.png)|[동선](views/b-network.png) · [사선](views/b-relief.png) · [근거](map-b-build.md)|
|03 송곳니재|[![서쪽 골 위의 선바위](views/review/sight-c-up.png)](views/review/sight-c-up.png)|[![송곳니재 상공](views/c-north.png)](views/c-north.png)|[동선](views/c-network.png) · [사선](views/c-relief.png) · [근거](map-c-build.md)|

그림을 누르면 원본이 열린다. ZIP 안의 [비교 화면](compare.html)을 브라우저에서 열면 한 자리에서 이전판·현재판·목적지·귀로를 바꿔 볼 수 있다. 상공은 HUD와 거리 안개를 끈 외부 직교 카메라다.

## 사계절 아트를 받기 위한 공간 검수

[세 맵의 조망점과 보존할 시야](vistas.md) · [조망 표시 전환](views/vistas/guide.html) · [교체할 때 생기는 문제](replacement.md)

사용자 제공 WEBP 4장과 고정 관찰점 18장을 Claude Code가 함께 검토했다. 실제로 밟은 자리에서 카메라 방향을 정해 촬영했다. 화면의 노란 선은 ZIP을 푼 뒤 비교 화면에서 켜고 끄는 검수용 표시다. 진행 방향과 정상에서 돌아본 경치를 구별한다. 최종 계절 표현은 후속 단계에서 해당 지형에 맞춘다.

## 01 감돌벼루 · 벽의 밑동이 먼저 보인다

마른폭포 소 입구에서 기둥 왼쪽의 벽과 바닥 사이가 보인다. 계속 올라가거나 짧은 난간벽 쪽으로 들어갈 수 있다. 처음에는 먼 바닥 표본 5개가 모두 가리고 갈라진 다음에는 5개가 모두 열린다. 장인은 난간벽을 올라가야 보인다. [839af67에서 다듬은 모서리](wayfinding.md)를 유지하고, 입구에서 장인을 거쳐 고갯길로 돌아가는 360.3 m와 자갈밭을 왕복하는 별도의 459.1 m를 재생했다.

[벽 아래](views/a-way-reveal.png) · [장인](views/a-way-reward.png) · [본길 복귀](views/a-way-rejoin.png) · [자갈밭 안쪽](views/review/gravel-a-inside.png)

**비워 둘 곳**　소로 진입선과 벽의 밑동 사이에 키 큰 풀이나 불투명한 바위를 놓으면 길이 닫혀 보인다. 장인을 멀리서 드러내려고 기둥을 걷어내지 않는다. 큰벼루를 오를 때는 아래쪽의 돌출부와 머리 위의 다음 돌출부를 구분할 수 있어야 한다.

## 02 도래골 · 보상을 발견하고 두 길 중 하나로 복귀한다

|839af67 · 돌아선 순간|인계판 · 같은 위치, 같은 방향|
|---|---|
|[![이전 곶감](views/b-way-branch.png)](views/b-way-branch.png)|[![받침 바위 앞의 곶감](views/review/sight-b-branch.png)](views/review/sight-b-branch.png)|

본길에서 미리 보인 후보는 반려했다. 곶감을 선반 안으로 당겨 놓고 뒤에 낮은 바위를 둔 안을 채택했다. 갈림 전에 물건 쪽을 향했을 때는 가려져 있다. 방향을 튼 뒤 곶감의 표현만 끄면 달라지는 화소가 60→113개, 그중 밝기 차 24 이상인 화소가 46→105개다. 바위와 위치를 함께 바꾼 결과다. 줍고 [원래 어귀로 복귀](views/review/sight-b-rejoin.png)한 입력은 496.0 m, [좁은 오르막](views/review/side-b-ramp.png)을 거쳐 [새밭재로 합류](views/review/side-b-joined.png)한 입력은 501.4 m다.

**마지막 접근의 한계**　[선반 굽이를 따라가면](views/review/sight-b-reward.png) 줍기 전 271 px가 보인다. [곧장 다가가면](views/review/direct-b-reward.png) 한 시점에서 캐릭터가 가려 32 px만 보인다. 발을 옮기지 않고 [왼쪽으로 약 10°](views/review/recovery-left.png) 또는 [오른쪽으로 약 13°](views/review/recovery-right.png) 돌리면 각각 389·376 px가 드러난다. 직선으로도 수거하고 돌아올 수 있다. 물건 인지율은 측정하지 않았다. [대상만 숨겼다가 다시 그린 대조 검사](evidence/item-views.json)

**비워 둘 곳**　밑턱 입구의 오른쪽 모서리, `b_rock6` 앞 바닥과 `b_f20`의 들머리다. 희고 밝은 바닥을 그대로 연장해 곶감 배경의 명암을 지우지 않는다. 늘어나는 옷자락과 장비 폭도 마지막 접근에서 확인한다.

## 03 송곳니재 · 위에서 보이는 두 끝과 아래로 열리는 골

|839af67 · 올려다본 능선|인계판 · 같은 자세|
|---|---|
|[![이전 암릉](views/c-way-up.png)](views/c-way-up.png)|[![하늘과 갈라진 두 봉우리](views/review/sight-c-up.png)](views/review/sight-c-up.png)|

[갈림 직전](views/review/fork-c-early.png)부터 왼쪽 바닥을 따라가면 서쪽 골이 열린다. [한 차례 고개를 들면](views/review/fork-c-earlyup.png) 그 위에 두 봉우리가 보인다. [서쪽으로 돌면](views/review/sight-c-reveal.png) 덧니벽을 통해 윗길로 오르거나 [중간에 돌아서서](views/review/fork-c-back.png) [턱밑마당](views/review/fork-c-yard.png)을 먼저 지날 수 있다.

세 차례 수정에서 선언한 시야 광선 79건은 모두 통과했지만 두 끝이 포개졌다. [첫 수정 화면](views/review/c-first-up.png)의 홈은 4 px였다. 작은 봉우리를 깎는 비탈 두 곳을 수정한 뒤 세 시점에서 가까운 산의 홈이 38·40·44 px가 됐다. 같은 열의 실제 플레이 화면은 31·39·43 px였다. 첫 지점에서는 뒤쪽 산이 일부를 가린다. 220 m까지 재면 홈의 가장 깊은 열이 왼쪽으로 6 px 옮겨지고 지형과 사진에서 모두 34 px다. [높이와 하늘선 측정](evidence/crests.json) · [보상 확인](views/review/recovery-c-left.png) · [윗길 합류](views/review/sight-c-rejoin.png)

**캐릭터에 가리는 순간**　윗길의 선택 수집물인 곶감은 [직진 중 한 시점](views/review/sight-c-reward.png)에서 캐릭터와 완전히 겹친다. 1280×720에서 곶감 범위 안의 변화가 0 px였다. 그 자리에서 처음 기준으로 [왼쪽 약 13°](views/review/recovery-c-left.png) 또는 [오른쪽 약 16°](views/review/recovery-c-right.png) 돌렸을 때 235·240 px가 드러났다. [더 가까이에서](views/review/recovery-c-near.png) [아래를 보면](views/review/recovery-c-lower.png) 37→292 px로 바뀐다. 수거하고 윗길로 복귀하는 761.9 m의 입력을 재생했다. 진행에 필요한 표식은 이 각도에서 몸에 가리지 않도록 별도로 확인한다. [측정 원본](evidence/item-c.json)

**비워 둘 곳**　두 끝 사이의 하늘과 마당 왼쪽 빗면이다. 마루에 나무를 심어 사이를 채우거나, 먼 봉우리와 같은 밝기로 만들어 홈을 닫지 않는다. `c_p10`과 `c_f22`의 바깥 비탈을 변경하면 작은 봉우리가 다시 깎일 수 있다.

## 등반·전투·탐험을 함께 확인한 범위

- **[대표 절벽 세 곳](cliff-review.md)**　발치와 벽 중간에서 같은 자리의 기본 시점과 올려다보기를 대조했다. 실제 상승고는 큰벼루 95.22 m, 어미벽 66.66 m, 큰어금니벽 84.92 m다. 20개 벽의 돌출부 79개는 생성된 면의 경사, 발을 디딜 곳과 몸통 공간을 검사했다. 등반 중 접촉과 정지 자세는 대표 세 벽의 연속 입력으로 확인했다.
- **[길과 전환](polish.md)**　54개 경로 정의를 구간으로 나눠 지상 이동 211건, 연결 256건, 벽 진입 55건을 확인했다. [두 관문행](evidence/optional.json)에서 장인, 곶감 선반과 서쪽 샛길을 생략하고 진행했다. [지상 단면](evidence/sections.json)은 두 경로에서 약 5 m마다 측정했다. 유효한 단면 961개 중 양쪽 지면이 60 m 이내에 각각 20 m 이상 오른 곳은 471개, 한쪽 상승고가 5 m 미만인 곳은 189개다. 조건 밖의 14개는 제외했다. 지형 전체의 모든 좌표와 모든 접근 각도를 보장하지 않는다.
- **[여우와 돌](discovery.md)**　각 맵에서 여우 한 마리가 같은 맵의 두 곳을 가리킨다. 감돌벼루는 장인과 돌 하나, 도래골은 돌 두 개, 송곳니재는 중간보스 자리와 돌 하나다. 지도 안개는 직접 이동해 걷는다. 여우를 찾아간 경우와 모두 생략한 경우에 각각 돌 네 개의 적층·저장·복구를 확인했다. 움직이거나 등반해도 유지되고 발도하면 떨어진다.
- **[전투터와 교체 시험](field-review.md)**　임시 장면 90개를 넣기 전과 넣은 뒤, 원복한 뒤의 상태 기록이 일치했다. 8곳에서 30방향 진입·복귀, 24회 유효 발차기·회피, 너무 멀거나 등진 상태 16회를 검사했다. 표적과 모닥불이 화면에 들어오고 지형에 가리지 않는지 확인했다. 기획한 적의 동작과 실제 AI는 아직 검증할 수 없다.
- **남겨 둔 관찰**　전투터 바닥 7,176점 중 감돌벼루 격자 경계 4점에서 수직 광선이 빗나갔다. 원래 표본을 유지했다. 같은 선의 양옆과 정수 좌표에서 재검사한 뒤 캐릭터 몸통으로 8회 횡단했고 발이 뜬 틱은 0이었다. 충돌 메시를 바꿀 때 이 좌표를 다시 검사한다.

## 아트 담당자가 먼저 할 일

1. [기능 소유권](contracts.md)과 [교체 규약](replacement.md)을 확인한다. `art/<map>/<id>.tscn`에는 표현을 넣는다. 실제 충돌을 바꾸는 `pieces/`는 별도 검수한다. 지형 좌표, 벽과 발판, 진입점, 상태 ID·저장 키는 우선 고정한다.
2. [수관과 바위 위치](evidence/canopy.json)에 소나무 12개와 바위 12개의 예약 부피가 있다. 통과한 눈높이 광선 135개와 카메라 광선 77개에 임시 수관이 걸리지 않았다. 실제 나뭇가지, 그림자와 안개가 들어가면 같은 자리에서 다시 찍는다. 이 숫자는 배치해야 할 모델의 할당량이 아니다.
3. 첫 교체 구간에서 [플레이 입력과 사진](evidence/art-paths.json), [고정 관찰점](evidence/art-lines.json), [임시 모델 교체·원복](../tests/handoff/README.md)과 [충돌 장면 21건](evidence/loader.json)을 재현한다. 모델이 로드되지 않아 회색 대체물이 보인 경우는 별도로 구별한다. 길이 끊기거나 가렸다면 해당 구간을 다시 검수한다.
4. Claude Code Opus 5.6이 지형을 제작하고 Codex가 검수 도구와 입력 계획, 판정을 맡았다. [깨끗한 환경의 실행 결과](evidence/clean-import.json)를 확인한다.

**남은 체험 검수**　사전 설명 없이 처음 보는 플레이어의 탐색, 우회 선택률과 등반 피로는 미측정이다. 실제 적, 모델, 조명과 효과를 넣은 뒤 전투 가독성, 성능과 10시간 분량을 별도로 확인한다. 이 판정의 범위는 지형을 고정하고 아트 제작을 시작하는 데까지다.
