# 1스테이지 탐험맵 검수 재현

저장소 최상위에서 실행한다. Godot 4.7.2의 `godot` 명령과 Python 3.10 이상을 사용한다. Python 패키지를 추가할 필요는 없다. 아래 명령은 첫 줄에 임시 폴더를 출력한다. 실행마다 게임 사본과 저장 프로필을 따로 만든다. 같은 계획 안의 새 게임과 이어하기만 해당 실행의 프로필을 공유한다.

```sh
python3 tests/check.py
python3 tests/play.py tests/plans/round-trip.json
python3 tests/play.py tests/plans/portals20.json
python3 tests/play.py tests/plans/gate-left.json
python3 tests/play.py tests/plans/gate-right.json
python3 tests/play.py tests/plans/stones-loop.json
python3 tests/play.py tests/plans/b-return.json
python3 tests/play.py tests/plans/stones-waterfall.json
python3 tests/play.py tests/plans/carry-climb.json
python3 tests/play.py tests/plans/west-fork.json
python3 tests/play.py tests/plans/bridge-save.json
```

`bridge-save.json`은 새 게임에서 곧장 `a_l1`을 올라 기도굴까지 등반 없이 걷고 저장한다. 새 프로세스에서 이어 한 뒤 같은 다리를 내려와 출발점으로 돌아간다.

