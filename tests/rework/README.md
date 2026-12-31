# 재작업 후보를 재는 도구

여섯 맵 [재작업 후보](../../docs/rework/README.md)의 값을 다시 얻을 때 쓴다. 게임 파일에는 쓰지 않는다. 검수에 쓰던 도구를 감싸 부르는 것이 대부분이고, 감싸는 도구는 원래 도구의 기준과 판정을 바꾸지 않는다. 저장소 루트에서 돌린다. Godot 4.7.2, Python 3.10 이상, numpy, Pillow, Noto Sans CJK KR, Xvfb가 필요하다.

## 후보를 얼리고 검사하기

모든 도구는 작업 중인 폴더가 아니라 얼린 사본 하나를 읽는다. 출력은 저장소 밖의 새 폴더에 둔다.

```sh
work=../rework-check
python3 -B tests/rework/variant.py --tests --out $work/copy
python3 -B tests/rework/checks.py --source $work/copy --out $work/checks --jobs 3 --record docs/rework/checks.json
python3 -B tests/rework/replay.py --source $work/copy --out $work/replays --jobs 3 '*' 'd/*' 'e/*' 'f/*' 'cross/*' 'sightline/*' 'rework/*'
python3 -B tests/reaudit/space/run.py --check docs/rework/space.json
```

`checks.py`는 기존 검사 서른네 가지와 새 임포트 하나를 돌리고 종료 코드를 적는다. 기존 검사의 인자는 원래 문서와 같다. `tail-pixels`와 `item-*`는 합격선 없이 화소만 재므로 종료 코드로 끝내지 말고 `docs/evidence/`의 `tail-pixels.json`, `item-views.json`, `item-c.json`과 맞댄다. `handoff`는 다른 검사가 끝난 뒤 혼자 돈다. 다른 일과 겹치면 제한 시간 900초에 걸린다. `travel`은 계획 56개를 차례로 돌려 두 시간 가까이 걸린다. 끊기면 `--only travel --keep`으로 남은 계획만 이어 돌린다. 재생은 기존 입력 96개와 새 입력 46개로 모두 142개다.

## 도구

|도구|하는 일|쓰는 기존 도구|
|---|---|---|
|`replay.py` `plans/`|패드 입력을 재생한다. 새 계획 46개는 `plans/`에 있고 `build.py`가 바닥 id로 만들었다|`spring/qa-travel/play.py`|
|`travel.py`|2스테이지 이동 묶음을 끊긴 자리부터 이어 돌리고, 모든 계획이 한 번씩 같은 판으로 통과했는지 맞춘다|`spring/qa-travel/suite.py`|
|`collect.py`|재생 기록에서 전투터 진입, 갈림에서 합류까지의 거리와 시간, 돌을 든 구간을 모은다. 구간의 시작과 끝은 `WINDOWS`에 있다|없음|
|`gates.py`|관문까지의 입력을 기준판 기록과 맞댄다|`reaudit/first` `reaudit/second`|
|`feet.py`|재생 기록으로 접지 지도를 그린다|`reaudit/coverage`|
|`events.py`|기록 하나의 사건, 위치, 단계별 시간을 찍는다|없음|
|`lipcam.py`|F 마른 골 끝의 촬영. 끝이 옮겨져 목표점 하나를 바꾼다|`reaudit/cameras`|
|`ford.py`|D 두 여울의 촬영|`reaudit/cameras`와 그 `lines.patch`|
|`atlas.py`|새 골을 걸은 뒤 지도를 펼쳐 찍는다|`reaudit/cameras`|
|`ridge.py`|A 큰벼루를 오른 뒤의 등줄기길을 촬영한다. 검수 입력은 정상에서 끝난다|`reaudit/cameras`|
|`frames.py`|두 촬영에서 지정 표적이 보인 장면을 전후로 맞댄다|`reaudit/cameras`의 출력|
|`seen.py` `seen.gd`|같은 화면에서 바닥과 벽이 차지한 화소를 이름마다 센다. 지정 표적은 새로 난 길을 세지 않는다|`reaudit/cameras`의 자세|
|`play.py` `view.py`|정한 자리에서 게임 카메라로 전후를 찍어 한 장에 놓는다. 자리와 방위는 `SHEETS`에 있다|`spring/qa-eye/views.gd`|
|`north.py`|전후 정북 상공도를 같은 축척으로 놓는다|`spring/qa-eye/capture.py --tilt`|
|`drop.py`|뛰어내리는 턱의 앞쪽 자리마다 아래 길이 몇 점 보이는지 센다|`spring/qa-eye/views.gd`|
|`exit.py`|B 속마당의 자리마다 서편 길이 몇 m까지 이어져 보이는지 잰다|`spring/qa-eye/views.gd`|
|`pose.py` `mark.gd` `pick.gd`|재생에서 얻은 카메라 자세로 턱이 차지한 화소와 가림을 잰다|`reaudit/cameras`의 자세|
|`canopy.py` `trees-*.json`|E에서 수관이 시선을 가리는 자리를 셈한다. 두 JSON은 그 셈을 확인하려고 `variant.py --edits`로 나무를 세운 비교 사본이다|`qa-art`의 시선 기록과 `--part canopy`|
|`quick.py` `quick.gd`|맵의 높이 격자와 보행 추정을 빠르게 다시 뽑는다. 문서의 넓이는 이 도구가 아니라 `reaudit/space`로 쟀다|없음|
|`flood.py` `pits.py` `escape.py` `escape.gd`|나오지 못할 자리를 고르고 엔진에서 열여섯 방향으로 나와 본다|없음|
|`straight.py`|스틱을 고정하고 달릴 수 있는 가장 긴 직선을 잰다|없음|
|`table.py`|공간 측정 두 벌을 표로 견준다|`reaudit/space`의 출력|
|`trace_diff.py`|같은 입력을 두 번 재생한 기록이 어디에서 얼마나 갈라지는지 찍는다|`skin_check.py`의 출력|
|`clean.py`|저장소 파일만 빈 폴더로 옮겨 새 프로필로 임포트하고 두 스테이지를 처음부터 연다|없음|
|`ledger.py`|측정값과 증거 경로를 두 판정표에 채운다. 판정은 모두 open, 초행은 unmeasured로 둔다|승인 도구|
|`variant.py`|얼린 사본이나 몇 줄만 바꾼 비교 사본을 만든다|없음|
|`display.py`|가상 화면 안에서 다른 도구를 돌린다|없음|

## 읽을 때 주의할 것

- 재생은 길을 아는 입력이다. 거리와 시간은 길의 값이지 초행자의 시간이 아니다.
- 카메라 화면은 그 자리에서 무엇이 보일 수 있는지까지만 보여 준다. 사람이 알아차리는지는 [초행 관찰](../first_play/README.md)로만 알 수 있다.
- `flood.py`와 `pits.py`는 의심할 자리를 고르는 어림이다. 갇히는지는 `escape.py`가 엔진에서 정한다.
