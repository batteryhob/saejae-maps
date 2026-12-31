# 아트판 도하 검사 (`tests/summer/fords.py`)

**판정: 재현됨, 고침.** 아트판 재생 기록도 끝까지 검사한다. 회색판 결과 JSON은 고치기 전과 바이트까지 같다. 21곳 전체와 `--motor`는 돌리지 않았다.

## 결함

재생 기록에는 사본에 든 모든 파일의 해시가 있다. `sample()`은 사본에 `maps`, `src`, `fonts`만 옮긴 뒤 그 해시를 전부 확인했다. 아트판 기록은 575개 중 500개가 `art/`라서 첫 아트 파일에서 `FileNotFoundError`가 났다.

## 바꾼 것

`sample()` 하나만 고쳤다. 원본 대조(`check_source()`), 도하 판정과 수치 기준, `fords.gd`는 그대로다.

- **사본.** 재생 기록에 적힌 파일을 그대로 옮긴다. `art/`, `pieces/`, `.import`와 `.uid`까지 재생 때와 같다.
- **import.** 기록에 `.import`가 있을 때만 한 번 한다. 조건과 명령은 `play.py`와 같다. 실패하면 로그를 보이고 멈춘다.
- **해시.** Godot이 끝난 뒤 기록에 있는 파일을 모두 다시 확인한다.

## 결과

표본은 G·H·I에서 여울을 하나씩 건너는 실제 패드 재생 3개(7,647틱)다. 아트판은 `qa/artbase`, 회색판은 거기서 `art/`만 뺀 것이다.

|표본|고치기 전|고친 뒤|
|---|---|---|
|회색판, 파일 75개|결과 저장, 68초|결과 저장, 61초|
|아트판, 파일 575개|**`FileNotFoundError`**|결과 저장, 111초|

두 판의 측정값과 `frames.jsonl` 해시는 모두 같다. 최대 수심은 `g_ford1` 0.159 m, `h_ford5` 0.115 m, `i_ford1` 0.259 m다. 저장된 경우에도 종료값은 1이다. 표본에 없는 여울 18곳이 `pad.missing`에 남기 때문이다.

|부정 대조|결과|
|---|---|
|원본의 `art/g/clearance.json`에 1바이트 추가|거부, 파일 이름 표시|
|원본에서 `art/shared/hanji.png` 삭제|거부, 파일 이름 표시|
|원본의 `maps/g_data.gd`에 1바이트 추가|거부, 파일 이름 표시|
|아트판 기록을 회색판 원본으로 검사|거부, 파일 이름 표시|
|import가 사본의 `hanji.png.import`를 고쳐 씀 (대역 스크립트)|거부, 파일 이름 표시|
|import가 `ERROR:`를 내고 종료값 0 (대역 스크립트)|거부, `Godot import failed`|

`qa/artbase`에는 `pieces/`가 없어 가짜 파일로 복사와 변경 감지만 확인했다. `qa/artbase`의 파일 718개는 전후 해시가 같다.

## 재현

```sh
# game/에서. 결과는 $T/out, 로그는 $T/logs
T=/workspace/scratch/preart15/fordcheck; F=$PWD/tests/summer/fords.py; A=/workspace/scratch/preart15/qa/artbase
$T/kit/check.sh art-before $T/kit/fords.before.py art $A
$T/kit/check.sh art-after $F art $A
$T/kit/check.sh grey-after $F grey $T/grey
$T/kit/check.sh neg-import-rewrites $F art $A $T/bin/rewriting
python3 -B $T/kit/stub_checks.py $F $T/tmp   # 엔진 없이 사본, 순서, 변경 감지
```

시험 뒤에 줄바꿈과 주석만 다듬었고 구문 트리는 시험본(`kit/fords.tested.py`)과 같다. 최종 sha256은 `baff0f3b…`, 고치기 전은 `e101c459…`다.

## 통합 때 볼 것

- **새 재생만 모은 `--runs` 폴더를 쓴다.** 재생 뒤에 원본에 추가된 파일은 전부터 잡지 못한다. 회색판 기록을 아트판 원본으로 검사해도 원본 대조를 통과한다. 결과의 `source_verified`로 가릴 수 있다. 이번 표본은 아트판 575, 회색판 75였다.
- **`--partial`로 돌린 기록은 전처럼 거부한다.**
- **import는 지금 결과를 바꾸지 않는다.** 건너뛰어도 결과 JSON이 같았다. 재생과 같은 상태로 두려고 넣었고, 부하가 큰 상태에서 48초 늘었다.
- **모터 도구.** `tests/spring/qa-ground/tool.py`는 사본에서 `.import`를 빼고 import도 하지 않는다. 아트판에서는 엔진 오류로 실패할 것으로 보인다. 코드로만 확인했다.
- **`tests/summer/shore/check.py --crossings`.** 사본에 `art/`가 없어 아트판 결과 JSON을 주면 같은 `FileNotFoundError`가 난다. 해시를 읽는 부분만 따로 돌려 확인했다.
