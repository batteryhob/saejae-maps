# J–O의 나무, 돌, 낮은 포기

4스테이지 가을 J·K·L과 5스테이지 겨울 M·N·O의 숲을 검사하고 다시 만든다. 명령은 저장소 루트에서 돌리고, `--out`에는 저장소 밖의 폴더를 준다.

|할 일|명령|저장소에 쓰는 것|
|---|---|---|
|들어 있는 숲을 검사|`python3 -B tools/woodland/j_o/build.py --out /tmp/saejae-j-o --check j k l m n o`|없음|
|숲을 다시 만들어 보기|`python3 -B tools/woodland/j_o/dense.py --out /tmp/saejae-j-o k`|없음|
|다시 만들어 넣기|`python3 -B tools/woodland/j_o/dense.py --out /tmp/saejae-j-o --publish k`|맵마다 여섯 파일|

`godot` 4.7.2, `g++`, Python의 `numpy`와 `scipy`가 있어야 한다. 맵 하나를 검사하는 데 1~2분, 만드는 데 4~10분 걸린다. `--out`을 다시 쓰면 바뀐 파일만 옮긴다.

**`build.py`는 검사만 한다.** 옛 숲을 만들어 넣던 코드는 지웠다. `--publish`를 주거나 `--check`를 빼면 아무것도 바꾸지 않고 종료값 2로 멈춘다. 그 코드는 여름 맵 G의 지면 장면을 베껴 J~O에 넣었다. 지금의 저장소에서 돌리면 가을과 겨울 맵에 여름 폭우가 걸리고, M~O의 눈발과 새 숲이 사라진다. 옛 도구와 옛 숲은 커밋 `ded29a7`에 남아 있다. 봐야 하면 따로 받은 폴더에서 보고, 그 파일을 이 저장소로 옮기지 않는다.

## 어느 도구가 무엇을 쓰는가

|파일|쓰는 곳|
|---|---|
|`art/<맵>/siting.json`, `clearance.json`, `contact.res`, `wash.res`|`dense.py --publish`|
|`art/shared/edge/<맵>.json`, `art/shared/groves/<맵>.json`|`dense.py --publish`|
|`art/<맵>/ground.tscn`|쓰는 도구가 없다. 지면과 계절 담당이 고친다. M~O에는 눈발을 날리는 `Flurry` 노드가 있다|
|`art/shared/season/`|계절 담당|
|`art/shared/shrubs/`|[관목 도구](../shrubs/README.md). 이 폴더의 도구는 관목을 심지 않는다|

앞의 여섯 파일은 손으로 고치지 않는다. 다음에 넣을 때 사라진다. 나무를 더하거나 빼려면 `groves.gd`를 고쳐 다시 만든다.

## 다른 브랜치로 옮기기

1. `tools/woodland/`와 맵마다 위의 여섯 파일을 **함께** 옮긴다. 표만 옮기면 그 브랜치에 남은 옛 `build.py`가 새 숲을 다시 덮을 수 있다. `ground.tscn`, `art/shared/season/`, `art/shared/shrubs/`는 각 담당의 최신 판을 쓴다.
2. 옮긴 저장소의 루트에서 `build.py --check`를 돌린다. 맵마다 `crossed=0`과 `CHECKED`가 나오고 종료값이 0이면 통과다. 그루 수는 도구가 표와 견준다.
3. 지형이나 나무가 달라진 맵은 관목도 다시 검사한다. 관목 도구의 `plant.gd -- <맵> --check`를 쓴다.
4. 같은 숲이 다시 나오는지 보려면 `--publish` 없이 만들어 견준다. `cmp`가 아무것도 적지 않으면 같은 것이다.

```sh
out=/tmp/saejae-j-o; m=k
python3 -B tools/woodland/j_o/dense.py --out "$out" "$m"
for f in art/$m/siting.json art/$m/clearance.json art/$m/contact.res art/$m/wash.res \
  art/shared/edge/$m.json art/shared/groves/$m.json; do cmp "$out/game/$f" "$f"; done
```

맵의 지형, `src/geo/land.gd`, 장식 돌이 같아야 같은 숲이 나온다. K는 다시 만들어 나무, 돌, 풀, 음영이 모두 같은 것을 확인했다. 나머지 다섯 맵은 검사만 했다.

## 파일

