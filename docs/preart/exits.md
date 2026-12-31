# K·L 전투터 출구 기록 보완

[autumn.md](autumn.md)가 남긴 의심 세 건만 확인했다. **셋 다 실제로 이어진 자리여서 `exits`에 더했다.** 지형, 위치, 길, 플레이 로직은 바꾸지 않았다.

|맵|전투터|더한 출구|판정|
|---|---|---|---|
|K 가랑잎골|`k_a4`|`k_ft`|기록 누락. 고침|
|L 노을고개|`l_a3`|`l_bank`|기록 누락. 고침|
|L 노을고개|`l_a4`|`l_refuge`|기록 누락. 고침|

|파일|전|후|
|---|---|---|
|`maps/k_data.gd` (248행)|`5b7e77885d78`|`381edb4b06e8`|
|`maps/l_data.gd` (271, 272행)|`f8b8e6c6370e`|`7a81e5fa7445`|

## 기준

A의 `a_f19`와 B의 `b_f21`은 두 조건을 채워 더한 출구다.

1. 선언한 경로(`routes`)에서 전투터 바닥과 바로 이웃하는데 `exits`에 없다.
2. 실제로 걸어서 드나든다.

보완 전 A·B를 첫 조건으로 훑으면 그 둘만 나온다. K·L의 전투터 아홉 곳을 같은 조건으로 훑으면 의심된 세 곳만 나오고, 고친 뒤에는 0이다.

## 걸어서 확인한 것

점프 없이 전투터 가운데나 안쪽에서 나갔다가 돌아왔다. 세 번 모두 발이 땅에서 뜬 틱은 0이고, 다른 바닥을 거치지 않았다.

|이음|선언한 경로|맞닿은 길이|이음매 경사|왕복한 바닥|
|---|---|---:|---:|---|
|`k_p4`–`k_ft`|`k_side4`|5.3 m|최대 3.2°|`k_p4` → `k_ft` → `k_p4`|
|`l_p3`–`l_bank`|`l_side9`|27.2 m|최대 12.3°|`l_p3` → `l_bank` → `l_p3`|
|`l_p4`–`l_refuge`|`l_main2`, `l_return1`|16.5 m|최대 11.8°|`l_p4` → `l_refuge` → `l_p4`|

맞닿은 길이는 게임의 `floor_at`을 0.1 m 간격으로 읽어 이음매의 양 끝 사이를 잰 값이다. 기존 주행에도 `k-perch`의 `k_ft` → `k_p4`, `l-main`의 `l_p3` ↔ `l_bank`, `l-pits-w`의 `l_refuge` → `l_p4`가 남아 있다.

## 전후 비교

|항목|전|후|
|---|---|---|
|구조 검사 `check` / `check_built` 오류 (K, L)|0 / 0|0 / 0|
|지면 높이 전체의 지문 (K / L)|`0b51347a` / `699fc093`|같음|
|`exits`를 뺀 맵 데이터의 지문 (K / L)|`61b96078` / `518c4809`|같음|
|같은 입력의 L 주행|18,764틱|모든 틱이 같음|
|같은 입력의 K 주행|16,350틱|17,143틱. 16,234틱까지 같고, 그 뒤 `k_ft` 왕복이 더해짐|
|`k_a4`에서 걸어 왕복한 출구|3|4|

고친 뒤 공식 구조 검사 `rules`도 통과했다(718건).

게임은 맵을 열 때 `exits`의 이름이 맞는지만 본다. 따라서 이 수정 전 파일로 돌린 통합 주행 결과는 그대로 쓸 수 있다. 파일 해시만 다르다.

## 알아 둘 것

- **시험 입력에 주는 영향.** `rock_suite`는 `exits`를 따라 걷는다. K의 `arena`는 왕복이 하나 늘어 `docs/autumn/k.md`의 "출구 열셋"이 열넷이 된다. `l_bank`와 `l_refuge`는 마당(pad)이라 `rock_suite`가 걷지 않고 `not_walked`에 이름만 남긴다. 그래서 위처럼 따로 걸었다.
- **`l_a4`의 `l_south`는 `l_p4`와 직접 닿지 않는다**(맞닿은 길이 0 m). `l_refuge`를 지나 이어진다. 더하는 일만 맡아 그대로 두었다. 이 전투터의 출구 이름은 넷이지만 어귀는 `l_north`, `l_gate`, `l_refuge` 셋이다.
- **출구 왕복 검사 후속 확인.** 처음에는 `l_a4`의 `l_north`와 `l_gate`가 반경 안에 남았다. [검수기 보완](radius.md) 후 [같은 전투터 입력과 직접 왕복](checks/l-exits.json)을 둘 다 통과했다. 시험에 쓴 [K](checks/exits-k-direct.json)와 [L](checks/exits-l.json)의 경유 지점을 보관했다.
- **돌리지 않은 것.** `k/arena.json`과 `l/arenas.json` 전체. 바뀐 세 전투터의 `rock_suite`만 짧은 입력으로 돌렸다.

## 재현

`preart15/exits/`에서 돌린다. `base/`는 고치기 전 데이터가 든 사본이다.

```sh
python3 -B tools/beside.py ../game a b k l                  # 첫 조건. "beside but not listed"가 모두 -
python3 -B tools/go.py before base plans/exits-k.json plans/exits-l.json
python3 -B tools/go.py after ../game plans/exits-k.json plans/exits-l.json plans/exits-k-direct.json   # exits-l은 위의 기존 문제로 전후 모두 FAIL
python3 -B tools/same.py out/before/exits-l out/after/exits-l
python3 -B tools/crossings.py out/after/exits-k-direct/frames.jsonl.zst --between k_ft k_p4
python3 -B tools/crossings.py out/after/exits-l/frames.jsonl.zst --between l_p3 l_bank --between l_p4 l_refuge
godot --headless --path ../game --script $PWD/tools/built.gd -- k l
godot --headless --path ../game --script $PWD/tools/contact.gd -- l l_p3 l_bank l_p4 l_refuge l_p4 l_south
cd ../game && python3 -B tests/highpass/contract/run.py --live 4 --only rules
```

원본은 `exits/before/`, 최종본은 `exits/after/`, 입력은 `exits/plans/`, 주행 기록은 `exits/out/`, 검사 로그는 `exits/logs/`에 있다.
