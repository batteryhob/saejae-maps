# 새재 1~6번 맵의 환경 아트 연결

[1~6번 자연물 복구, 배치 수치와 회귀 검사](review/restored/README.md)

이 브랜치의 작업물은 `art-lab/` 안에 있고 Godot 프로젝트에서는 무시된다. [아트 보존본](README.md)과 동일한 D 키트에서 별도의 검수용 프로젝트를 만든다. 생성 폴더를 원맵으로 덮어쓰지 않는다.

| 모드 | 1~3번 · A~C | 4번 · D | 5~6번 · E~F |
|---|---|---|---|
| `foundation` | 늦겨울~초봄 설정 | 봄 설정 | 봄 설정 |
| `painted` | 같은 설정 | 봄 식생·바위·물 실험 | 같은 설정 |
| `study` | 잔설과 해빙, 첫 꽃 | 같은 봄 세트 | 봄 숲과 바위, 길 |

기본값은 `foundation`이다. 설정만 연결된 맵의 지형은 원래 모습으로 남는다. [여섯 맵 연구](review/README.md)는 `study`를 명시해 별도 사본에서만 실행한다. 배치는 최종 맵의 지형·수면·보호 구역을 받고 새로 계산한다. 맵 디자이너의 아트 투입 승인은 별도다.

`painted`와 `study` 사본 제작에는 C++17 컴파일러(`c++`)가 필요하다. 나무와 바위는 사본 제작 중 [전수 검사 및 재배치](review/placement/README.md)를 거친다. 결과물 옆의 `placement.json`에서 맵별 마지막 검사의 `flaggedByPass` 값이 0인지 확인한다. 이어서 [풀·억새](review/placement/meadow.md)와 [꽃·고사리·관목 등 하층식생](review/placement/flora.md)의 바위 관통을 검사하고 재배치한다. 같은 보고서에서 `meadow.flaggedByPass`와 `flora.flaggedByPass`의 마지막 값도 각각 0이어야 한다.

`study`와 `painted` 사본의 기본 재질은 [새재 채색](review/chae/README.md)이다. 먼저 나무와 바위, 풀, 하층식생의 위치를 확정한 다음 각 맵의 `contact.res`에 밑동과 바닥의 국소 음영을 기록한다. 배치가 달라진 맵은 사본을 다시 만들어야 한다. `--look classic`으로 [산빛과 붓결](review/lookdev/README.md) 단계까지, `--look previous`로 그 전 단계를 재현한다. `foundation`의 내용과 원맵은 그대로다.

## 자연물 적용 범위

인계본 `9557ab2`의 지형·게임 로직과 상호작용물은 수정하지 않는다. 원맵의 플레이어와 HUD를 유지한다. 추가 표현은 지면, 암반, 초목, 하늘, 대기, 수면과 폭포로 한정한다. 이전 보존 키트에 있던 금줄, 종이 장식, 돌탑과 바닥 문양을 빌드에서 제외한다.

- 1·6번은 수위 미확정 하상에서 얻은 시각용 수면이다. 4번은 인계본의 수면과 낙차를 사용한다. 어느 쪽도 이동 규칙이나 충돌을 추가하지 않는다.
- 나무와 바위는 `Land.bars`에서 지형과 보호 시야를 검사한 뒤 모델 접촉을 보정한다. 반경 제한을 넘는 모델은 제외하고 작은 개체의 실제 크기를 다시 검사한다. 원맵 고정물과 별도 충돌면을 가진 절벽 상단은 일반 자동 배치와 구분한다.
- 4번은 수계와 길에서 0.5m 간격의 지형 재질 마스크와 배치 원장을 다시 만든다. 다른 다섯 맵은 `siting.json`에 배치 차이를 보관한다. 새 인계본에서는 전체 검사를 재실행한다.

## 1. 인계본과 비교

전체 Git 이력, Node.js 18 이상, Python 3.9 이상, Godot 4.7.2를 쓴다. 루트에서 `MAP_SHA`에 맵 디자이너가 넘긴 커밋의 40자리 SHA를 넣는다. 지금 재현할 수 있는 기준은 아래 버전이다.

```sh
MAP_SHA=9557ab2ac514a2445e801912d6d0b817f97d1f43
git fetch origin handoff/saejae-af
node art-lab/tools/art-check.cjs "$MAP_SHA"
node art-lab/tools/test-art-check.cjs
python3 -B -m unittest discover -s art-lab/tools -p 'test_*.py'
```

