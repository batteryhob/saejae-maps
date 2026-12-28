# 1~3스테이지 A~I 공통 코드 정리

[게임 전용 Godot 프로젝트 ZIP](https://codeload.github.com/batteryhob/saejae-maps/zip/da502ca1cdee1723b30129cac823474de04dc44f) · [변경 코드](https://github.com/batteryhob/saejae-maps/compare/6cb446fabde9c806def4500cb1de65601d9a7f4c...f89128c45e17810407e80e8df2305758feac4123) · [교체 방법](../replacement.md) · [아트 배치 조회](../hydro/api.md)

Godot 4.7.2에서 ZIP을 풀어 `project.godot`을 연다. 타이틀에서 1·2·3스테이지를 고른다. 이 버전은 아트 제작 전의 기술 검수본이다. 계절 미술과 실제 적 AI, 초행자 관찰 및 최종 아트 착수 판단은 별도다.

## 무엇을 어디에서 바꾸는가

|담당 파일|소유하는 값과 동작|인계 시 유지할 규칙|
|---|---|---|
|`maps/*_data.gd`, `maps/*_water.gd`|배치, 길과 절벽, 출입구 및 수로의 기준선|맵 9개와 수계 원본 4개를 포함해 `maps/` 22개 파일은 변경하지 않았다.|
|`src/geo/ground.gd`, `wall.gd`, `water.gd`|높이와 법선, 지형 삼각형과 이동 가능한 칸, 벽면과 하상|능선 공통값은 능선당 한 번 저장한다. 물가의 위치 비율은 수면 조회와 가장자리 계산에서 같은 식을 쓴다.|
|`src/geo/land.gd`, `src/schema.gd`|식생·암반 배치 허용과 맵 규약 검사|두 곳이 `ground.flood()`를 공유한다. 경사 한계와 금지 영역은 각 호출자가 지정한다. 배치 도구는 기존 `Land.of(world)`를 계속 쓴다.|
|`src/map_root.gd`|조각별 소유 맵과 교체 경로, 물리 조각, 도착 검사|다른 맵으로 가져간 돌은 출처 맵의 파일을 찾는다. 새 그림은 `art/`, 판정은 `pieces/`에 둔다.|
|`src/journey.gd`, `player/`, `props/`|저장 상태, 조작과 접지, 상호작용|빈손과 이미 쌓인 돌의 중복 검사를 정리했다. 발차기 후 재사용과 같은 전투터 판정은 공유하고 불씨·돌·물의 타격 범위는 각각 유지했다.|
|`src/view/`|그림, 지도, HUD|지도와 HUD는 이웃 맵 데이터를 함께 읽는다. 안개 칸은 맵, 돌 한도는 Journey, 모닥불 표현 거리는 실제 발차기 설정을 따른다. G~I의 `Water.tscn`은 기본 지면에서 물만 바꿀 때 쓴다.|

### 교체 지면에서 반복 이동하던 문제

`pieces/<map>/ground.tscn`에 물리 레이어는 맞지만 문 안쪽의 바닥이 없는 1 m 상자를 넣었다. 첫 이동은 문이 부르는 `Journey.travel()`로 시작했다. 도착 뒤 3,600틱 동안 입력을 주지 않고, 접지가 정상일 때 뒤로 걸어 돌아왔다.

|구간|수정 전 60초 동안 전환|수정 후 60초 동안 전환|수정 후 복귀|
|---|---:|---:|---|
|A→B|17회|최초 1회|입력 후 A로 복귀, 돌 유지|
|D→E|18회|최초 1회|입력 후 D로 복귀, 돌 유지|

원인은 도착 위치에 설 바닥이 없어 문 판정 안에서 추락과 복귀가 반복된 것이었다. 이웃 맵에 내려놓은 돌의 위치도 사라졌다. 이제 각 출입구와 관문에서 안쪽 6 m 지점의 바닥을 물건 배치 전에 검사한다. 한 곳이라도 빠지면 해당 지면을 거부하고 기본 충돌로 돌아간다. 이 경우만 물리 두 틱을 더 기다린다. 정상 교체와 기본 지면은 두 구간 모두 왕복·돌 기록·접지 검사에 통과했다. 시작 위치와 기도굴, 문까지 접근하는 길 전체의 면 상태는 새 충돌을 넣을 때 따로 살핀다.

## 검수판과 인계판

- 기준판 `6cb446f`에서 통합판 `b7a3afc`까지 이동·화면·출입구·교체를 검증했다. [이전 측량](../summer/technical/after/space.json)과 [새 측량](space.json)의 아홉 맵별 격자 지문과 세 스테이지 지표가 모두 같다.
- 마지막 소스 `f89128c`는 `schema.gd`의 `_figures()`만 더 고쳤다. 스테이지 간 도형 중복을 검사할 때만 호출한다. 다음 점을 읽기 전에 좌표를 검증한다. 잘못된 좌표를 넣었을 때 생기던 스크립트 오류 18건을 모두 없앴고, 정상 좌표열 739개의 비교 문자열과 순서는 같았다. 이전 검수판의 화면과 조작 기록을 이 변경 뒤 다시 촬영한 것으로 세지 않았다.
- [인계판](https://github.com/batteryhob/saejae-maps/tree/da502ca1cdee1723b30129cac823474de04dc44f)은 마지막 소스에서 게임 파일만 추렸다. 프로젝트 전용 60개는 3,167,319바이트에서 3,167,352바이트로 33바이트 늘었다. `src/`는 16개 파일에서 282줄을 지우고 248줄을 추가했다. 총 14,050줄에서 14,016줄로 줄었다.
- 삭제할 게임 에셋은 없었다. 전체 60개 중 58개는 프로젝트에서 직접 또는 동적으로 읽고, 남은 두 파일은 외부 배치 API `land.gd`와 한글 글꼴의 `OFL.txt`다. 기준판의 중복 파일 28묶음은 검수 증거 22묶음과 각 시험에서 쓰는 도구 6묶음이다. 기존 두 `.gdignore`와 함께 유지했다. 새 프로필에서 문서와 테스트 폴더의 임포트 생성물은 0개였다.

## 전후 검증

아래는 같은 Godot 빌드에서 비교한 결과다. [검사별 지문](checks.json)에 통합판과 GitHub에서 다시 받은 ZIP의 지문을 구분했다.

|검사|결과|
|---|---|
|[장면 구성](geometry.json)|기준판을 두 번 실행하고 통합판과 임포트한 인계판을 대조했다. 맵마다 5종, 총 45개 지문이 같다. 메시 3,211개, 물리 모양 1,832개, 기준점 999개, 상호작용 물체 257개를 포함한다.|
|[렌더링](screens.json)|기준판과 통합판의 진입·이동·상공·경사·조망 화면 63쌍에서 다른 RGBA 화소 0개. GL Compatibility, Mesa llvmpipe, Xvfb에서 1280×720과 1440×1440으로 촬영했다.|
|[배치와 물길](sites.json)|8 m 간격 배치 45,842칸에서 충돌과 불일치 0건. 발차기 보호 표본 420개 오류 0건. D·G·H·I의 물길 26개와 낙차 13개는 이전 수면과 단면 결과를 유지했다.|
|지형과 충돌|A~C 지형 광선 146,598개 누락 0개. 절벽 상단 231,198개 누락 및 12.5 cm 초과 단차 0개. A의 충돌 교체 21건과 A↔B, D↔E 도착 바닥 6건 모두 예상대로 작동했다.|
|[그림 교체](../replacement.md)|A~I 모두 기본·교체·복구 후 동작 기록이 일치했다. G~I는 물과 지면을 조합한 6개 상태에서 시험용 조각 85개를 교체했다. 원복 후 다른 화소 0개. D·E에는 다리가 없고 E에는 소나무가 없어 해당 조각의 잘못된 입력 시험은 제외했다.|
|인계판|GitHub ZIP 1,161,504바이트. 파일 60개의 내용 일치. 임포트 전후 한글과 타이틀 선택 순서 `1→2→3→3→2→1` 확인. 퀘스트 63건, 스테이지 규약 80건, 저장 164건 모두 통과했다. 새 게임과 두 차례 이어하기에서 `saves-cross`의 프레임과 이벤트가 통합판과 일치했다.|

### 실제 입력과 화면

[패드 입력 결과](plays.json)는 통합판에서 다시 실행한 대표 계획 11개, 16구간, 440,504틱이다. 같은 입력의 프레임과 이벤트 기록을 각각 비교했다. 전투터 검사는 별도로 집계했다. [기존 1·2스테이지 기록](../final/README.md)과 [여름 33개 계획](../summer/technical/after/paths.json)의 전부를 새 ZIP에서 재생한 것은 아니다.

|진입 화면|통합판 패드 재생|전투터 별도 검사|
|---|---|---|
|[A](../final/views/a.png) · [B](../final/views/b.png) · [C](../final/views/c.png)|3개 계획, 136,658틱. 관문, 왕복, 돌 운반|통합판 모닥불 8곳. 그림 교체 전후와 복구 후 표적·발차기·회피 기록 일치|
|[D](../final/views/d.png) · [E](../final/views/e.png) · [F](../final/views/f.png)|2개 계획, 79,016틱. 첫 탐험과 관문|인계판 돌차기 10곳, 80건, 70,673틱. [기존 기록](../final/combat.json)과 프레임 일치|
|[G](../summer/technical/shots/g_entry.png) · [H](../summer/technical/shots/h_entry.png) · [I](../summer/technical/shots/i_entry.png)|6개 계획, 224,830틱. 본길, 운반 등반, 여우, 여울, 저장·복귀|인계판 물차기 12곳, 96건. 회피 192회, 출구 왕복 40건, 44,172틱. 접지 이탈·벽 충돌 0건. [기존 기록](../summer/technical/after/combat.json)과 입력·이벤트 및 장소별 결과 일치|

진입 화면 링크는 이번에 촬영한 파일과 바이트까지 같은 기존 PNG를 가리킨다. [여름 플레이 시점과 상공도](../summer/technical/screens.md)도 함께 참고한다.

### 아트 교체 시 계속 확인할 점

- D의 `d_s3`와 `d_s7` 합류부에서 원본 단면끼리 이으면 젖은 폭 안에서 최대 5.79 cm가 벌어진다. 정리 전과 같은 값이다. [수계 API](../hydro/api.md)의 `flowline`과 `at`을 사용해 합류부의 실제 수면을 읽는다.
- 새 지면은 도착 지점 이외에 기도굴과 진입로도 직접 걸어 본다. 다음 스테이지는 벽과 능선이 가까운 구간에서 표면이 깎여 등반과 착지에 영향을 주는지 다시 확인한다.
- 교체 검사는 시험용 모델과 표적을 썼다. 최종 식생과 암반이 들어간 뒤 카메라 가림, 길 찾기, 사계절별 표현은 별도로 본다.

## 다시 확인하는 방법

출력과 사용자 프로필은 저장소 밖에 둔다. 개발 브랜치의 프로젝트 루트에서 `zip`을 다운로드한 ZIP의 경로로 지정한다.

```sh
python3 -B tests/spring/qa-contract/run.py
python3 -B tests/collision/probe.py
python3 -B tests/collision/arrival.py .
python3 -B tests/reaudit/space/run.py --check docs/cleanup/space.json
python3 -B .agents/skills/saejae-level-review/scripts/runtime_zip.py docs/cleanup/space.json --check "$zip"
```

[장면 지문 생성](../../tests/handoff/README.md) · [충돌 교체](../../tests/collision/README.md) · [1·2스테이지 재생](../final/reproduce.md) · [여름 패드와 교체 시험](../../tests/summer/README.md)

화면은 두 버전에서 `xvfb-run -a python3 -B tests/spring/qa-eye/capture.py --stage 1 --source . --tilt --out "$out/eye-1"`처럼 실행한다. 스테이지별로 출력 폴더와 번호를 바꾼다. 3스테이지에는 `--cases tests/summer/vistas.json`을 추가한다. `screens.json`의 지문은 PNG를 디코딩한 뒤 RGBA 순서의 바이트로 계산했다. `plays.json`에서 `final-story`는 `python3 -B tests/summer/route.py`의 출력이다. `saves-cross`와 `saves-all`은 `tests/summer/saves/`의 `cross.json`과 `all.json`을 쓴다.
