# 검사 절차와 판정표 키

## 동결한 판에서 실행하기

작업 시작 시 `git status -sb`, `git rev-parse HEAD`, `godot --version`, 여유 디스크와 RAM을 적는다. Godot 프로젝트와 검사 코드를 함께 고정한다. 각 후보에 새 경로와 독립 저장 프로필을 쓴다. 첫 판과 후보의 입력·프레임·맵 해시를 남긴다. 관측기가 실제 렌더와 다른 화면비를 쓰거나 이전 저장 파일을 읽으면 결과를 폐기한다.

기준 환경은 Godot 4.7.2, Python 3.10 이상, 60 Hz, 가로 1280×720이다. 이미지를 얻을 때는 디스플레이가 필요하다. 정적 검사와 실제 입력, 게임 카메라와 지도용 외부 관측자를 구별한다. `tests/README.md`와 각 하위 검사 README에서 인수·관찰 항목을 먼저 확인한다.

아래는 1스테이지 명령이다. 다른 스테이지에서는 **같은 의도의 새 경로를 작성**하고 맵 목록, 관문, 지물, 역할, 진입점과 검사 대상을 먼저 대조한다. 틀린 판이나 대상 0개로 성공한 커맨드는 증거에서 제외한다.

```sh
python3 -B tests/check.py
python3 -B tests/sight.py
python3 -B tests/network.py
python3 -B tests/network.py slope
python3 -B tests/cliff/run.py --out ../cliff-check
python3 -B tests/cliff/run.py --render --out ../cliff-render --compare ../cliff-check
python3 -B tests/handoff/probe.py --source . --out ../field-check
python3 -B tests/collision/probe.py
```

```sh
for path in high-left gate-right round-trip carry-climb west-fork stones-loop stones-waterfall b-return; do
    python3 -B tests/play.py "tests/plans/$path.json" || exit 1
done
for path in sight-a sight-b sight-c gravel-a side-b fork-c; do
    python3 -B tests/play.py "tests/plans/$path.json" || exit 1
done
for field in a b c; do
    python3 -B tests/shots.py "tests/plans/sight-$field.json" --out "../walk-$field" || exit 1
done
python3 -B tests/item_view.py --out ../item-normal
python3 -B tests/item_view.py --turns --out ../item-turns
python3 -B tests/fox/check.py --project . --atlas --keep ../fox-atlas
for path in high-left gate-right fox-turns stones-loop; do
    python3 -B tests/play.py --tail "tests/plans/$path.json" || exit 1
done
python3 -B tests/tail_pixels.py . ../fox-pixels abc
```

- `tests/viewpoints/README.md`에 지정 카메라, 도래골 직진, 오르막 측정 명령이 있다. `tests/README.md`에서 수관, 능선, 운반 및 장면 교체 항목도 확인한다.
- 프로세스마다 종료 코드, 엔진 오류, 시나리오 끝 명령, 기대 이벤트 수, 해시, 결과 개수를 읽는다. 출력 파일이 생겼다는 사실만으로 통과시키지 않는다. 동일 입력을 두 번 돌린 결과가 갈리면 먼저 입력·버전·물리 주기·관측기·저장을 대조한다.
- 메모리와 디스크를 확인하며 부하가 큰 검사를 제한한다. 동일한 가상 디스플레이의 캡처는 하나씩 실행한다. 화면을 찍을 때만 렌더링해도 입력 기록이 같아야 한다. 헤드리스 결과를 사진으로 표시하지 않는다.

## 맵마다 10개

|키|직접 확인할 증거|다시 제작할 상황|
|---|---|---|
|sources|판단 근거표, 확인한 실제 자료의 세부 위치, 계산의 전제와 결과|출처 없이 정한 거리·배치, 제작 후 끼워 맞춘 자료|
|relief|정북 상공도와 이동 카메라, 종단과 양옆 단면, 굽이·열림, 고정 방향 및 보정 달리기|직선 횡단, 배경만 산, 복제된 마당, 전 구간 같은 폭의 도랑|
|wayfinding|진입–차폐–재등장–갈림–보상–복귀, 같은 자리 비교, 회전 변형, 16∶9 사진|돌기 전에 고를 단서가 없거나 처음부터 숨겨진 보상이 노출됨|
|traversal|동선 목록과 검사 결과 차집합, 마당 두 축, 연결 양방향, 벽별 진입·상승·정상, 거꾸로 내려오기와 섞인 운반|한 줄만 통과, 등반 시 허공에 뜨는 접점, 경사에서 발이 끊김, 빠져나올 수 없는 틈|
|encounters|회피 반경·카메라·발차기 방향, 유효 타격과 실패 입력, 들어갔다 빠지는 경로와 전투 전후 선택|벽·소품이 회피 공간이나 공격 준비를 가림, 복제된 전투터|
|discovery|여우 지나치기와 찾아가기, 지도 전후, 돌 숨김·운반·적층, 장인 및 재료 사냥터 접근, 일반 수집물 확인|안개 자동 개방, 같은 목표 두 번, 본길에서 숨은 대상이 정면 노출, 우회 강제|
|art|원본과 시험 모델 교체 후 같은 입력, 수관·줄기·바위와 빈 공간, 등반벽 앞·뒤, 합류 모서리|그림이 세이브·충돌·시점의 주인이 됨, 교체 중 주행·손발·지도나 복귀가 달라짐|
|space|동일 축척, 보행 추정과 유효 폭, 직전 단계와 전판의 공간 차이|외곽 수치만 비교하거나 감소가 미해결|
|exploration|단서에서 선택·보상·귀환까지, 전투 전후의 선택 보존|지나치기만 확인했거나 우회가 사실상 강제|
|pacing|직행·등반·선택 탐험의 시간과 분량 근거, 초행 관찰|반복 검사나 임의 환산으로 분량 산정|

