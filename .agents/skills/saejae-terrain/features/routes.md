# 세 맵의 본길, 갈림길과 귀환

## Sub-features

1. 기존 맵은 [A 데이터](../../../../maps/a_data.gd)의 `routes.via`처럼 출입구부터 끝까지 ID를 따라간다. 중간 지점을 옮기기 전에 관련 `beats`, `arenas.exits`, `props`, `links`, 저장 ID와 테스트 입력을 찾는다. 새 맵은 [독립 장면](../../../../maps/a.tscn)과 같은 구조로 `maps/<id>.tscn`의 `data_script`에 `maps/<id>_data.gd`를 묶는다. 지형과 경로는 `const DATA`에 두고, 진행 상태는 [Journey](../../../../src/journey.gd)에서 관리한다.
2. 스테이지마다 서로 다른 세 맵을 그린다. [스키마](../../../../src/schema.gd)의 `STAGES / ENTRY / NEIGHBORS`에서 첫 맵의 `start`, 양쪽에서 같은 ID를 쓰고 `to`가 서로를 가리키는 문, 마지막 `BOSS`와 필수 조건을 읽는다. `PER_MAP / ROLES / TAUGHT`로 맵별 물건·인물·힌트를 정한다. 관문 건물 가시성과 `gate` 진행 조건은 따로 확인한다.
3. `main`은 벽 발치와 정상을 관통하는 경로, `return`은 벽 없이 돌아오는 경로다. 돌마다 `stone`에서 `plinth`나 문까지 `carry`를 한 개 이상 적는다. 운반 중 등반도 가능하다. `side`는 보상·조망과 되돌아갈 입구를 직접 설계한다. 돌 네 개를 모으지 않고도 관문까지 갈 수 있는지 별도로 시험한다.
4. 같은 구간의 보이는 것과 숨는 것을 구분한다. A의 `a_b1`에서는 `a_w2`가 보이고 `AB`가 가려진다. `a_b2`에서는 `AB`가 보인다. 늦게 보여야 할 목표가 처음부터 보이면 앞산의 코와 길의 방향을 바꾸고, 가렸던 앞길과 복귀 시야를 다시 본다.

## How to get to it (user POV)

첫 스테이지에서 감돌벼루를 출발한다. 큰벼루 쪽 `a_w2`를 오르거나 물길 쪽 `a_w1`으로 돌아간다. `AB`로 도래골에 들어가 `BC`를 지난 뒤 돌아온다. 별도 새 게임에서 `a_stone1`을 집고 기도굴 앞 `a_plinth`에 쌓은 뒤 `a_prayer`에서 저장한다.

## Driving it with Godot

```sh
python3 "$qa" drive "$run" tests/spring/qa-contract/stages.gd
python3 "$qa" drive "$run" tests/highpass/contract/rules.gd
python3 "$qa" replay "$run" tests/plans/round-trip.json
python3 "$qa" replay "$run" tests/plans/stones-loop.json
python3 "$qa" replay "$run" tests/plans/gate-left.json
```

- 앞의 두 검사는 A~I와 J~O의 스테이지 계약과 고의로 잘못 만든 사본을 다룬다. `STAGE_INTEGRITY`, `HIGHPASS`의 검사 수가 양수이고 `failures=0`이어야 한다. `QA_MAP=all`로 돌린 `schema_spec.gd`의 묶음 범위는 A~C다.
- 뒤의 세 [입력 계획](../../../../tests/README.md)은 A~C용이다. `REPLAY`에 표시된 경로 아래 `*-saejae/results.json`, 회차별 `events.jsonl`, `frames.jsonl`에서 문 통과 순서 A→B→C→B→A, 돌의 `carried → stacked`와 기도 후 저장, 관문을 통한 보스 진입 신호를 각 계획에 맞춰 대조한다. 플레이어·진행 상태를 검사 중 직접 변경하지 않는다.
- 다른 스테이지의 패드 입력은 [공통 주행기](../../../../tests/spring/qa-travel/play.py)로 돌린다. 아래는 G~I의 귀환이다. 직접 진입은 지정 구간의 검수이며 타이틀부터의 진행도 따로 실행한다.

```sh
python3 -B "$project/tests/spring/qa-travel/play.py" --source "$project" \
  --pad --stage 3 --out "$run/return" "$project/tests/summer/return.json"
```

## Gotchas

- 현재 A~O는 다섯 묶음이다. 새 ID를 늘리면 장면에 앞서 `Schema.STAGES`와 `Journey.STAGES`, 제목·저장·지도에서 읽는 맵 목록, 검사기의 `FIELDS / ENTRIES`와 정상·오류 입력을 함께 대조한다. 등록되지 않은 맵을 기존 ID로 덮어 시험하지 않는다.
- 쉬운 경로만 통과하거나 본길을 우회해 벽·관문 요건을 무력화하면 반려한다. 첫 오차 틱에서 입력과 실제 충돌을 비교하고 기존 실패 계획은 보존한다. `via` 삭제, 필수 조건 완화, 좌표 순간이동으로 검사를 통과시키지 않는다.
