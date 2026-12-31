# 아트가 든 사본의 패드 검사 (`import_check`)

**판정: 재현됨, 고침.** `tests/spring/qa-travel/play.py`가 만드는 사본에는 `.godot/imported`가 없어 아트의 그림 파일을 열 수 없었다. 이제 필요한 사본에서만 재생 직전에 Godot import를 한 번 한다. `review.py`, `suite.py`, 게임, 아트는 고치지 않았다.

## 결함

`qa/artbase`를 `--source`로 주고 D를 직접 열었다. 입력은 끝까지 갔지만 `hanji.png`를 못 열어 `art/d/field.gd`가 파싱에 실패했고, 아트의 나무와 풀이 하나도 없는 채로 달렸다. 엔진 오류 때문에 실패로 처리됐으므로 잘못 통과한 기록은 아니다. 아트판에서는 이 검사가 통과할 수 없는 상태였다.

## 바꾼 것

- **조건.** 사본에 `.import` 파일이 있을 때만 한다. 회색판은 글꼴용 `.import`를 원래 걸러 내므로 0개이고, Godot을 더 띄우지 않는다.
- **위치.** 지문과 `manifest.json`을 남긴 뒤 그 실행의 `project/`에서만 한다. `copy_project`와 `freeze`는 그대로라서 `suite.py`의 중간 사본에는 `.godot`이 생기지 않고, `project_sha256`도 원본 파일만 센다. 원본의 캐시는 복사하지 않는다.
- **중단.** import가 실패하거나 지문에 든 파일을 고쳐 쓰면 재생 전에 멈추고 `import.log`나 파일 이름을 알린다.

## 결과

네 번 모두 같은 입력(`tests/river/plans/d-pace-run.json`, D 시작점 직접 진입, 패드, 2,276틱, 222.2 m)이고 `frames.jsonl`의 해시도 같다.

|사본|고치기 전|고친 뒤|
|---|---|---|
|아트판 D|**실패.** 엔진 오류 30줄, 나무 없음|통과. 오류 0줄, `review.py` 통과|
|아트판 `project_sha256`|`e95b07d3…` (575개)|같음. 사본을 두 겹 거친 값이다|
|회색판 D|통과|통과. import 없음|
|회색판에서 import에 쓴 시간|0.001초|0.001초|

- **나무.** 재생 기록에 `D FIELD spring … tiles=275`와 `D STYLE light / spring`이 남았다. 같은 사본에서 아트팀의 `nine.gd`를 D로 돌리니 플레이어 둘레에 올라온 줄기와 수관이 각 2,727개, 먹선 누락 0, 실패 0이었다.
- **겹친 사본.** 고친 뒤의 아트판은 `suite.replay`로 돌렸다(원본 → `game/` → 실행별 `project/`).
- **중단 조건.** 작은 가짜 프로젝트에서 깨진 PNG와 import가 고쳐 쓰는 `.import`를 각각 재생 전에 막았다.
- **원본.** `qa/artbase` 735개 파일은 전후 해시가 모두 같다. 새로 만든 그림·글꼴 캐시 5개는 아트 원본의 것과 바이트까지 같다.

**해시가 어긋난 곳 하나.** 회색판 프로젝트 지문은 전후가 다르다(`1cf8daa9…`, `24284329…`). 두 실행 사이인 16:22(UTC)에 다른 담당이 `maps/a_data.gd`, `a_water.gd`, `b_data.gd`를 바꿨기 때문이다. D와 `src/`는 같다. 회색판 전체 시간은 16.6초에서 46.8초로 늘었지만 늘어난 부분은 모두 Godot 재생 구간이고, 당시 5코어에 load average가 13이었다.

## 재현

```sh
# 저장소 루트. ART는 아트가 든 프로젝트, OUT은 저장소 밖 폴더. 회색판은 --source를 뺀다
python3 -B tests/spring/qa-travel/play.py tests/river/plans/d-pace-run.json --stage 2 --pad --partial --source "$ART" --out "$OUT"
python3 -B tests/spring/qa-travel/review.py "$OUT"/<실행폴더>
# 겹친 사본, 중단 조건
QA=/workspace/scratch/preart15/import_check
python3 -B $QA/tools/layers.py tests tests/river/plans/d-pace-run.json --source "$ART" --out "$OUT"
python3 -B $QA/tools/guards.py tests/spring/qa-travel "$ART/art/shared" "$OUT/guards"
```

고치기 전 `play.py`(`a74e0399…`, 지금은 `478c72f8…`)와 원본 해시 목록은 `$QA/before/`, 실행 기록은 `$QA/runs/`, 나무 집계는 `$QA/nine-d.log`에 있다.

## 남은 것

- **시간과 용량.** import는 실행마다 한 번이고 이번에는 17~27초였다. 아트를 합치면 J~O를 포함한 모든 계획에 붙는다. 아트판 사본은 하나에 76MB(import 캐시 11MB 포함)라서 2스테이지 suite 56개를 모두 돌리면 사본만 약 4.3GB다(계산값).
- **확인하지 않은 것.** 지금의 `game/`에 `art/`를 합친 상태, D가 아닌 맵, `--render`. 아트판은 `qa/artbase`가 가진 이전 공통 코드로 돌렸다.
- **`.import`도 함께 옮겨야 한다.** 그림만 있고 `.import`가 하나도 없으면 import를 하지 않으며, 그 그림을 쓰는 스크립트가 엔진 오류로 실패한다(작은 프로젝트로 확인).
- **같은 문제가 남은 도구.** `play.py`의 사본 함수를 빌려 쓰는 도구 중 `river/watch.py`, `river/older.py`, `ridge/live.py`, `spring/qa-sightline/check.py`, `reaudit/cameras/run.py`는 Godot을 직접 띄우고 import가 없다. 코드로만 확인했고 담당 밖이라 고치지 않았다. 사본을 따로 만드는 다른 도구는 살펴보지 않았다.
- **이전 기록 재사용.** `reaudit/detours/run.py`는 `play.py` 해시가 다른 보관 기록을 거부하므로 다시 돌려야 한다.
- **A·F의 물.** 이번에 `a_water.gd`와 `f_water.gd`가 들어왔는데 아트의 `af_water.gd`는 두 맵에 수위가 없다는 전제로 물을 그린다. 통합 때 맞춰 봐야 한다.
