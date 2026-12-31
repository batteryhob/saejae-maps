# 문경새재 · 1~5스테이지 탐험맵

**15개 탐험맵 · 계절과 건축** · [Godot 4.7.2 프로젝트 ZIP · 103.7 MB](https://codeload.github.com/batteryhob/saejae-maps/zip/7002d47d4bd58285a4ff43a7e596702b75cf1801) · [건축 1차 통합과 실측](docs/vistas15/README.md) · [게임 화면과 검증](docs/seasons/README.md) · [식생 전수 조사](docs/seasons/vegetation.md) · [15개 맵 규모와 상공도](docs/preart/checks/space.png)

`main`에서 맵·환경 아트·검수 도구와 기록을 함께 관리한다. 위 ZIP에는 게임 실행에 필요한 파일 913개만 담았다.

ZIP을 풀고 Godot 4.7.2에서 `project.godot`을 열어 실행한다. 타이틀에서 좌우로 스테이지를 바꾸고 **새로 시작**을 고른다. 가을은 4스테이지 3관, 겨울은 5스테이지 산신들의 놀이터다. 기존 1~3스테이지도 함께 들어 있다.

1스테이지 모닥불 8곳과 기도굴 앞 서낭돌, 기도굴·성황당·관문 석등의 촛불을 반영했다.

달밤에서 새벽, 꽃잎 흩날리는 봄, 여름 장마, 노을과 산불 흔적, 깊어지는 눈을 구현했다. 관목은 뿌리에서 여러 줄기가 뻗는 전용 모델로 관리한다. [아트 파일 안내](art/WOODLAND.md) · [가을 설계](docs/autumn/README.md) · [겨울 설계](docs/winter/README.md) · [기존 지형 검수](docs/highpass/README.md)

## 1~3스테이지의 이전 검수 기록

**A~I 공통 코드 정리** · [정리 전후 비교와 검수](docs/cleanup/README.md) · [그림과 충돌 교체 규칙](docs/replacement.md) · [게임 전용 Godot 프로젝트 ZIP](https://codeload.github.com/batteryhob/saejae-maps/zip/da502ca1cdee1723b30129cac823474de04dc44f)

**3스테이지 G~I · 2관 여름 계곡** · [기술 재검사](docs/summer/technical/README.md) · [플레이 시점과 상공도](docs/summer/technical/screens.md) · [강변·낙차·배치 기준](docs/summer/technical/water.md)

Godot 4.7.2에서 타이틀의 3스테이지를 골라 시작한다. 기술 검수와 별도로 처음 플레이하는 사람의 관찰과 최종 아트 착수 판단은 사용자에게 남아 있다.

**A~F 기술 검수 완료 · 사용자 최종 승인 대기** · [최종 검사와 실제 화면](docs/final/README.md) · [게임 전용 Godot 프로젝트 ZIP](https://codeload.github.com/batteryhob/saejae-maps/zip/9557ab2ac514a2445e801912d6d0b817f97d1f43) · [아트 배치 API](docs/hydro/api.md) · [이전 하상·동선 검수](docs/art-review/README.md)

[공개 기준판의 검수](docs/reaudit/README.md) · [첫 수정판 기록 · 현재 판정에서 제외](docs/rework/README.md)

[게임 화면과 상공도](docs/spring/screens.md) · [교체 조건과 남은 검증](docs/spring/handoff.md)

타이틀에서 좌우로 2스테이지를 골라 새로 시작한다. [검수 현황](docs/spring/review.md) · [자료와 관찰 근거](docs/spring/sources.md) · [1스테이지 이전 기록](https://github.com/batteryhob/saejae-maps/tree/fe85634c6270efc00e156994a68b786be6372cda)

|봄 1관|오르는 길|억새여우의 두 표시|
|---|---|---|
|[너럭여울](docs/map-d.md)|아랫골의 두 여울에서 물벼랑으로 오른다. 서쪽 지류로 걸어서 돌아올 수 있다.|장비 재료용 중간보스 자리와 소원성취돌|
|[겹굽이벼랑](docs/map-e.md)|포개진 굽이에서 주벽과 보행로가 갈라진다. 위에서 돌아보면 곁골이 드러난다.|장인과 소원성취돌|
|[감투바위재](docs/map-f.md)|바위산을 가로지르는 벽과 동쪽 고리가 고갯목에서 만난다. 치마를 주워 다리 너머 1관을 연다.|소원성취돌 두 개|

Godot 4.7.2에서 저장소 루트의 프로젝트를 연다. 터미널에서 2스테이지를 미리 선택해 시작할 수도 있다.

```sh
godot --path . -- --stage=2
```

스테이지마다 세이브가 독립적이다. 기도굴 세 곳의 기단은 같은 스테이지에서만 적층 수를 공유한다. 1관을 여는 조건은 치마 하나다. 돌·여우·기도·장인 방문은 선택이다. 돌차기는 일반 표적을 이용해 검증하며, 마지막 문에서 성황신전으로 넘길 신호까지 구현한다. 실제 적, 보스 전투와 최종 미술은 포함하지 않는다.

---

## 1스테이지 탐험맵

**[아트 투입 판정과 세 맵의 실제 화면](docs/art-handoff.md)** · [사계절 그림과 조망점 대조](docs/vistas.md) · [대표 절벽에서 위 보기](docs/cliff-review.md) · [다음 스테이지 검수 스킬](.agents/skills/saejae-level-review/SKILL.md)

Godot 4.7.2에서 감돌벼루, 도래골, 송곳니재를 오가는 **세 개의 독립된 그레이박스**다. 초가집에서 출발해 산군전 입구 신호까지 진행한다. 지형과 동선의 보류 사유는 재검수표에 있다. 모닥불과 표적은 전투터 검사용이며 본편의 적 AI, 전투와 보스전은 별도다.

[이전 갈림길 검수](docs/wayfinding.md) · [여우와 기도굴 검수](docs/discovery.md) · [전체 길 검수](docs/polish.md) · [테스트 재현](tests/README.md) · [본편 연동](docs/contracts.md) · [아트와 충돌 교체](docs/replacement.md)

## 갈림길 세 곳에서 길을 고르는 순간

[같은 자리에서 본 변경 전후와 귀환 경로](docs/art-handoff.md)에서 곁길이 처음 보이는 지점부터 장인이나 곶감을 거쳐 본길과 다시 만나는 과정까지 볼 수 있다. 아래는 각 입구에서 실제 입력으로 이동한 화면이다. ZIP을 풀어 `docs/compare.html`을 열면 인터넷 연결 없이 이전·현재, 목적지, 귀로, 상공과 전체 동선을 전환할 수 있다.

|감돌벼루 · 어느 벽을 탈까|도래골 · 선반에 들를까|송곳니재 · 서쪽 골로 먼저 갈까|
|---|---|---|
|[![마른폭포 소](docs/views/a-way-choice.png)](docs/views/a-way-choice.png)|[![밑턱 어귀](docs/views/review/sight-b-choice.png)](docs/views/review/sight-b-choice.png)|[![서쪽 골](docs/views/review/fork-c-fork.png)](docs/views/review/fork-c-fork.png)|
|[상공](docs/views/a-north.png) · [전체 동선](docs/views/a-network.png)|[상공](docs/views/b-north.png) · [전체 동선](docs/views/b-network.png)|[상공](docs/views/c-north.png) · [전체 동선](docs/views/c-network.png)|

## 억새여우는 두 곳을 알려 준다

각 맵 초반에 한 마리씩 숨어 있다. 본길 옆으로 갈라진 틈을 살피고, 억새 사이에서 흔들리는 꼬리를 찾아 조사한다. 여우를 지나쳐도 관문까지 갈 수 있다. 여우가 알려 준 두 곳은 안개 위에 표시되고, 지형은 직접 돌아다니며 밝힌다. 곶감 같은 필드 아이템도 길을 살피며 직접 줍는다.

[같은 길에서 본 변경 전후](docs/discovery.md)에는 세 여우의 위치와 발견 장면이 나온다.

|맵|여우가 표시하는 두 곳|플레이 화면|결정 근거|
|---|---|---|---|
|감돌벼루|장인과 소원성취돌|[본길](docs/views/a-approach.png) · [곁길](docs/views/a-fox.png) · [지도](docs/views/a-pins.png)|[산자락 사이](docs/map-a-fox.md)|
|도래골|소원성취돌 두 개|[본길](docs/views/b-approach.png) · [곁길](docs/views/b-fox.png) · [지도](docs/views/b-pins.png)|[둔덕 너머](docs/map-b-fox.md)|
|송곳니재|필드 중간보스 자리와 소원성취돌|[본길](docs/views/c-approach.png) · [곁길](docs/views/c-fox.png) · [지도](docs/views/c-pins.png)|[둑 뒤 물골](docs/map-c-fox.md)|

기도굴과 기단은 다음 맵으로 가는 길 또는 산군전 입구 직전에 있다. 세 기단에서 같은 적층 수를 볼 수 있다. 필드 중간보스가 설 자리는 지도와 현장에 X로 표시했다. 장비 제작과 중간보스 전투, 재료 지급은 본편에서 연결한다.

[도래골에서 두 돌을 모으는 순서에 따른 왕복 거리 비교](docs/views/b-return.png)

## 크기와 동선

세 맵의 사각 경계 합계는 약 0.896 km²다. 전체 동선에는 길과 다리, 마당, 등반벽, 돌을 표시했다. 모든 길을 거칠 필요는 없다. 두 경로 비교 그림은 실제 관문행 입력 두 건과 입구 기준 고도 변화를 보여 준다. 운반 그림은 네 돌을 모아 기단에 쌓은 경로다. 아래 산세와 등반 사진은 이전 판(`2951584`)에서 가져왔다. 상공 화면과 동선도는 이번 배치로 다시 만들었다.

|구간|사각 경계|이전 플레이 화면|상공 화면|설계 기록|
|---|---:|---|---|---|
|01 감돌벼루|561 × 450 m|[큰벼루 위](docs/views/a-play.png)|[수직](docs/views/a-north.png) · [사선](docs/views/a-relief.png) · [전체 동선](docs/views/a-network.png) · [두 경로 비교](docs/views/a-routes.png) · [운반](docs/views/a-stones.png)|[H 계열](docs/map-a-build.md)|
|02 도래골|500 × 620 m|[벽에서 위로](docs/views/b-play.png) · [마루](docs/views/b-rim.png)|[수직](docs/views/b-north.png) · [사선](docs/views/b-relief.png) · [전체 동선](docs/views/b-network.png) · [두 경로 비교](docs/views/b-routes.png) · [운반](docs/views/b-stones.png)|[k 계열](docs/map-b-build.md)|
|03 송곳니재|490 × 680 m|[두 봉우리](docs/views/c-play.png)|[수직](docs/views/c-north.png) · [사선](docs/views/c-relief.png) · [전체 동선](docs/views/c-network.png) · [두 경로 비교](docs/views/c-routes.png) · [운반](docs/views/c-stones.png)|[C 계열](docs/map-c-build.md)|

### 01 감돌벼루

초입에서 골짜기로 내려가 모닥불을 지나면 서쪽으로 돌아가는 길과 큰벼루를 타는 길을 비교할 수 있다. [갈림길 가까이](docs/views/a-way-choice.png)에서 두 입구를 볼 수 있다. 이전 버전의 [같은 벽에서 몸 가까이 본 화면](docs/views/a-close.png)과 [그대로 멈춰 위를 본 화면](docs/views/a-look.png)을 보면 다음 돌출부가 어디서 드러나는지 알 수 있다.

![감돌벼루에서 큰 벽을 올라 본 산세](docs/views/a-play.png)

[![감돌벼루 전체 동선](docs/views/a-network.png)](docs/views/a-network.png)

### 02 도래골

마른소에서 낮은 물길과 오르막이 갈라진다. 주름벽 옆 되굽이로 올라가면 본길과 만난다. 벽을 직접 타면 세 번째 돌출부에서 곶감을 챙길 수 있다.

![도래골에서 벽에 붙은 채 올려다보는 모습](docs/views/b-play.png)

[![도래골 전체 동선](docs/views/b-network.png)](docs/views/b-network.png)

### 03 송곳니재

두 송곳니가 보였다가 가려지는 고갯길이다. 마당에 들어가기 전에 왼쪽으로 갈라지는 길은 서쪽 골로 이어진다. 벽의 왼쪽과 오른쪽을 오를 때 만나는 길이 다르다. 돌을 든 채 벽을 탈 수 있다. 동쪽 골과 아래쪽 길은 돌아오며 탐험할 때 선택할 수 있다.

![송곳니재 마루에서 보이는 두 봉우리](docs/views/c-play.png)

[![송곳니재 전체 동선](docs/views/c-network.png)](docs/views/c-network.png)

이전 버전의 [돌을 든 채 골 입구에서](docs/views/c-carry-start.png) · [비탈을 돌아](docs/views/c-carry-turn.png) · [다음 길을 보는 장면](docs/views/c-carry-exit.png) · [48초와 56초 시야 비교](docs/validation.md#송곳니재)

## 실행

저장소 루트에서 첫 명령으로 전체 여정을 시작한다. 아래 세 명령은 개별 맵을 빈 진행 상태로 열 때 사용한다.

```sh
godot --path .
godot --path . res://maps/a.tscn
godot --path . res://maps/b.tscn
godot --path . res://maps/c.tscn
```

|행동|패드 · Xbox 표기|키보드와 마우스|
|---|---|---|
|이동 · 달리기|왼쪽 스틱 · L3|WASD · Shift|
|시점 · 올려다보기|오른쪽 스틱|마우스 · 방향키|
|발도 · 점프 · 회피 · 발차기|X · Y · B · A|마우스 왼쪽 · Space · Q · F|
|상호작용 · 지도 · 메뉴|RB · View · Menu|E · M · Esc|

벽을 향해 밀어 붙은 뒤 위와 옆으로 움직인다. 회피를 누르면 손을 놓는다. 솟은 바위에 올라 서서 기력을 회복한다. 모닥불을 차서 표적을 멈추고, 벽을 10 m 이상 올라 정상에 서면 산군전 입구를 열 수 있다. 소원성취돌 네 개는 선택 사항이다. 돌은 한 번에 하나만 든다. 달리거나 점프해도 손에 남고, 등반할 때는 허리에 찬다. 발도하면 떨어뜨린다. 돌을 든 채 기도하면 이어 할 때도 손에 남는다. 기도굴에서 저장할 수 있다.

## 인계 자료

- [작업 범위](brief.md)와 [인수 검수 기준](docs/acceptance.md)
- [게임과 산악 자료의 출처](docs/sources.md)와 각 맵 제작 부록의 결정별 근거
- [지형](docs/terrain.md) · [암벽과 돌출부](docs/rock.md) · [카메라](docs/peek-check.md) · [조망과 능선](docs/horizon.md)
- [기도굴 저장](docs/save.md) · [불러오기](docs/load.md) · [검수 실행 결과](docs/evidence/routes.json)

맵별 제작 부록은 바꾼 순서와 당시 가설을 담는다. 현행 좌표는 `maps/*_data.gd`, 검수 결과는 [탐험](docs/discovery.md)과 [동선](docs/polish.md)을 기준으로 본다.

## 아트 보류 사유 확인

`status`는 현재 판정에서 종료값 2와 보류 사유를 반환한다. 과거 기록은 과거 실행본에서만 검증한다. [검사 재현 절차](tests/README.md)

```sh
tool=.agents/skills/saejae-level-review/scripts/stage.py
python3 -B "$tool" status docs/final/stage1.json
python3 -B "$tool" status docs/final/stage2.json
```

다음 단계에서는 Codex에 `$saejae-level-review`, Claude Code에 `/saejae-level-review`로 같은 절차를 지정할 수 있다. 저장소의 [검수 지침](AGENTS.md)과 [제작 지침](CLAUDE.md)에서도 스킬을 연결한다. 새 스테이지의 세 맵을 지정하고 빈 판정표로 시작한다. 이 단계의 수치와 판정을 이어받지 않는다.

[제작 스킬 목록과 호출 예시](.agents/skills/README.md)에서 지형·동선, 환경 아트, 지물, 통합 검증, 스킬 유지관리를 선택한다. 각 제작 절차에 해당 기능의 구현 경로와 실제 게임에서 재현하는 방법이 있다.
