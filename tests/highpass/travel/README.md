# 4·5스테이지 실제 입력 검사

J~O를 패드 입력만으로 걷고, 오르고, 저장하고, 관문까지 가 본다. 재생과 판정은 [2·3스테이지와 같은 드라이버](../../spring/qa-travel/README.md)가 하고, 이 폴더에는 세 맵을 잇는 도구와 일괄 실행, 드라이버 자체 시험이 있다. Godot 4.7.2와 Python 3.10 이상, 저장소 루트 기준이다.

```sh
out=/dev/shm/saejae-qa   # 프로젝트 밖 아무 곳. 세 맵을 잇는 계획 하나가 100 MB쯤 쓴다

# 세 맵이 다 있을 때: 맵마다 있는 계획 전부와 이어 달리기
python3 -B tests/highpass/travel/run.py --stage 4 --out $out
python3 -B tests/highpass/travel/run.py --stage 5 --out $out

# 맵이 하나만 있을 때
python3 -B tests/highpass/travel/run.py --stage 4 --partial --group j --out $out

# 이어 달리기만, 또는 계획 하나만. --check를 붙이면 Godot 없이 형식과 맵 파일만 본다
python3 -B tests/highpass/travel/run.py --stage 4 --group cross --out $out
python3 -B tests/highpass/travel/run.py --stage 5 --group n --only main --out $out
```

끝에 나오는 `summary.json`의 `complete`가 true여야 통과다. 실패하면 `failed`의 이유와 그 실행 폴더의 `events.jsonl`, `engine.log`를 본다. 게임은 시작할 때 한 번 복사하므로 도는 동안 맵을 고쳐도 섞이지 않는다.

## 계획 파일을 두는 자리

`tests/autumn/{j,k,l}/`와 `tests/winter/{m,n,o}/`에 `main.json`을 둔다. 형식은 `tests/summer/{g,h,i}/`와 같다. 같은 폴더의 다른 `*.json`도 함께 돈다. `saves/`처럼 맵이 아닌 폴더는 `--group saves`로 고른다. 고르지 않은 폴더는 실행할 때 이름이 나온다.

폴더 대신 `m.json` 한 파일에 이름 붙은 run을 모아도 된다. `main`과 `return`(또는 `reverse`)을 이어 달리기에 쓰고, run마다 따로 재생해 하나가 실패해도 나머지를 본다.

- `main.json`은 run 하나다. 첫 맵은 `start`, 나머지는 앞 맵과 이어진 문(`JK` `KL` `MN` `NO`)에서 바로 시작하고, 다음 문 앞에서 끝난다. 문을 지나는 명령은 잇는 도구가 넣는다.
- J는 `use j_story`, L은 `use l_help`를 한 번씩 넣는다. L의 마지막 명령은 `{"op": "gate", "expect": "shut"}`이다. L만 열면 사연을 듣지 못했기 때문이다. O의 마지막은 `{"op": "gate", "expect": "open"}`이다.
- `reverse.json`은 돌아오는 길이다. 마지막 맵은 `l_prayer`나 `KL`(5스테이지는 `o_prayer`나 `NO`), 나머지는 위쪽 문에서 시작한다. 줍기와 관문은 넣지 않는다. 없으면 `<맵>.json`의 `return`(또는 `reverse`) run을, 그것도 없으면 `back.json`을 잇고 어느 맵이 그랬는지 알린다. `--back`은 이 모두에 앞선다.
- 한 맵이라도 돌아오는 길이 없으면 처음에 `NOT COVERED cross-round`라고 알리고 나머지 계획은 그대로 돌린다. `cross-round`는 `summary.json`의 `failed`에 이유와 함께 남고, `complete`는 false, 종료값은 1이다. `--check`도 종료값이 1이다.
- 다른 계획을 이으려면 `--plan k=walk.json --back l=down.json`, 파일 안의 run을 고르려면 `--plan m=m.json#main-other-lane`. 폴더째 바꾸려면 `--plans 폴더`.
- 명령을 더한 재생기는 계획 폴더의 `run.py`를 자동으로 쓴다(`tests/winter/run.py`). 다른 곳에 있으면 `--driver 파일`. 몸을 직접 옮기는 `stand`가 든 run은 이어 달리기에 넣지 않는다.

## 이어 달리기가 확인하는 것

|계획|입력|통과 조건|
|---|---|---|
|forward|타이틀에서 새로 시작해 세 맵을 지나 관문까지|돌, 여우, 장인, 저장 없이 관문이 열린다. 4스테이지는 두 부탁만, 5스테이지는 아무것도 줍지 않는다|
|without-j_story, without-l_help|같은 길에서 그 물건 앞까지 가되 누르지 않는다|관문이 닫혀 있고, 화면의 거절 문구가 빠진 것만 말한다|
|round|마지막 맵에서 첫 맵까지 내려갔다가 다시 관문까지|문 네 번을 순서대로 지나고, 돌아가서 챙긴 부탁으로 관문이 열린다|

