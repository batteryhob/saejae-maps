# 문경새재 · 1~5스테이지 탐험맵

[이전 판 ZIP · Godot 4.7.2](https://codeload.github.com/batteryhob/saejae-maps/zip/ced218d3665a135e5966c282ba32d32376543995) · [15맵 진행 검사](docs/vistas15/playthrough.md) · [게임 화면](docs/seasons/README.md) · [맵별 상공도](docs/preart/checks/space.png)

최신판은 이 저장소의 해당 브랜치를 받은 뒤 Godot 4.7.2에서 `project.godot`을 열고 가져오기가 끝나면 실행한다. 타이틀에서 좌우로 스테이지를 고른다. 저장은 스테이지마다 독립이며 기도굴에서 기도한 시점부터 이어진다.

## 탐험 순서

|스테이지|세 맵의 이동 순서|보스 입구를 여는 조건|
|---|---|---|
|1 · 밤에서 새벽|A 감돌벼루 → B 도래골 → C 송곳니재|10m 이상 등반해 위에 서기|
|2 · 꽃잎 흩날리는 봄|D 너럭여울 → E 겹굽이벼랑 → F 감투바위재|F에서 성황신의 치마 수거|
|3 · 여름 장마|G 물안개골 → H 층층폭포 → I 용추물목|세 맵에서 흔적 하나씩 조사|
|4 · 가을 노을과 산불|J 억새너울 → K 가랑잎골 → L 노을고개|J에서 강철이의 사연 듣기, L에서 승천을 도울 증표 찾기|
|5 · 깊어지는 눈|M 공깃돌골 → N 윷가락봉 → O 학둥지봉|별도 수집 조건 없음|

한 스테이지 안에서는 세 맵을 자유롭게 오간다. 마지막 맵에서 `boss_reached`가 발생하면 이 프로젝트의 탐험이 끝난다. 보스전과 다음 스테이지 연결은 본편 범위다. 다음 세 맵을 보려면 다시 실행해 타이틀에서 선택한다.

탐험과 별개로 [보스전 지형 네 곳](boss/README.md)을 각 장면에서 직접 답사할 수 있다.

억새여우는 맵마다 두 장소를 알려 준다. 지도는 직접 걸어 다니며 밝힌다. 소원성취돌 네 개를 모으는 일은 선택이다. 돌은 한 번에 하나만 들고 달리거나 점프할 수 있다. 등반 중에는 허리에 차고 땅에서는 상호작용으로 내려놓는다. 기도굴 앞 기단에 쌓은 개수는 같은 스테이지의 세 맵에서 공유한다.

갈림길에서 [휘어진 장승](waymark/forks.json)은 성황당 쪽을, 나무 이정표는 출구 쪽을 가리킨다. 이정표의 [앞면](docs/vistas15/gallery/waymark-type.jpg)에만 현 스테이지 마지막 지명과 남은 거리를 리 단위로 적었다. [모닥불](art/shared/campfire/README.md)은 마당 14곳에 놓인 풍경 요소다. 용추물목의 폭우 속에는 꺼진 장작이 있고 산불 구역인 가랑잎골과 노을고개에는 놓지 않았다.

가을 마당 13곳에는 낙엽더미, 겨울 마당 17곳에는 눈더미가 하나씩 있다. [길목·마당 지물 5종의 맵별 수량과 제작 파일](waymark/README.md)에서 배치와 크기를 확인할 수 있다.

## 조작

|행동|패드 · Xbox 표기|키보드와 마우스|
|---|---|---|
|이동 · 달리기|왼쪽 스틱 · L3|WASD · Shift|
|시점 · 올려다보기|오른쪽 스틱|마우스 · 방향키|
|점프 · 회피|Y · B|Space · Q|
|상호작용 · 지도 · 메뉴|RB · View · Menu|E · M · Esc|

벽을 향해 밀어 붙은 뒤 위와 옆으로 움직인다. 솟은 바위에 올라서면 기력을 회복한다. 회피를 누르면 손을 놓는다.

## 작업할 곳

[아트 에셋 검수와 맵별 설치표](docs/vistas15/asset-audit.md)에서 원본, 켜짐 규칙, 교체 절차를 확인한다. 기본 검사는 `python3 -B tests/vistas15/check_assets.py`, 15맵 현장 검사는 같은 명령에 `--full`을 붙인다.

|변경 대상|원본과 검사|
|---|---|
|지형·동선·수계|`maps/<map>_data.gd`, `src/geo/` · [높이와 배치 조회](docs/hydro/api.md)|
|장승과 이정표·모닥불|[갈림길 배치](waymark/forks.gd) · [모닥불 위치와 거리](art/shared/campfire/README.md)|
|충돌·건축|`pieces/<map>/` · [교체 규칙](docs/replacement.md) · [설치표](docs/vistas15/README.md)|
|그림·계절·식생|`art/` · [자연물](art/WOODLAND.md) · [제작 도구와 재검](tools/woodland/HANDOFF.md)|
|플레이·저장|`src/player/`, `src/props/`, `src/journey.gd` · [본편 연동](docs/contracts.md)|
|검수·인계|`tests/` · [재현 절차](tests/README.md) · [새 스테이지 검수 스킬](.agents/skills/saejae-level-review/SKILL.md)|

[작업 범위](brief.md) · [인수 기준과 과거 반려 사유](docs/acceptance.md) · [자료 출처](docs/sources.md) · [작업 지침](AGENTS.md) · [제작 지침](CLAUDE.md)

[제작 스킬 목록과 호출 예시](.agents/skills/README.md)에서 지형·동선, 환경 아트, 지물, 통합 검수, 스킬 유지관리와 스테이지 인계 절차를 선택한다.

### 이전 판의 근거

[초기 세 맵의 갈림길](docs/wayfinding.md) · [여우와 기도굴](docs/discovery.md) · [1·2스테이지](docs/final/README.md) · [여름](docs/summer/technical/README.md) · [가을](docs/autumn/README.md) · [겨울](docs/winter/README.md) · [계절별 식생 비교](docs/seasons/vegetation.md)

과거 실행 결과와 위치는 당시 버전에만 적용한다. 최신 배치는 각 맵의 데이터와 장면에서 확인한다.