## 세 맵 공통 7개

|키|필수 확인|
|---|---|
|return|입구→세 맵→첫 맵 역순, 전환 짝과 고도, 출구 앞 기도굴과 되돌아오는 방향, 다음 스테이지 인계 신호|
|optional|서로 다른 두 관문행이 선택 탐험과 수집 없이 성공, 기획상 필수 튜토리얼·퀘스트 유지, 바닥 ID로 실제 우회 여부 대조|
|persistence|여우 포함·제외 두 방식으로 돌 4개 적층, 허리/손/발도/재수거, 다른 맵의 기단, 저장·종료·복원|
|replacement|정상과 비정상 교체 장면, 추가 카메라·충돌·동적 다리, 원복 후 상태, 본편 소유권 경계|
|clean_import|빈 프로필에서 압축본을 풀고 에디터 임포트와 시작 맵 실행, 공개 링크는 로그인 없는 환경에서 내려받아 해시 비교|
|progression|[규모·탐험·초행](space.md) 기준으로 같은 순서와 전판, 세 맵 간 편차와 성장 곡선 확인|
|first_play|세 맵 모두 무안내 초행과 독립 자유 탐험, 발견·포기·복귀·피로에 대한 관찰과 진술|

## 증거가 어긋날 때

1. 누락된 동안의 로그와 최초로 다른 프레임을 보존한다. 실행 명령, 버전, 맵 ID, 카메라, 실제 위치, 사전 상태, 기대와 관찰을 한 줄씩 보낸다.
2. 잘못된 측정기면 측정기를 고치고 기준판까지 같은 조건으로 다시 잰다. 실제 결함이면 해당 구간을 Claude Code에 반려한다. 제작자와 검수자가 각각 독립된 증거를 남긴다.
3. 수정된 구간만 빠르게 확인한다. 통과하면 반대 방향, 가까운 방향들, 보상 없이 지나가기, 상태를 바꿔 돌아오기를 시험한다.
4. 채택한 새 판에서 영향받은 공통 검사를 모두 다시 돌린다. 검사가 실패했는데 다른 경로로 바꿔 성공시킨 경우 원래 경로는 실패로 남는다. 배치가 의도적으로 바뀐 경우 입력 수정 전후와 이유를 따로 남긴다.

## 마지막 접근에서 물건이 사라지는 경우

`tests/plans/direct-b.json`은 도래골 선반 안쪽에서 곧장 다가가 물건을 줍는다. `tests/plans/reward-recovery-b.json`은 같은 위치에서 멈추고 몸·팔 가림을 확인한다. 다음 맵에서는 그 맵의 실제 물건과 각도를 쓴다.

```sh
python3 -B tests/play.py tests/plans/direct-b.json
python3 -B tests/item_view.py --plan tests/plans/direct-b.json --out ../item-direct
python3 -B tests/item_view.py --plan tests/plans/reward-recovery-b.json --out ../item-recovery --shots reward left right down
```

좌표를 바꿔 잘 보이는 사진을 얻었어도 처음 문제가 난 위치를 버리지 않는다. 복원 대조 화소, 발의 이동량과 카메라 회전각을 확인한다. 카메라를 조금 돌려도 물건을 다시 볼 수 없거나 상호작용이 불가능하면 반려한다.

## 아트 교체 전후의 시야

[조망 검사와 비교 화면](../../../../tests/viewpoints/README.md)에서 현재 판의 지상 위치를 골라 `scout.py`의 후보와 수동 검수 지점을 합친다. `vistas.py`로 촬영한 뒤 이미지·각도·거리·실제 진입 경로를 대조한다. `guide.py`의 시야 표시는 고정 카메라용이다. 이동 전체의 시야를 보장하지 않는다. [원본이 있는 장면의 검수](art-direction.md)를 따르고, 원본을 볼 수 없을 때는 제작자가 직접 원본을 확인했다는 기록을 남기지 않는다.