`route.py`는 계획만 출력한다. `route.py --stage 4 [--without j_story | --round] > plan.json`으로 뽑아 `play.py --pad --tail --stage 4 plan.json`에 바로 넣을 수 있다. 왕복은 첫 맵에 돌아온 뒤 `{"op": "face", "id": "start"}`로 카메라를 스틱으로 돌려 처음 방향에 맞춘다. 시점을 상대적으로 돌리는 등반 계획이 처음 도착했을 때와 같은 조건에서 시작한다.

## 4·5스테이지에서 추가로 판정하는 것

기준은 기획의 배치 규칙을 드라이버에 옮겨 적은 값이다. 게임 데이터에서 읽지 않으므로 맵이나 `src`가 어긋나면 실패한다.

- **관문.** 4는 L에서 `help`와 `story` 둘 다, 5는 O에서 조건 없음이다. `requires`는 규약에 적힌 순서 그대로 `["help", "story"]`와 `[]`여야 한다. 하나만 챙기고 열리거나, 다른 조건이 붙거나, 가만히 서 있는데 다시 알리거나, 지도 표시가 하나가 아니거나, 다른 스테이지의 도착 문구가 나오면 실패한다.
- **부탁.** `j_story`는 `story`, `l_help`는 `help`인 loot이다. 챙기면 알림 한 번에 `n/2`가 맞고, 물건이 사라지고, 관문 알림이 먼저 오지 않아야 한다.
- **여우.** J·M은 장인과 돌, K·N은 중간보스와 돌, L·O는 돌 두 개를 알린다. 안개는 그대로여야 한다.
- **계절 지물**. 4스테이지 낙엽과 5스테이지 눈더미에서 지면과 충돌을 확인한다. clearing은 같은 마당의 적 후보 좌표를 확인하고 회피와 출구 왕복을 검증한다.
- **저장.** `s4.json`, `s5.json`만 생겨야 한다. 다른 스테이지의 저장이 생기면 실패한다.

초행자가 길을 찾는지, 풍경이 좋은지는 여기서 판정하지 않는다.

## 드라이버 자체 시험

```sh
python3 -B tests/highpass/travel/test_round.py                 # Godot 없이 1초. route.py나 run.py를 고친 뒤
python3 -B tests/highpass/travel/smoke.py --check               # Godot 없이 1초. 계획과 결함이 지금 맵·코드에 맞는지
python3 -B tests/highpass/travel/smoke.py --out $out            # 전체 19건
python3 -B tests/highpass/travel/smoke.py --out $out --only s4-gate --only bad-gate-one
```

`test_round.py`는 지어낸 계획으로 돌아오는 길을 고르는 차례와, 왕복이 빠진 묶음이 통과로 적히지 않는지 본다.

`smoke.py`는 실제 J~O에서 `tests/autumn`과 `tests/winter`의 계획을 그대로 쓰거나 앞부분만 잘라 쓴다. 맵을 새로 만들거나 이름을 바꾸지 않는다.

|정상 13건|보는 것|
|---|---|
|`s4-gate` `s5-gate`|부탁 하나로는 닫힌 L 관문, 조건 없이 열리는 O 관문|
|`s4-arena` `s5-arena`|낙엽과 눈더미 마당, 살피기|
|`s4-fox` `s5-fox`|여우가 알리는 대상, 중간보스 자리|
|`s4-saves` `s5-saves`|프로세스 셋에 걸친 돌의 저장. 들고 기도, 문 너머에 내려놓기, 가져와 쌓기|
|`s4-forward` `s5-forward` `s4-no-story` `s4-no-help` `s5-round`|이어 달리기, 부탁을 하나씩 빠뜨린 길, 왕복|

정상 사례는 재생과 `review.py`를 모두 통과해야 한다.

|반례 6건|심은 결함|
|---|---|
|`bad-plan-open` `bad-plan-shut`|관문의 기대값을 반대로 적은 계획|
|`bad-loot`|부탁만 챙기는 계획에서 수집품을 주움|
|`bad-site`|다른 마당의 적 후보를 적은 계획|
|`bad-gate-one`|부탁 하나로 열리는 관문(`gate.gd`)|
|`bad-ending`|O에 4스테이지 도착 문구(`hud.gd`)|

반례는 드라이버가 마지막 명령에서 정해 둔 이유로 멈춰야 통과다. 엔진 오류, 비정상 종료, 빠진 보고, 더 이른 정지, 다른 이유는 모두 실패다. 한 사례가 실패해도 나머지는 계속 돈다.

맵 계획이 바뀌어 사례가 보려던 명령이 빠지거나, 결함을 심을 문장이 코드에서 바뀌면 시작할 때 멈추고 어느 것인지 알린다. 앞의 것은 `cases()`를, 뒤의 것은 `DEFECTS`를 고친다.

동시에 도는 사례마다 게임 사본이 약 220 MB씩 생겼다가 끝나면 지워진다. 기본은 둘씩이고 `--jobs 1`이면 하나씩 돈다. `summary.json`의 `complete`는 19건을 모두 돌려 모두 통과했을 때만 true다.