`portals20.json`은 한 프로세스에서 A→B→C→B→A 순서로 다섯 차례 오간다. 첫 출발과 마지막 귀환 외에는 A의 출입구 근처에서 돌아선다. 이 검사는 전환 순서와 복귀를 판정한다. [메모리 비교](../docs/validation.md#맵을-반복해서-열-때-쓰는-메모리)를 재현하려면 실행 중인 Godot 프로세스의 Linux `/proc/<PID>/status`에서 `VmRSS`, `VmHWM`, `RssAnon`을 1초마다 읽고 각 `[load a]` 직후의 첫 표본을 기록한다.

[도래골 비교](../docs/views/b-return.png)는 `stones-loop`와 `b-return`의 첫 실행에서 얻은 그림이다. 각 `events.jsonl`에서 도래골 기단 상호작용이 완료된 두 틱으로 범위를 정하고 그 사이에 남은 돌을 주운 틱에서 둘로 나눈다. 각 구간의 양 끝 틱을 포함해 `frames.jsonl`의 연속하는 `pos` 좌표 사이 3차원 거리를 더한다. [구간별 시작·끝 틱](../docs/evidence/b-return.json)은 해당 입력 기록 기준이다.

## 판정 범위

- `check.py`는 구조와 조립 후의 오류, 누락·중복·일방통행·다섯째 돌 같은 잘못된 입력 93종 및 지면 충돌과 등반벽 위아래 이음새를 검사한다. 한 종류만 실행하려면 `--check schema`, `--check terrain`, `--check cap` 중 하나를 붙인다. `estimate` 행은 설계 검토용 추정치다.
- `play.py`는 초당 물리 처리 60회로 실제 장면에서 동작한다. 지상에서는 경유점과 현재 위치 차이를 읽어 방향과 달리기를 조절한다. 벽에서는 계획에 적힌 스틱과 버튼을 지정된 틱 수만큼 입력한다. 장면 입장 후 플레이어 위치와 진행 상태를 검사 코드가 직접 바꾸지 않는다.
- 계획의 `start`가 `new`이면 처음부터, `resume`이면 앞에서 기도한 저장부터, `map`이면 지정된 맵의 진입점에서 시작한다. 이동 중에는 출입구 순서, 운반, 저장과 복구를 확인한다. `gate`는 보스전 진입 신호까지만 검사한다.
- 성공 판정에 운영체제 종료 코드 0과 엔진 오류 없음이 모두 필요하다. 경로가 막히면 임시 폴더의 `results.json`과 각 실행 폴더의 `engine.log`, `frames.jsonl`, `result.json`을 함께 본다. 계획을 수정할 때는 원래 실패한 경로를 보존하고 지면 고도 변화, 경로 변경, 실제 충돌을 먼저 구분한다.
- 길을 아는 자동 입력이다. `seconds`는 입력 틱 수를 환산한 값이며 첫 플레이 시간, 전투 소요 시간, 장치 성능을 뜻하지 않는다. 손발과 몸의 접촉, 시야의 답답함과 다음 목표를 찾는 체감은 화면과 실제 조작으로 별도 검수한다.

[제작 계약과 입력](../docs/contracts.md) · [인수 검수 기준](../docs/acceptance.md)

## 조각을 교체할 때

```sh
python3 -B tests/collision/probe.py
python3 tests/skin_check.py
python3 tests/skin_check.py --adversarial
```

- [충돌 검사](collision/README.md)는 정상 장면 여섯 개를 받아들이는지, 잘못 만든 열네 개를 정확한 이유와 함께 버리는지 확인한다. 일부러 낸 오류는 시험 중의 예상 출력이다.
- `skin_check.py`는 임시 사본에서 A→B→C→B→A를 두 번 실행한다. 두 번째 실행에만 각 맵 첫 모닥불의 그림을 스크립트 없는 빈 장면으로 바꾼다. 다섯 번 모두 실제로 교체된 경로를 읽었는지, 두 실행의 틱별 기록과 최종 결과가 바이트 단위로 일치하는지 검사한다. 원래 작업 트리의 `art/`는 양쪽 모두 제외한다.
- 선택 검사 `--adversarial`은 빈 장면에 규격 밖의 카메라와 거대 충돌 상자를 넣는다. 경고와 바이트 일치를 모두 요구한다. 잘못된 장면을 넣었을 때 위치가 1 mm 남짓 달라진 이력이 있다. 이때는 실패로 끝나며 임시 경로의 `comparison.json`으로 차이를 추적한다. 이 입력은 인계용 장면으로 쓰면 안 된다.

## 억새여우와 지도

```sh
python3 -B tests/fox/check.py --project .
```

[세 맵의 여우 검사](fox/README.ko.md)는 조사 전후와 저장 후 이어하기에서 안개 칸과 지도 표시를 비교한다. 장인을 먼저 만났거나 돌을 챙긴 뒤 조사하는 경우도 포함한다.

### 세 갈림길에서 실제 입력과 화면 대조하기

```sh
python3 -B tests/play.py tests/plans/sight-a.json
python3 -B tests/play.py tests/plans/sight-b.json
python3 -B tests/play.py tests/plans/sight-c.json
python3 -B tests/play.py tests/plans/gravel-a.json
python3 -B tests/play.py tests/plans/side-b.json
python3 -B tests/play.py tests/plans/fork-c.json
```

각 맵의 입구에서 출발해 선택 경로에 들어가고 보상에 접근한 뒤 합류한다. 화면이 있는 환경에서는 같은 경로의 일부 또는 모든 촬영점을 남길 수 있다. 저장소 바깥에 새 출력 디렉터리를 지정한다.

```sh
python3 -B tests/shots.py tests/plans/sight-a.json --out ../walk-a --only approach choice branch reveal
python3 -B tests/shots.py tests/plans/sight-b.json --out ../walk-b --only choice branch reveal back
python3 -B tests/shots.py tests/plans/sight-c.json --out ../walk-c --only choice up branch wall
```

`--only`를 빼면 해당 입력에서 `shot`을 지정한 모든 위치를 촬영한다. 이동과 시점 조작은 입력 계획을 그대로 따른다. 1280×720의 게임 화면은 `000-map/`에, 해당 맵 데이터·입력 계획·프레임 기록의 SHA-256과 촬영 시점은 `shots.json`에 저장한다. [비교 기록](../docs/evidence/wayfinding.json)의 이전 판을 재현하려면 현재 검사에 `--source`로 `eda5eba`의 프로젝트 디렉터리를 지정한다.

[카메라 고정 비교, 직선 주행과 도래골 오르막 왕복](viewpoints/README.md)은 별도 측정이다.

### 본길에서 여우가 보이는지 확인하기

```sh
python3 -B tests/play.py --tail tests/plans/high-left.json
python3 -B tests/play.py --tail tests/plans/gate-right.json
python3 -B tests/play.py --tail tests/plans/fox-turns.json
python3 -B tests/play.py --tail tests/plans/stones-loop.json
```

`--tail`은 매 실행 폴더의 `tail.json`에 맵별로 여우를 찾기 전의 플레이를 기록한다. 현재 게임 카메라에서 흔들리는 꼬리를 이루는 타원체 세 개에 각각 일곱 점씩 물리 광선을 쏜다. `clear`는 지형에 막히지 않은 점이 하나라도 있는 틱 수, `framed`는 그 점이 카메라 시야 안에도 들어온 틱 수, `focus`는 실제 상호작용 대상으로 잡힌 틱 수다. 억새와 사람, 대기 효과 때문에 화면에서 얼마나 잘 구분되는지는 별도 검수한다.

`high-left`와 `gate-right`는 초반 기본 시점으로 출발한다. `fox-turns`는 각 맵을 따로 시작해 첫 길의 굽이에서 오른쪽 스틱으로 진행 방향에 맞게 시점을 돌려 가며 왕복한다. 화면비는 헤드리스 모드에서도 1280×720으로 맞추고 `aspect`에 기록한다. 각 경로의 `framed`와 `focus`를 [이전 기록](../docs/evidence/tail.json)과 대조한다. 값이 늘면 해당 경로와 첫 노출 순간을 검토한다. 화면 범위에 들어온 점은 미니맵 뒤에 가려질 수도 있다. `stones-loop`에서는 곁길에 들어선 뒤 `first_framed`가 `first_focus`보다 먼저 찍혀야 한다. `--tail`은 측정값을 기록하며 노출 자체를 실행 오류로 처리하지 않는다.

X11과 ImageMagick의 `compare`, `convert`가 있는 환경에서는 같은 틱을 꼬리 표시, 숨김, 복원 순서로 그려 화소 차이도 확인한다. 출력 폴더는 새로 만든다.

```sh
python3 -B tests/tail_pixels.py . ../fox-pixels abc
```

`fox-turns`에서 카메라와 지형 검사를 모두 통과한 첫 번째, 9번째, 17번째, 20번째 및 마지막 틱이 대상이다. 해당 순번이 없으면 건너뛴다. 화면이 있는 실행과 없는 실행의 입력·관찰 기록이 모두 일치해야 한다. 각 맵의 `pixels.json`에 꼬리를 숨겼을 때(`changed`)와 복원했을 때(`control`) 원본과 다른 화소 수가 기록된다. 복원 후에는 0이어야 한다.

카메라를 옆으로 돌려 볼 수 있는 지점까지 점검하려면 아래 검사를 실행한다.

```sh
for field in a b c; do
    FIELD="$field" godot --headless --path . --script "$PWD/tests/fox/lanes.gd"
done
```

[초반 길의 세 줄](fox/lanes.gd)은 맵마다 지정한 길 세 곳의 중심선과 좌우 1.5 m다. 약 1 m 간격으로 표본을 찍고 중심선과 높이 차가 1.8 m를 넘거나 여우까지 80 m를 넘는 표본은 뺀다. 눈높이 1.6 m에서 여우 기준점 위 1.1~1.75 m의 아홉 점을 겨냥한다. 한 점이라도 지형에 막히지 않은 표본 수가 `open`, 그중 중심선에 있는 수가 `center`다. `first`와 `last`에는 표본 순번, 중심선에서 옆으로 벗어난 거리, 목표까지의 거리를 기록한다. 카메라 방향과 꼬리 애니메이션은 이 검사에 쓰지 않는다.

이전 배치를 재현할 때는 `git archive 670b67e`로 풀어 둔 사본을 `--path`와 `play.py --source`에 지정하고, 검사 스크립트와 입력 계획은 지금 버전을 사용한다. [시점별 기록](../docs/evidence/tail.json) · [세 줄 표본](../docs/evidence/lanes.json)

## 시야 확인

`python3 -B tests/sight.py`로 맵 데이터의 각 관찰 지점에서 지정한 목표를 검사한다. 발밑에서 1.6 m 높이부터 목표 기준점 위 1 m까지 물리 광선을 쏜다. 충돌 지점과 목표가 3 m 이내인 경우는 목표 자체에 닿은 것으로 간주한다. 눈높이 판정과 별도로 정지 카메라를 목표 쪽으로 돌려 화면 범위와 차폐 여부도 남긴다. 초행 중 어느 방향을 볼지는 판정하지 않는다.

관문까지의 입력 기록을 따라가는 시야 검사는 한 맵에 한 번만 입장한 `high-left`, `gate-right`용이다. `play.py`가 출력한 임시 폴더에서 첫 실행의 `frames.jsonl` 파일 경로를 아래에 지정한다. 해당 실행의 게임 사본을 그대로 사용한다.

```sh
run=/path/to/run
for field in a b c; do
    FIELD="$field" QA_FRAMES="$run/000-new/frames.jsonl" godot --headless --path "$run/project" --script "$PWD/tests/approach.gd"
done
```

마지막 측정에서 1 m 이상 전진한 지상 프레임을 뽑는다. `nearest_m`는 눈높이와 목표점 사이의 최소 거리다. 80 m 안쪽에서만 광선을 쏜 횟수가 `tested`, 지형 충돌 없이 닿은 수가 `clear`다. [목표 높이](approach.gd)는 물체마다 다르고 카메라의 방향은 고려하지 않는다.

## 돌을 지닌 채 모든 길의 구간 검사

```sh
python3 tests/network.py
python3 tests/network.py --field a floor joins
python3 tests/network.py --field b joins walls
python3 tests/network.py --field c floor tops
godot --headless --path . --script tests/carry_save.gd
```

전체 실행은 첫 줄의 임시 폴더에 로그와 JSONL을 남긴다. 예시는 그중 일부만 재실행하는 명령이다. 실패가 하나라도 있거나 엔진 오류가 나오면 종료 코드가 0이 아니다. 검사별로 저장 폴더가 다르다.

이 검사는 갈림에서 어느 구간이 막혔는지 좁혀 가는 용도다. 시작할 때만 캐릭터와 돌을 놓고 자동 출입구를 끈다. 이동 중에는 60 Hz로 실제 조작을 입력한다. 새 게임부터 출입구 통과, 저장과 이어하기까지 확인할 때는 위의 `play.py`를 쓴다.

- `floor`는 길의 중심선을 약 1 m 간격으로 따라 양방향으로 달린다. 다리는 16등분한다. 수평 52 cm 이내, 높이 차 2 m 미만의 경유점을 160틱 안에 통과해야 한다. 마당은 가운데 동서·남북 단면을 건넌다. 도래골 `b_p20`의 남북축은 굴 옆벽과 겹친다. 원래 선에 `b_cave` 충돌이 존재해야 하며 2.5 m 서쪽의 열린 선을 양방향으로 통과해야 한다. 배경 봉우리인 `c_fang_w`, `c_fang_e`는 제외한다. 마당벽 위 `c_f6`은 중심선에 더해 양쪽 0.75 m와 1.4 m 줄도 오른다.
- `joins`는 경로의 연속하는 두 지상 구간에서 가장 가까운 두 점 사이를 왕복한다. 수직 거리까지 합해 49 cm 이내면 중심선 검사 범위가 겹쳐 `overlap`으로만 기록한다. 동굴은 입구로 들어가고 다리는 끝으로 접근한다. 기도굴과 보상 등도 가까운 길에서 접근한다. 감돌벼루의 복귀턱에서 다리 옆 물길로 가는 자리는 내려서기만 한다. 벽에 붙은 보상과 벽으로 연결된 두 길의 연속 등반은 여기서 판정하지 않는다.
- `walls`는 설계한 각 등반 경로의 첫 돌출부 아래부터 붙기를 시도한다. 젖은 부분에 막히면 옆의 마른 면을 찾는다. 기록의 `requested`는 시작 기준점이고 `u`는 실제 진입 위치다. 3 m 이상 오른 뒤 세 손발 이상 접촉, 허리와 손 사이의 돌 위치 변화, 놓은 뒤 소지를 확인한다. 첫 돌출부가 같으면 진입 구간은 겹친다.
- `tops`는 15개 벽에서 방향 전환과 쉬기를 포함해 정상에 서는 입력이다. 나머지 5개 벽은 `high-left`, `stones-loop`, `carry-climb`의 연속 입력으로 검사한다. 한 벽에서 모든 돌출부의 조합을 완주했다는 뜻은 아니다.
- `carry_save.gd`는 디스크를 건드리지 않고 바닥·운반·적층 기록, 잘못된 돌 ID, 두 개 동시 운반, `marks`의 빠진 칸과 더 있는 칸을 검사한다.

## 아트 착수 전 검사

- [각 맵의 절벽과 골짜기](cliff/README.md)에서 등반 중 접촉과 올려다보기를 재현한다.
- [시험 모델 교체와 전투터](handoff/README.md)에서 카메라·충돌·저장을 대조하고 발차기와 접근·이탈을 확인한다.
- [시야와 수관, 능선 측정](viewpoints/README.md)에서 화면에 보이는 임시 수관과 겹친 봉우리를 확인한다.

### 곁길 보상과 바탕의 차이 재기

Godot 4.7.2, 화면을 띄울 수 있는 환경, Python 3.10 이상, Pillow를 사용한다. 아래 명령은 저장소 최상위 기준이다.

```sh
python3 -B tests/item_view.py --out ../item-normal
python3 -B tests/item_view.py --turns --out ../item-turns
```

- 첫 번째 실행은 `tests/plans/sight-b.json`을 수정하지 않는다. 다섯 지점에서 게임 화면을 그린 뒤 같은 물리 틱 안에서 곶감의 표현 노드 `Skin`만 숨기고 다시 보인다. 상호작용과 충돌은 그대로다. 이동 기록이 `tests/shots.py`의 같은 입력과 일치하는지 `frames_sha256`으로 대조한다.
- 두 번째 실행은 같은 계획에서 갈림 전 `approach`에 도착하면 오른쪽 스틱을 23틱 돌려 밑턱을 향한 채 `facing`을 찍고 되돌린다. `branch`에서 진행을 멈춘 채 왼쪽 5틱, 오른쪽 10틱, 왼쪽 5틱으로 돌아와 위 5틱을 조작한다. 각 방향에서 32틱 기다린다. 상하좌우 회전 속도 차이와 가감속 때문에 같은 각도로 정확히 돌아오지 않는다. 세 방향 표본의 위치와 실제 각도는 별도로 남긴다. 이 실행은 곶감을 줍기 전에 끝난다.
- 각 결과의 `report.json`에서 `control`은 복원 후 원본과 다른 RGB 화소 수다. 0이 아니면 실행을 중단한다. `changed`는 숨겼을 때 화면 전체에서 달라진 수다. 그림자가 투영 경계 밖까지 이어질 수 있어, 메시들의 바운딩 박스를 화면에 투영해 바깥쪽으로 정수화한 직사각형 안과 밖을 `within`과 `outside`로 나눈다. 안쪽에도 받침과 그림자가 섞일 수 있다. `delta24`는 안쪽에서 Pillow의 8비트 회색조 밝기 차이가 24 이상인 수다. 약 9% 밝기 차이를 기준으로 미세한 차이를 제외한 비교값이다. 사람의 인지율이나 합격선은 아니다.
- `affected_xywh`는 차이가 난 전체 범위, `inside`는 투영 경계가 화면 안에 온전히 드는지, `blocked`는 기준점 위 19 cm와 카메라 사이에 지형 충돌 레이어 1이 걸리는지 기록한다. 기준점 한 곳의 차폐만으로 전체가 가려졌다고 판정하지 않는다.
- 다른 맵은 `--source`로 프로젝트를, `--plan`으로 단일 맵 입력을, `--item`과 `--centre`로 물건 ID와 중심 높이(m)를, `--shots`로 물건을 줍기 전 촬영점들을 지정한다. 추가 회전은 도래골 전용이다. 다른 갈림에서는 방향과 회전 구간을 해당 맵의 실제 접근 각도에 맞춘 별도 입력 계획을 쓴다.

### 현재 높이와 지형을 정북에서 다시 보기

화면이 있는 환경에서 저장소를 깨끗한 임시 폴더에 풀어 그 폴더에서 실행한다. 아래는 감돌벼루다. 도래골과 송곳니재는 각각 `QA_MAP=b`, `QA_MAP=c`와 해상도 `960x1200`을 쓴다. 별도 출력 폴더를 만든다.

```sh
out="$(mktemp -d)"
HOME="$out" XDG_DATA_HOME="$out/data" QA_ORTHO=isolated QA_MAP=a QA_OUT="$out" QA_TILT=yes \
  godot --path . --resolution 1152x960 --rendering-method gl_compatibility --audio-driver Dummy \
  --fixed-fps 60 --script "$PWD/tests/overhead.gd" --quit-after 300
```

장면에서 조작이 가능한지 확인한 뒤 외부 직교 카메라로 촬영한다. HUD와 거리 안개만 감추며 지형과 플레이어 위치는 유지한다. `north`는 위가 북쪽(−Z)이고 `relief`, `sides`는 높이를 보는 사선 시점이다. `*-ortho.json`에 카메라 배율, 방향과 저장 결과가 남는다. 화면을 띄우지 않는 `--headless`로 촬영할 수 없다.

### 인계 시점의 입력과 화면

[인계판의 화면과 이동 기록](../docs/evidence/art-paths.json)에 각 계획의 물리 입력 결과와 사진 해시를 묶었다. `wayfinding.json`과 `side-trips.json`의 `current`는 이전 제작 기록인 839af67의 데이터와 입력을 가리킨다. 839af67과 현행 도래골을 비교할 때 장면과 좌표가 같은 지점은 `approach`, `choice`, `branch`, `reveal`이다. 곶감의 위치가 바뀌어 `reward`부터 달라진다. 예전에는 b_f10의 80%까지 가서 멀리 있는 곶감을 주웠다. 지금은 73%에서 곶감 쪽으로, 돌아올 때는 선반 끝을 생략하고 47% 지점으로 향한다.

```sh
python3 -B tests/play.py tests/plans/direct-b.json
python3 -B tests/item_view.py --plan tests/plans/direct-b.json --out ../item-direct
python3 -B tests/item_view.py --plan tests/plans/reward-recovery-b.json --out ../item-recovery --shots reward left right down
```

첫 경로는 선반 안쪽에서 곧장 다가가 곶감을 줍고 복귀한다. 마지막은 같은 자리에서 물건을 줍기 전에 멈추고 시점을 바꾼다. [곶감 가림과 회복](../docs/evidence/item-views.json)의 `direct`와 `recovery`를 대조한다.

```sh
python3 -B tests/play.py tests/plans/reward-recovery-c.json
python3 -B tests/item_view.py --plan tests/plans/reward-recovery-c.json --item c_loot2 --out ../item-c --shots top reward left right centre near lower
```

[송곳니재 추가 대조](../docs/evidence/item-c.json)는 같은 `reward` 화면에서 카메라만 좌우로 돌리고 수거 직전 위아래로 각도를 바꾼다. `centre`는 되돌리는 조작 뒤의 실제 방향이며 최초 방향과 수치가 다르다. 각 사진에서 `control`이 0인지, 물건의 화면상 범위 내부에서 바뀐 화소 `within`과 바깥의 변화 `outside`가 얼마인지 구분한다. 전체 화면 변화에는 그림자 등이 포함될 수 있다. 화면 한 점에서 가렸더라도 경로 전체의 도달 여부와 수거 여부는 따로 확인한다.

### 빈 프로필에서 새로 시작

아래는 Linux 예시다. 시작 장면을 프로젝트 설정에서 읽어 연다. 기존 저장이 있으면 중단한다. 기본 선택에서 `ui_accept`를 한 번만 보내고 `map_entered`가 한 번 오며 도착점이 `a/start`이고 전환과 정지가 풀렸는지 검사한다. 실제 키보드와 게임패드 장치의 동작은 별도다. 다른 빌드의 첫 지점이 바뀌면 명령 끝에 `-- 맵ID/진입ID`를 추가한다.

```sh
profile="$(mktemp -d)"
HOME="$profile" XDG_CACHE_HOME="$profile/cache" XDG_CONFIG_HOME="$profile/conf" XDG_DATA_HOME="$profile/data" \
  godot --headless --path . --fixed-fps 60 --script "$PWD/tests/first_launch.gd"
```