이 검사는 Git에 저장된 파일과 현재 맵 데이터 형식을 읽는다. 출력에서 변경한 관찰점과 다시 점검할 구간을 확인한다. 기준본의 관찰점은 160곳, 보여야 하는 대상은 200건, 가려야 하는 대상은 157건이다. AB·BC·DE·EF는 양쪽을 함께 본다. 실제 시야 판정은 같은 카메라로 촬영해 별도로 한다.

## 2. 외부 경로에 사본 만들기

아트 도구는 이 브랜치에서 실행하고 입력은 인계본 전용 경로에서 읽는다. 출력은 **새 경로**를 사용한다. 4번과 여섯 맵을 채색할 때는 NumPy와 SciPy도 필요하다.

```sh
python3 -m pip install numpy scipy pillow
mkdir ../saejae-handoff
git archive "$MAP_SHA" | tar -xf - -C ../saejae-handoff
python3 -B art-lab/tools/prepare.py ../saejae-handoff ../saejae-base --mode foundation
python3 -B art-lab/tools/verify.py ../saejae-base --mode foundation
python3 -B art-lab/tools/prepare.py ../saejae-handoff ../saejae-spring --mode painted
python3 -B art-lab/tools/verify.py ../saejae-spring --mode painted
godot --path ../saejae-spring/project res://maps/d.tscn
```

- `raw/`는 원래 게임 파일, `project/`는 아트가 연결된 검수용 사본이다. `overlay/art/`에는 추가 파일만 들어간다. `manifest.json`에 사본의 입력과 추가 파일 체크섬을 남긴다.
- `painted`는 D, `study`는 A~F의 `placement.json`을 만들고 `manifest.json`의 `placementSha256`에 해시를 기록한다. `verify.py`는 맵 목록, 보정표별 이동·제외 수, 각 분류의 전후 수량과 남은 문제를 대조한다. 이전 버전의 두 모드에 이 해시가 없다면 새 경로에 사본을 다시 만든다. `foundation`에는 배치 보고서가 없어야 한다.
- `ground.tscn`이 기존 지형 표현 코드를 호출해 같은 면을 그리고, D의 경우 그 아래에 `Dressing`을 둔다. 소나무 외형은 나무 세 그루만 맡는다. 기존 플레이어, HUD, 카메라, 이동, 충돌, MSAA 설정을 유지한다. 화면 전체에 붓결을 올리는 사각형과 전환 키는 넣지 않는다.
- 압축 메시 안의 재질 참조도 Godot으로 다시 저장한다. 공통 식생과 그 재질·셰이더는 `art/shared/`, 배치와 해당 지형에 맞춘 자료는 `art/d/`에 둔다. 지형 로더 변경 시 공통 어댑터를 재검수한다. D 데이터, 기반 코드, 충돌 사본이 바뀌면 기존 배치의 자동 이식을 막는다.
- `verify.py`는 맵별로 원본과 사본을 각각 열어 실제 충돌 형상과 출입구, 카메라를 대조한다. D에서는 소나무 외형을 임시로 빼고 다시 연다. 풀 전환 시험은 같은 위치의 풀 묶음이 같은 메시를 유지하는지, 경계 왕복으로 타일이 반복 생성되는지 확인한다. GPU 비용, 화면상의 깜빡임, 시야 통과 여부는 이 시험만으로 판정하지 않는다.

## 3. 승인과 원복

첫 적용 후보를 만들 때 확정된 맵의 검수용 브랜치에 `overlay/art/`만 추가한다. `node art-lab/tools/art-check.cjs MAP_SHA ART_SHA`로 두 커밋을 비교한다. 전체 파일 교체, 덮어쓰기와 기존 파일 삭제는 허용하지 않는다. 영상과 이동 검수 후에만 합친다. 보류 시 검수 사본만 분리하고 원본 커밋을 다시 연다.

봄 화면에서는 진입부, 첫 여울, 서쪽 골, 합류점과 폭포, 절벽 위, 기도굴을 같은 구도에서 비교한다. 수심이나 디딤면을 바꿀 필요가 있으면 해당 구간을 맵 설계로 돌려보낸다. 플레이어 가림, 그림자와 풀의 전환, 반복 수형, 성능 검수는 계속 남는다.

## 같은 카메라의 봄 화면 비교

