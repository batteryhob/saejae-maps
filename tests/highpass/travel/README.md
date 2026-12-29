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
|forward|타이틀에서 새로 시작해 세 맵을 지나 관문까지|돌, 여우, 장인, 레버, 저장 없이 관문이 열린다. 4스테이지는 두 부탁만, 5스테이지는 아무것도 줍지 않는다|
|without-j_story, without-l_help|같은 길에서 그 물건 앞까지 가되 누르지 않는다|관문이 닫혀 있고, 화면의 거절 문구가 빠진 것만 말한다|
|round|마지막 맵에서 첫 맵까지 내려갔다가 다시 관문까지|문 네 번을 순서대로 지나고, 돌아가서 챙긴 부탁으로 관문이 열린다|

`route.py`는 계획만 출력한다. `route.py --stage 4 [--without j_story | --round] > plan.json`으로 뽑아 `play.py --pad --tail --stage 4 plan.json`에 바로 넣을 수 있다. 왕복은 첫 맵에 돌아온 뒤 `{"op": "face", "id": "start"}`로 카메라를 스틱으로 돌려 처음 방향에 맞춘다. 시점을 상대적으로 돌리는 등반 계획이 처음 도착했을 때와 같은 조건에서 시작한다.

## 4·5스테이지에서 추가로 판정하는 것

기준은 기획의 배치 규칙을 드라이버에 옮겨 적은 값이다. 게임 데이터에서 읽지 않으므로 맵이나 `src`가 어긋나면 실패한다.

- **관문.** 4는 L에서 `help`와 `story` 둘 다, 5는 O에서 조건 없음이다. `requires`는 규약에 적힌 순서 그대로 `["help", "story"]`와 `[]`여야 한다. 하나만 챙기고 열리거나, 다른 조건이 붙거나, 가만히 서 있는데 다시 알리거나, 지도 표시가 하나가 아니거나, 다른 스테이지의 도착 문구가 나오면 실패한다.
- **부탁.** `j_story`는 `story`, `l_help`는 `help`인 loot이다. 챙기면 알림 한 번에 `n/2`가 맞고, 물건이 사라지고, 관문 알림이 먼저 오지 않아야 한다.
- **여우.** J·M은 장인과 돌, K·N은 중간보스와 돌, L·O는 돌 두 개를 알린다. 안개는 그대로여야 한다.
- **차는 지물.** `rock_suite`에 4는 `leaf`, 5는 `snow`를 넣는다. 거리와 방향, 3초 기절, 8초 재사용, 16방향 회피, 출구 왕복을 3스테이지와 같은 기준으로 잰다. 벽이나 다리로 나가는 출구는 걸어서 잴 수 없어 `not_walked`에 이름이 남는다. 그 출구는 등반 계획으로 확인한다.
- **저장.** `s4.json`, `s5.json`만 생겨야 한다. 다른 스테이지의 저장이 생기면 실패한다.

초행자가 길을 찾는지, 풍경이 좋은지는 여기서 판정하지 않는다.

## 드라이버 자체 시험

```sh
python3 -B tests/highpass/travel/test_round.py                 # Godot 없이 1초. route.py나 run.py를 고친 뒤
python3 -B tests/highpass/travel/smoke.py --out $out            # 전체
python3 -B tests/highpass/travel/smoke.py --out $out --only s4-gate --only bad-gate-one
```

`test_round.py`는 지어낸 계획으로 돌아오는 길을 고르는 차례와, 왕복이 빠진 묶음이 통과로 적히지 않는지 본다.

`smoke.py`는 G·H·I를 이름만 바꿔 J~O 자리에 넣은 사본을 프로젝트 밖에 만들고, 3스테이지의 입력으로 재생한다. J~O가 없어도 돈다. 사본은 드라이버를 시험하는 용도이며 맵 설계가 아니다. `bad-`로 시작하는 경우는 계획이나 `src` 사본에 결함을 하나 넣은 것이고, 드라이버가 정해진 이유로 멈춰야 통과다. 드라이버, 관문, 부탁, 차는 지물의 코드를 고친 뒤 다시 돌린다.
