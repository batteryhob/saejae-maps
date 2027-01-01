# 새재 1~6번 맵 성목 이식 도구

> [15맵 전수 조사](../../../docs/seasons/vegetation.md) · [A~I의 추가 식재와 재현법](infill/README.md). 아래는 최초 여섯 맵 이식 과정이다.

검수용 Godot 프로젝트의 성목 배치를 새로 계산한다. 나무가 도로를 따라 등간격으로 서 있는 구간을 줄이고, 기존 큰 나무 주변에 서로 다른 크기의 나무를 모은다. 원본 프로젝트는 읽기 전용 입력으로만 사용한다. 결과물은 새 폴더의 `game/`에 들어간다.

**성목을 줄여 어린나무나 관목으로 세우지 않는다.** 입력의 `art/shared/edge/<맵>.json`에 `young`이 남아 있으면 [`young.py`](young.py)가 사본에서 비우고 시작한다. 관목은 `art/shared/shrubs/`의 제 모델로 따로 심는다.

맵이 조금 바뀐 때에는 전체를 다시 만들지 않는다. [`refit/`](refit/README.md)이 영향을 받은 나무, 돌, 풀만 새 지형과 물가에 맞춘다. 배포된 A·B·C·F와 G·H·I의 장부는 아래 결과를 그 도구로 최신 맵에 맞춘 것이다. 따라서 [`art_check.py`](art_check.py)의 기준 해시는 `art/af-nature` 324fe9e의 맵과 아트를 넣은 검수본에서만 맞는다. 그 이식표는 `young` 328그루를 이웃으로 두고 고른 것이라 지금 도구로는 다시 나오지 않는다. 옛 표를 대조할 때는 그 판에 든 도구를 쓴다. 지금 배포하는 파일의 기준은 [따로](#촬영본과-실제-배포-자료-대조) 있다.

## 전체 생성

Linux에서 Godot 4.7.2 표준 빌드, C++17 컴파일러와 Python 3.12가 필요하다. 확인한 라이브러리 버전은 NumPy 2.3.5와 SciPy 1.17.0이다. 도구가 의존성을 설치하거나 네트워크에 접속하는 단계는 없다. `godot`과 `g++`을 PATH에서 찾거나 `--godot` 옵션과 `CXX` 환경 변수로 각 실행 파일 경로를 지정한다.

저장소 루트에서 실행한다. 전체 생성과 추가 식재, 지형 보정은 [배포 파일 규칙](../../../.agents/skills/saejae-level-review/scripts/runtime_files.py)을 공유한다. 건축물·충돌·텍스처 가져오기 설정을 사본에 함께 담는다. [촬영 단축키](../review/README.md)는 배치 계산에 필요하지 않다.

```sh
python3 tools/woodland/placement/run.py --game . --out ../grove-build
python3 tools/woodland/placement/art_check.py ../grove-build
```

- 입력은 여섯 맵, 식재 데이터, 수종별 모델, `grove_layout.gd`, `survey_instance` 수집 코드, 기존 수면과 음영 리소스를 포함한 검수 프로젝트다. 맵 원본만 있는 저장소는 이 입력을 충족하지 않는다.
- `--out`에는 프로젝트 밖에 있는 새 경로를 지정한다. 실수로 결과를 덮어쓰지 않도록 이미 존재하는 폴더는 거부한다. 작업 폴더에 별도 Godot 사용자 데이터와 프로젝트 복사본을 만든다.
- 이 도구로 만든 여섯 이식표가 든 프로젝트를 다시 돌려 볼 때는 `--compare`를 붙인다. 원본의 `art/shared/groves/*.json`과 새 결과를 바이트 단위로 비교한다. 맵이나 모델이 달라져 새 배치를 생성할 때는 이 옵션을 생략한다.
- 한 번의 Godot 호출에 허용하는 기본 시간은 1,800초다. 필요하면 `--timeout 3600`처럼 초 단위로 조정한다. 실패하면 해당 단계의 로그가 작업 폴더에 남는다. `final/SUCCESS` 내용이 `generation`인 경우에만 복사본을 검수 대상으로 사용한다.

## 실행 순서와 입력의 경계

1. 복사본의 여섯 이식표를 모두 빈 배열로 초기화한다. 기존 바위와 원래 수종·수형은 유지하고 `young`은 비운다. `dimensions.gd`가 근·중·원거리 모델의 최대 반경과 높이를 측정한다. `runtime/roots.gd`는 지형에 맞춰 이미 보정한 뿌리의 원본 키를 찾는다.
2. `runtime/survey.gd`가 이동 전 지형과 장식물의 실제 변환을 `baseline/*.bin`에 저장한다. D맵은 보이지 않는 타일까지 모두 펼친다. `fit/check --list` 결과인 `fit/*.csv`에서 `src_x,src_z`는 원래 장부 키이고 `orig_x,orig_z`는 기존 지형 보정 후의 위치다.
3. `land/bake.gd`가 1m 격자마다 반경 3m·높이 10m 및 반경 1.5m·높이 6m의 나무를 가정해 두 종류의 식재 가능 마스크를 구한다. `groves.py`는 큰 나무 주위에 기울어진 타원형 군락을 설정한다. 후보를 격자에서 조금씩 흩뜨리고, 검수 보행 구간 `route.json`을 따라 놓은 경로 표본을 피한다. 고정물, 버드나무와 기존 위치 보정 대상은 이식하지 않는다.
4. `land/check_rows.gd`가 각 후보의 실제 반경과 높이로 게임의 `Land.bars`를 다시 호출한다. A·F의 물가는 맵의 물길 데이터에서 `Land.bars`가 직접 읽는다. D에서는 렌더링된 물가의 중심점과 밑동 둘레 8방향도 확인한다. `fit/check`는 원래 매립 깊이를 유지하고 목적지의 지형 높이에 맞춰 Y값을 바꾼다. 세 모델의 줄기와 가지, 바람에 흔들리는 잎을 바위와 지형에 대조한다. 밑동의 갈래는 게임에서 땅을 따라 누워 돌 밑으로 들므로, 갈래 사이 골의 굵기에서 위쪽 줄기로 이어지는 몸통까지 오므려 잰다(`solver/solve.cpp`의 `draw_in`). 같은 밑동에 든 옆줄기는 제 모양대로 잰다. 줄기에서 떨어진 뿌리가 있거나 밑동의 트인 밑단이 한 고리가 아닌 그물은 오류로 멈춘다.
5. `select_groves.py`가 두 검사에 합격한 후보끼리 경쟁시킨다. `crowded.py`는 D맵에 한해 1차 결과 `crowded/first.json`과 `first.metrics`를 기준으로 새로 빈 자리를 찾아 같은 검사를 반복한다. 두 번째 결과를 최종 이식표와 지표로 채택한다.
6. 최종 이식표를 적용한 복사본에서 Godot이 다시 모든 타일을 읽는다. 접지 음영 `contact.res`와 수관·뿌리 음영 `wash.res`를 다시 만든다. D의 `site/wash.res`는 기존 물 흐름을 담은 두 채널을 유지한다. 마지막으로 원래 C++ 검사기 `solver/solve.cpp`와 이동 전후 모델 대조를 실행한다.

## 결과 확인

| 작업 폴더 내 경로 | 확인 내용 |
|---|---|
| `game/art/shared/groves/<map>.json` | [원본 X, 원본 Z, 이동 X, 이동 Y, 이동 Z]를 기록한 최종 이식표 |
| `candidates/<map>.metrics` | 정렬된 줄기 수, 국소 군락 수, 빈 공간, 이동 거리 중앙값, 구간별 이동량 |
| `land/*.denied`, `crowded/d.denied` | 지형과 수변 규칙에서 거부한 후보 ID 및 사유 |
| `final/spacing.log` | 옮긴 나무와 주변 모든 밑동 사이의 수평 간격 검증 |
| `final/<map>.report` | COUNT 뒤에 뿌리 수, 거리별 모델 수의 합, 장식 돌 수, 고정 장애물 수가 나온다. TREE 또는 STONE 행이 있으면 실패한다. |
| `final/match.log` | 이동 전후 개체별 위치, 수종·모델 키, 변환 기저, 태그와 고정물 대조 |
| `final/summary.json` | 맵별 이식 개수, 접지 대상 및 검사 수량, 수집본과 이식표의 SHA-256 |
| `final/comparison.json` | `--compare` 또는 빠른 재검사에서 여섯 이식표 대조 결과 |

정렬 지표는 각 성목에서 가장 가까운 여섯 이웃을 본다. 10m 이내의 두 줄기가 거의 정반대 방향이고 거리 비율이 0.69~1.45 사이이면 가운데 나무 한 그루를 센다. 군락 지표는 반경 5m 안에 다른 성목이 둘 이상 있는 나무의 수다. 두 값 모두 군락이나 일렬 배치의 개수로 해석하면 안 된다.

최종 수평 간격 검사는 어느 한쪽이라도 키가 4m 미만이면 최소 1.78m를 허용한다. 그 외에는 같은 모델 5.4m, 다른 모델 2.45m가 기준이다. 좁은 D 계곡은 각각 4.35m와 1.93m를 쓴다. 이 기준은 이식한 밑동이 포함된 쌍에 적용한다. 수관끼리 자연스럽게 겹치는 정도, 모든 시점의 시야, 풀과 돌의 간섭은 별도 검수 대상이다.

## 빠른 재검사

전체 실행 결과가 남아 있으면 Godot과 C++을 다시 실행하지 않고 배치 선택을 재현할 수 있다.

```sh
python3 tools/woodland/placement/run.py --replay ../grove-build --out ../grove-replay
```

`dims.log`, `fit/*.csv`, `land/*.{npz,allow}`, `candidates/*.{rank,fit}`, `crowded/d.{rank,fit,allow}`를 읽고 1차 배치와 D의 2차 선택을 다시 계산한다. 간격 검사 후 기존 `game/art/shared/groves/`의 여섯 파일과 바이트 단위로 비교한다. 이 방식은 이미 기록된 후보 판정을 사용한다. 지형과 모델, 검사 로직이 바뀌면 전체 생성을 다시 실행한다. 성공 시 `final/SUCCESS` 내용은 `replay`이며 이 폴더의 `game/`에는 이식표만 생성된다.

## 검수판 수목 배치 회귀 검사

전체 생성 또는 빠른 재검사가 끝난 뒤 `python3 tools/woodland/placement/art_check.py ../grove-build`를 실행한다. 인수는 실행 결과 폴더 하나다. 파일에 쓰지 않고 맵별 판정을 화면에 출력한다.

검사기는 원본 위치와 식재 가능 격자에서 지표를 다시 계산한다. 정렬된 성목 수의 최소 감소율은 검수판 감소율의 90%를 정수 퍼센트로 내림해 A~F 순으로 52%, 51%, 41%, 13%, 36%, 28%를 적용한다. 모든 맵에서 이웃이 5m 안에 둘 이상 있는 성목 수와 성목에서 6m 넘게 떨어진 식재 가능 격자 수도 각각 늘어나야 한다.

고정물·버드나무·기존 위치 보정 대상은 그대로 둔다. 군락의 기준 나무는 1차 배치에서 보호하며 D의 2차 배치에서만 33그루가 이동했다. 후보 승인 기록에서 최종 좌표를 다시 구성하고 검수판 이식표의 SHA-256과 대조한다. 종료 코드 0은 통과, 1은 불일치 또는 누락이다. 지형 격자나 원본 식재가 바뀌면 코드 2와 `REVIEW`를 출력한다. 이 경우 새 지형에서 배치를 검수하고 기준을 따로 정한다.

## 촬영본과 실제 배포 자료 대조

[`audit/assets.json`](../audit/assets.json)에는 지금 배포하는 A~F 파일 18개의 SHA-256이 들어 있다. 맵마다 이식표 `art/shared/groves/<맵>.json`, 접지 음영 `contact.res`, 수관 아래 채색 `wash.res`(D는 `site/wash.res`)다. 2027-01-01의 커밋 ce65f64와 모두 맞는다. 53080cd와는 F의 `contact.res`와 `wash.res`만 다르다. 비탈에 닿던 F의 나무 두 그루의 방향과 기울기를 고치고 음영을 다시 구웠기 때문이다.

```sh
python3 -B tools/woodland/placement/compare_art.py .
```

`.` 자리에 실제 게임 폴더를 지정해도 되고 여러 폴더를 한 번에 적어도 된다. 모두 같으면 `PASS`가 나온다. 다르거나 없는 파일이 있으면 그 목록을 적고 종료 코드 1로 끝난다.

- 파일이 기준과 같은지만 본다. 배치와 음영의 합격 판정은 따로 한다.
- G~O의 같은 파일, 음영을 구울 때 읽는 지형·식재표·`clearance.json`·나무 그물은 보지 않는다. 이쪽만 바뀌고 음영을 다시 굽지 않아도 통과한다.
- `run.py`가 새로 짠 `../grove-build/game`은 이 기준과 맞지 않는다. 배포하는 이식표에는 `refit`과 추가 식재, 그 뒤의 개별 이식이 더해져 있다.

재질이나 지형, 나무를 의도적으로 바꾸면 새 검수를 거쳐 18개를 한 번에 갱신한다.

### 옛 기준과 비교

직전 기준은 건물을 합치기 전 계절판의 것으로 da5f677부터 43fa847까지 맞는다. 따로 파일로 두지 않았으므로 Git에서 꺼내 `--reference`로 지정한다.

```sh
old=$(mktemp -d)
git show da5f677:tools/woodland/audit/assets.json > "$old/assets.json"
# 지금 판에서 그 뒤 바뀐 파일을 본다
python3 -B tools/woodland/placement/compare_art.py --reference "$old/assets.json" .
# 옛 판이 옛 기준 그대로인지 본다
mkdir "$old/game" && git archive da5f677 art | tar -x -C "$old/game"
python3 -B tools/woodland/placement/compare_art.py --reference "$old/assets.json" "$old/game"
```

첫 비교는 18개를 모두 적고 1로 끝나는 것이 맞다. 그 사이 18개가 전부 바뀌었기 때문이다. 둘째 비교에서는 `PASS`가 나와야 한다. 더 앞선 판은 `audit/`의 `assets-10c0c53.json`, `assets-d6de672.json`, `assets-324fe9e.json`을 같은 방법으로 지정한다. 각각 이름에 적힌 커밋의 파일과 맞는다.
