# 전투터 출구 왕복 검수기 보완

**검수기의 결함이 맞고, 고쳤다.** L의 전투터 네 곳이 이제 `review.py`를 통과한다. 바꾼 파일은 `tests/spring/qa-travel/rock_audit.gd` 하나다. 지형, 게임, 시험 입력, 판정 기준은 그대로다.

|파일|전|후|
|---|---|---|
|`rock_audit.gd`|`a7b04bc8b135`|`5f440087ad61`|
|`review.py` (판정)|`390865ce827d`|같음|
|`tests/autumn/l/arenas.json` (입력)|`e91c4b26b4cc`|같음|

## 원인과 수정

출구 왕복은 길의 첫 점에서 5 m 떨어진 점까지만 갔다가 돌아왔다. `l_a4`의 `l_north`와 `l_gate`는 첫 점이 중심에서 9.2 m, 10.0 m라 5 m를 가도 반경 15 m 안이었다.

- 5 m 지점까지는 전과 같다. 몸의 실제 거리가 `clear`를 넘었으면 그대로 돌아온다.
- 못 넘었으면 같은 길의 다음 점을 1 m씩 더 밟고, 처음 넘은 점에서 돌아선다. 온 점을 거꾸로 밟아 돌아온다.
- 길이 먼저 끝나면 전처럼 실패한다.

## 전후

같은 게임 파일, 같은 패드 입력(`arenas.json`)이다.

|`l_a4` 출구|전|후|왕복|
|---|---|---|---|
|`l_north`|13.84 m, **−1.16 m**|15.74 m, **+0.74 m**|공중 0, 벽 0, 복귀. 351 → 389틱|
|`l_gate`|14.61 m, **−0.39 m**|15.61 m, **+0.61 m**|공중 0, 벽 0, 복귀. 370 → 390틱|
|`l_south`|+22.45 m|+22.45 m|989틱 그대로|
|`review.py`|종료 1, `l_leaf4: exit did not leave the clear radius`|종료 0|46,686 → 46,744틱|

- **이미 넘던 출구는 입력이 바뀌지 않았다.** `arenas.json`은 44,961틱까지 모든 프레임이 같고, 앞선 세 전투터의 왕복 열 건은 기록까지 같다.
- **`--same-source`도 통과했다.** `arenas.json`과 exits의 `exits-l.json`을 함께 넣었고 게임 지문은 둘 다 `344f440ea07a`다.
- **실패 판정은 살아 있다.** 도구 사본에서 `l_gate` 길을 6점으로 끊었더니 −0.39 m로 끝나고 `review.py`가 같은 문구로 종료 1을 냈다.

스테이지 3~5의 전투터 42곳, 걷는 출구 135곳을 맵 데이터로 계산했다. 5 m에서 모자란 곳은 위의 둘뿐이다. 나머지는 여유가 0.83 m 이상이고 도달 오차는 0.25 m라 입력이 바뀌지 않는다.

## `l_bank`와 `l_refuge`

마당 바닥이라 `rock_suite`는 지금도 `exit_not_walked`로 이름만 남긴다. `exits-l.json`이 패드로 직접 드나든 것을 고친 도구로 다시 돌려 확인했다.

|바닥|지나간 바닥|반지름 밖으로 나간 거리|공중 / 걷기 아닌 틱|
|---|---|---:|---|
|`l_refuge`|`l_p4` → `l_refuge` → `l_p4`|20.95 m|0 / 0|
|`l_bank`|`l_p3` → `l_bank` → `l_p3`|22.26 m|0 / 0|

## 알아 둘 것

- J·K와 스테이지 3·5는 새 도구로 다시 돌리지 않았다. 입력이 같다는 판단은 위 계산에 따른다.
- 판정은 거리만 본다. L의 출구 13곳 중 8곳은 돌아선 자리의 바닥이 출구가 아니라 마당이다. `l_a4`의 `l_north`도 `l_p4` 위에서 돌아선다. 전부터 그랬고 기준은 손대지 않았다.
- `l_bank`와 `l_refuge`를 드나든 입력은 벽 접촉을 기록하지 않는다. 땅에 붙어 걸었는지와 바닥만 확인했다.
- `docs/autumn/l.md`의 "걷는 출구 13곳의 왕복을 확인했다"는 당시 두 곳이 반지름을 넘지 못한 기록이다. [exits.md](exits.md)의 "공통 검사의 기존 문제"는 이 수정으로 풀렸다. 두 문서는 담당 밖이라 고치지 않았다.

## 재현

```sh
cd game
qa=tests/spring/qa-travel; out="$(mktemp -d)"
for plan in tests/autumn/l/arenas.json ../radius/plans/exits-l.json; do
  python3 -B $qa/play.py $plan --stage 4 --pad --tail --partial --out "$out"
done
python3 -B $qa/review.py --same-source "$out"/*/          # 종료 0
python3 -B ../radius/tools/predict.py . | grep short      # 5 m에서 모자란 출구
```

`preart15/radius/`에 있다. 원본과 최종본은 `before/`, `after/`, 입력은 `plans/`, 반례 도구는 `short/`, 주행 기록은 `out/*.tar.zst`, 판정 결과는 `logs/`다. 압축본을 풀어 `review.py`를 다시 돌린 결과도 같다.
