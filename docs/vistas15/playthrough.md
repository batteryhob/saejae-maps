# 15맵 진행과 모듈 교체 검사

> 이 문서의 실행 수치와 모닥불 교체 기록은 당시 버전의 증거다. 현재 [인수 기준](../acceptance.md)과 [지형·외형 교체](../replacement.md)를 함께 확인한다.

한 스테이지에서 새 게임을 시작해 중간 위치 지정이나 강제 해금 없이 세 맵을 이어 걷는다. 각 스테이지 마지막 맵에서 보스 진입 신호를 한 번 확인한다. 스테이지마다 새 타이틀과 독립된 저장 프로필을 쓴다. 보스전, 스테이지 사이 전환, 모든 선택 경로와 초행자의 길 찾기는 이 검사의 범위 밖이다.

## 검수 결과

Godot 4.7.2에서 `main`의 정리 전 게임 파일 [e4152f8](https://github.com/batteryhob/saejae-maps/tree/e4152f8fda9b8289b4e27bf1397d30e1b41b6bd8)과 정리 후 [402daf1](https://github.com/batteryhob/saejae-maps/tree/402daf1e0043e0c1691f66a7a01f9e37ba4ad344)을 같은 입력으로 비교했다. 이후 검수 도구와 문서 변경은 게임 파일에 포함되지 않는다. [원본별 해시와 실측값](playthrough.json)에서 각 맵의 지형·충돌과 스테이지별 이동·이벤트·결과를 대조할 수 있다.

|타이틀에서 선택한 스테이지|통과한 출입구|거리|기록 틱|보스 입구 도달 조건 확인|
|---|---|---:|---:|---|
|1 · A→B→C|AB, BC|2,828.01 m|34,205|불과 등반 학습|
|2 · D→E→F|DE, EF|3,316.25 m|47,605|입구 잠김 확인 후 치마 회수·해금|
|3 · G→H→I|GH, HI|3,488.81 m|51,662|세 맵에서 흔적 조사|
|4 · J→K→L|JK, KL|4,107.55 m|67,882|강철이의 사연과 증표|
|5 · M→N→O|MN, NO|4,246.35 m|63,892|추가 수집 조건 없이 도달|
|**합계**|**10회**|**17,986.97 m**|**265,246**|**진입 신호 각 1회**|

모든 스테이지에서 `frames.jsonl`, `events.jsonl`, `result.json`이 전후 바이트 단위로 일치했다. 일반 완주 로그에는 양쪽 모두 엔진 오류가 없었다.

[별도 운반 검사](../../seonghwang/test_journey.gd)에서 각 스테이지의 두 출입구를 소원성취돌을 든 채 통과했다. 총 10회 운반했고 마지막 맵마다 돌 4개가 쌓였다. 15개 기도굴의 통로와 산비탈 연결, 암반의 외형·충돌 일치도 확인했다. 이 검사는 기도 저장과 불러오기를 포함하지 않는다.

당시 모닥불 외형 교체 검사에서 A→B→C→B→A를 두 번 왕복했다. 각 맵의 첫 모닥불 외형을 비워도 원본과 39,774틱의 이동 기록과 최종 결과가 일치했다. 외형에 카메라와 충돌체를 따로 넣은 두 사본은 모두 로딩 단계에서 거부됐다.

[배포 ZIP](https://codeload.github.com/batteryhob/saejae-maps/zip/ced218d3665a135e5966c282ba32d32376543995)은 인증 없이 다시 받았다. 임포트 전후 모두 868개 원본이 검수본과 바이트 단위로 일치했다. [새 프로필 검사](../../tests/first_launch.gd)로 타이틀에서 기본 선택을 눌러 A의 `start`에 한 번 도착했다.

### 지형을 바꾸지 않고 고친 문제

- 이웃 맵의 출입구와 저장 상태를 확인하는 코드는 [맵 데이터](../../src/map_data.gd)만 읽는다. HUD와 미니맵도 이 함수를 쓴다.
- 기도굴 암반의 발판은 [판정 원형](../../grotto/bank_rocks.tres)에서 읽는다. 외형의 메시·재질과 분리했다. 지형과 그림의 연결은 [교체 규칙](../replacement.md)에서 확인한다.
- 빠르게 맵을 떠나면 준비를 기다리던 식생·건물 작업을 끝낸다. D의 먹선과 안개는 해당 맵의 재질 사본에 입힌다. [이탈 검사](verify.md)에서 0·1·4틱 모두 공유 원본 15개가 유지됐고 4틱에는 정자 식생 476개가 배치됐다.
- D 전용 배치의 미사용 계절 분기와 예전 채색 자료를 정리했다. 실행 파일 목록에서 셰이더 27개, 공통 셰이더 코드 14개, 재질·모델 5개, 생성된 UID 3개를 제외하고 모듈과 판정 자료 4개를 추가했다. 총 913개에서 868개로 줄었다.
- [숲길 검수본](../../tools/woodland/review/README.md)에서 예전 조명 패치와 덧꽃잎을 제거했다. 원래 게임 파일 868개를 유지하고 A~F의 14곳을 다시 확인했다.

### 물리와 화면의 분리

1.5 m 격자에서 지형과 보행 가능 면적, 절벽·경로·전투터 측정값은 전맵에서 동일했다. 보행 가능 면적의 합은 920,034 m²다. 고정 충돌 도형 2,857개와 상호작용 영역 도형 465개의 맵별 해시는 정리 전후와 환경 아트 장면 109개를 비운 사본에서 모두 일치했다.

|연속 장면 교체 시점|정리 전 오류 행 수|정리 후 오류 행 수|
|---|---:|---:|
|조작 가능 신호를 받은 직후|44,753|0|
|다음 물리 프레임|13,218|0|

빠른 이탈을 재현하려고 일반 이동보다 일찍 다음 맵을 연 검사다. 반복 출력된 로그도 한 줄씩 세었으므로 숫자는 고유 결함 수와 다르다.

## 실제 게임 화면

왼쪽은 정리 전 `e4152f8`, 오른쪽은 정리 후 `402daf1`이다. Godot 4.7.2 GL Compatibility에서 게임 카메라로 촬영했다. [촬영 도구](../../tests/vistas15/shots.gd)로 위치를 맞췄다. 플레이어는 현재 탐험판의 회색 시험 모델이다.

두 버전에서 캐릭터 발 위치, 접지, 카메라 좌표, 회전과 시야각이 일치했다. 960×540 원본의 RGB 값을 비교하면 13장 중 9장이 같았다. D 기도굴은 3픽셀, E 기도굴은 16픽셀, 정자는 13픽셀, 성황당은 9픽셀이 달랐다. 아래는 크기를 줄인 비교용 JPEG다.

### 봄의 재질과 안개

위에서부터 D 기도굴·정자·성황당, E 기도굴·정자·성황당 순서다. 각 버전에서 D를 먼저 연 뒤 E로 이동했다.

[![D와 E 여섯 시점 변경 전후](gallery/spring-compare.jpg)](gallery/spring-compare.jpg)

### 다른 계절의 지형과 건축

위에서부터 A 기도굴, G 기도굴, K 기도굴·정자, M 기도굴·정자, O 기도굴 순서다. 화면 비교는 이 표본에 한정한다.

[![A G K M O 일곱 시점 변경 전후](gallery/seasons-compare.jpg)](gallery/seasons-compare.jpg)

## 입력 재생

Godot 4.7.2와 Python 3.10 이상, Pillow를 설치한 환경에서 개발 저장소 최상위에서 Bash로 실행한다. 게임 파일 변경분을 먼저 커밋한다. 가져오기 전 게임 파일 목록을 고정하고 검사가 끝날 때까지 각 사본과 로그를 실행한 경로에 보존한다. 실행 인자에 남은 절대 경로가 검사 대상이다.

```bash
set -euo pipefail
out=$(mktemp -d)
echo "$out"
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
qa=tests/spring/qa-travel
python3 -B tests/vistas15/inventory.py --copy "$out/game" > "$out/inventory.json"
cp tests/plans/gate-left.json "$out/1.json"
cp "$qa/plans/cross/gate-main.json" "$out/2.json"
python3 -B tests/summer/route.py > "$out/3.json"
for s in 4 5; do
  python3 -B tests/highpass/travel/route.py --stage "$s" > "$out/$s.json"
done
runs=()
for s in 1 2 3 4 5; do
  python3 -B "$qa/play.py" --pad --tail --stage "$s" --source "$out/game" \
    --timeout 5400 --out "$out/run-$s" "$out/$s.json" > "$out/$s.log"
  runs+=("$(head -n1 "$out/$s.log")")
done
python3 -B "$qa/review.py" --all-stages "$out/inventory.json" "${runs[@]}" > "$out/review.json"
```

[검사기](../../tests/spring/qa-travel/review.py)는 파일 해시, 진입 위치와 포털 순서, 진행 조건, 틱 기록과 종료 신호를 대조한다. 계획에 지정한 이동을 게임패드 입력으로 재생한다. 이동 거리는 캐릭터가 이동한 3차원 거리이며 실제 플레이 시간은 사람마다 다르다.

## 지형과 그림의 경계

지형을 수정하면 같은 입력 경로로 다시 달려 위치 차이를 검토한다. 아트만 바꾸면 지면·벽·기도굴·다리 등 고정 충돌과 상호작용 영역은 그대로여야 한다. 같은 Godot 빌드에서 아래 검사를 변경 전후 한 번씩 실행한다. 두 폴더의 `physics.txt`를 `diff -u`로 대조한다.

```bash
python3 -B tests/vistas15/architecture.py --negative --isolated --bare "$out/inert"
python3 -B tests/skin_check.py --source "$out/game" --adversarial
python3 -B tests/skin_check.py --source "$out/game"
godot --headless --path "$out/game" --import
python3 -B tests/vistas15/inventory.py --check-tree "$out/game" > "$out/imported.json"
cmp "$out/inventory.json" "$out/imported.json"
godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/collision_digest.gd" > "$out/physics.log" 2>&1
if grep -m3 'ERROR:' "$out/physics.log"; then exit 1; fi
grep '^SCENE ' "$out/physics.log" > "$out/physics.txt"
test "$(wc -l < "$out/physics.txt")" -eq 15
godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/collision_digest.gd" -- --immediate > "$out/early.log" 2>&1
if grep -m3 'ERROR:' "$out/early.log"; then exit 1; fi
grep '^SCENE ' "$out/early.log" > "$out/early.txt"
cmp "$out/physics.txt" "$out/early.txt"
godot --headless --path "$out/inert" --import
godot --headless --path "$out/inert" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/collision_digest.gd" > "$out/inert.log" 2>&1
if grep -m3 'ERROR:' "$out/inert.log"; then exit 1; fi
grep '^SCENE ' "$out/inert.log" > "$out/inert.txt"
cmp "$out/physics.txt" "$out/inert.txt"
```

- [파일 의존성](../../tests/vistas15/architecture.py)은 명시된 리소스 경로와 맵별 필수 파일을 확인한다. 동적 경로를 추가하면 필수 목록과 누락 검사를 함께 고친다.
- `--isolated`는 지형·이동·진행·상호작용 코드와 물리 장면을 외부 아트나 임포트 캐시 없이 불러온다. `--bare`는 별도 사본에 물리 조각과 게임 코드를 복사하고 맵별 아트 장면 자리에 자식 없는 `Node3D`만 넣는다. 실제 게임에서는 필수 장면이 누락되면 계속 오류로 처리한다.
- [외형 교체](../../tests/skin_check.py)는 A→B→C→B→A를 기본 상태와 세 맵 각각의 서낭돌 기단 외형을 비운 상태로 왕복한다. 카메라와 충돌체를 넣는 실패 사례는 따로 검사한다.
- [빠른 장면 교체](../../tests/vistas15/collision_digest.gd)는 조작 가능해진 다음 물리 프레임에 도형 종류, 물리 서버 데이터, 위치·회전·배율, 레이어·마스크와 비활성 여부를 기록한다. `--immediate`는 조작 가능 신호를 받은 자리에서 바로 다음 맵으로 전환한다. 노드 이름은 무시하고 겹치는 도형의 개수는 보존한다. 캐릭터 움직임과 스킨의 시각적 일치는 각각 위의 입력 재생과 [일반 카메라 촬영](verify.md)으로 확인한다.