Linux에서 X11 또는 Xvfb를 사용한다. Godot의 게임 카메라로 4번 지점 열두 곳에서 원본과 봄 사본을 각각 1280×720으로 렌더링한다. 플레이어·카메라의 위치와 방향, 시야각을 대조하고 한쪽에서 화면이 누락되거나 원본과 완전히 같으면 중단한다. 이 비교는 구도와 적용 여부를 검증한다. 시각적 완성도는 사람이 확인한다.

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a python3 -B art-lab/tools/capture.py ../saejae-spring ../spring-shots
```

이 브랜치의 변경을 검사하는 GitHub Actions 작업은 읽기 권한만 사용한다. 생성한 아트 패키지와 비교 이미지에는 보존 기간이 있으므로 소스, 검사 스크립트와 기존 D 키트는 Git에 별도로 유지한다.


## 계절 연구 사본 재현

기준판과 검수본을 구분한다. `runtime/study.sha256`은 기준판의 게임 파일 49개를 고정한다. 변경한 맵의 적합성을 확인할 때까지 기존 값으로 되돌려 우회하거나 새 해시만 받아들이지 않는다. `waterChanges`의 이전 용도와 새 용도를 확인한다. 같은 ID에서 좌표나 폭을 바꾼 행도 표시되며 수면이 연결됐다는 검사는 따로 필요하다.

```sh
python3 -B art-lab/tools/prepare.py ../saejae-handoff ../six-study --mode study
python3 -B art-lab/tools/verify.py ../six-study --mode study
python3 -B art-lab/tools/movement.py ../six-study ../six-movement
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a python3 -B art-lab/tools/entries.py ../six-study ../six-entries
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a python3 -B art-lab/tools/capture.py ../six-study ../six-d
godot --path ../six-study/project res://maps/a.tscn
```

[배치와 거리 전환 검사 결과](review/placement/audit.md)를 참고한다. 검수 명령은 순서대로 실행한다. `verify.py`의 소나무 분리 시험 중에는 해당 조각이 잠시 사라진다. `entries.py`는 맵마다 기본 진입 위치에서 100, 209, 269틱에 찍는다. 비교한 항목은 플레이어와 카메라의 변환, 시야각, 접지다. `capture.py`의 D 추가 구도는 검수용 좌표에 플레이어를 놓고 촬영한다.

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a godot --path ../six-study/project --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --resolution 640x360 --disable-render-loop --fixed-fps 60 --script "$PWD/art-lab/tools/lod/check.gd" -- --meadow-render
mkdir ../six-walk
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a godot --path ../six-study/project --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script "$PWD/art-lab/tools/lod/walk.gd" -- "$PWD/../six-walk"
ffmpeg -framerate 20 -start_number 1 -i ../six-walk/%04d.png -c:v libx264 -crf 15 -pix_fmt yuv420p -movflags +faststart ../six-walk.mp4
```

`python3 -B art-lab/tools/check_candidate.py ../six-study <후보_저장소> <기준_SHA> <후보_SHA>`로 후보 커밋의 게임 파일과 추가한 아트 파일 전체를 검수 사본과 대조한다. 디자이너 검수본의 연결 검사에는 `prepare.py <검수본_경로> ../new-hosts --mode foundation`과 `verify.py ../new-hosts`를 사용한다.


### 비교 파일과 맵별 풀 재질 검사

`entries.py`와 `capture.py`가 만든 폴더를 합쳐 망 연결 없이 열리는 HTML을 만든다. Godot의 실제 캡처를 WebP로 변환하므로 ImageMagick의 WebP 지원이 필요하다. 아래 명령은 기준 지형과 현재 연구 사본을 비교한다.

```sh
python3 -B art-lab/tools/gallery.py ../six-entries ../six-d ../six-review.html
```

이전 캡처가 있으면 위 명령 뒤에 `--prior-study ../older-entries/study --prior-spring ../older-d/spring`을 덧붙인다. 기존 캡처를 사용할 때는 3·5·6번의 진입과 이동, 4번 관찰점의 인물 및 카메라 기록이 일치해야 한다. 이번 비교에는 3·5·6번의 `17a37ab` 상태와 4번의 앞선 봄 캡처를 넣었다.

`verify.py --mode study`가 `check_season_cache.gd`를 자동으로 실행한다. 4번의 재질을 메모리에 둔 채 5·6·3·2·1번을 차례로 불러와 그늘 정보가 섞이는지, 각 맵의 풀이 타일 경계에서 반복 생성되는지 확인한다. 실제 출입구를 통과하는 조작 시험은 별도다.