|파일|맡은 일|
|---|---|
|`dense.py`|차례를 묶는다. 사본 갱신, 심기, 맞춤, 재검사, 굽기, 원본에 넣기|
|`groves.gd`|지금 숲의 구성표|
|`adults.json`|앞서 심은 성목. 작은 것은 제자리에서 온전한 크기로 키운다|
|`dense.gd`|구성표를 실제 땅에 놓는다. 놓아도 되는지는 게임의 `src/geo/land.gd`에 묻는다|
|`plan.gd`|`dense.gd`가 물려받는 몸통. 혼자 돌리면 옛 구성의 후보를 작업 폴더에만 쓴다. 그것을 원본에 넣는 도구는 없다|
|`scenes.gd`|비울 곳, 이름 붙은 숲, 조망. 아래 '구성표 읽기'를 본다|
|`build.py`|들어 있는 숲의 검사. 맞춤, 검사, 굽기 함수는 `dense.py`도 부른다|
|`measure.py`|전후 실측|
|`survey.gd`|공통 표본기에 두 가지를 더한다. 해질녘 단풍의 부푼 잎, 벽 윗면에 올린 소나무|
|`contact.gd`|공통 접지 굽기를 그대로 부른다. 공통 표본기가 자기 곁의 파일을 찾기 때문에 둔다|
|`lean.cpp`|맵이 정한 소나무가 공통 기울임으로 풀리지 않을 때만 다른 방향으로 기울여 본다|
|`sight.gd`, `sight.cpp`|게임이 비워 둔 공간을 실제 나무와 돌의 면이 넘는지 잰다|

`../placement/`의 표본기, C++ 검사기, 접지 굽기와 `../summer/fit.py`를 고치지 않고 그대로 쓴다.

## 구성표 읽기

지금 숲은 `groves.gd`에서 고친다.

|열쇠|뜻|
|---|---|
|`WOODS`|숲의 짜임. 수종의 비율(`mix`), 무리의 그루 수(`count`), 밑동 간격(`gap`), 크기(`size`)|
|`cloth`, `high`, `crown`|땅의 꼴(등성이, 비탈, 양지, 응달, 골, 턱)마다 고를 숲과 무게. `high`(m)보다 높은 곳에서는 `crown`을 쓴다|
|`apart`, `thin`|무리 사이의 거리(m)와, 한쪽으로 갈수록 더 띄우는 배수|
|`goal`|시야 좌표와 길에서 30 m 안에 둘 성목의 수|
|`shut`|시야를 채울 때도 비워 둘 곳. `scenes.gd`의 `open`에 있는 이름이다|
|`marks`|자리를 짚어 세우는 홀로 선 나무 `[수종, x, z]`. 3 m 안에 설 자리가 없으면 `NO MARK`를 적고 비운다|
|`refuge`, `alone`|L에서 산 숲을 남길 곳, 그 밖에 홀로 남길 나무의 간격과 수|
|`low`|억새와 마른풀(`reed`), 꽃(`bloom`), 그늘 양치(`shade`)의 몫|

`scenes.gd`에서 읽는 것은 다음뿐이다.

|열쇠|뜻|
|---|---|
|`season`|가을인지 겨울인지|
|`open`|비우는 곳|
|`stands`|이름 붙은 숲의 자리. 짜임은 `groves.gd`의 `WOODS`를 따른다|
|`views`|맵의 시선 말고도 지킬 조망|
|`gaps`|미끄러진 사람이 걸어 나오는 틈. `[x, z, 반지름]` 또는 `[x, z, x, z, 반지름]`|
|`FILLS`|끼인 몸이 빠져나오도록 메운 능선|

`scenes.gd`의 `WOODS`, `cloth`, `high`, `crown`, `marks`는 옛 숲의 구성이다. 고쳐도 지금 숲은 바뀌지 않는다.

**성목을 줄여 어린나무나 관목으로 세우지 않는다.** 배율 0.8, 키 5.6 m에 못 미치는 성목은 심지 않는다. `edge`의 `young`은 늘 빈 배열이고, 값이 있으면 `../summer/fit.py`가 멈춘다. 겨울 돌 목록의 `berry`는 붉은 열매 덤불이다.

## 검사

- **부딪힘**: `solve.cpp`가 거리 단계 셋의 줄기와 잎을 지형, 벽, 맵의 바위, 장식 돌과 견준다. 끝에는 `COUNT` 한 줄만 남아야 한다.
- **비운 공간**: `sight.cpp`가 관찰 지점의 시선, 걸으며 내다보는 길, 길 위의 몸, 전투터, 물건 곁, 차는 자리, 벽 앞뒤, 빠져나오는 틈, 언 개울을 실제 잎과 가지로 다시 잰다. `Land`는 수관을 원통으로 어림하므로 처진 가지를 모른다. `crossed=0`이어야 통과한다.
- `near`는 길 둘레를 도는 카메라 자리에 잎이 닿는 수다. 게임이 카메라 앞의 잎을 흐리게 하므로 막지 않고 적기만 한다.
