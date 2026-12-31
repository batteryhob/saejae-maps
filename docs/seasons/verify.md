# 15개 맵 환경 아트 대조 방법

전체 개발 저장소에서 Bash, Godot 4.7.2, Xvfb, Python 3, Pillow, NumPy, SciPy를 사용한다. 게임만 담은 ZIP에는 검수 도구가 없다. 아래 경로는 모두 임시 폴더다. 설치된 `godot`의 버전을 먼저 확인한다.

이 문서는 건물을 합치기 전의 계절 검수를 재현한다. 건물을 포함한 개발판은 [건축 검수 절차](../vistas15/verify.md)를 따른다.

## 비교용 사본

```bash
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1 LP_NUM_THREADS=2 LIBGL_ALWAYS_SOFTWARE=1
out=$(mktemp -d)
scripts="$PWD/.agents/skills/saejae-level-review/scripts"
cases="$PWD/docs/seasons/cases"
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
for v in before after; do
  rev=43fa847
  if [[ $v == before ]]; then rev=d6de672; fi
  mkdir "$out/$v"
  git archive "$rev" art src maps fonts main.tscn project.godot tools tests | tar -xf - -C "$out/$v"
done
godot --headless --path "$out/after" --script "$scripts/trails.gd" -- "$out/trails.json"
```

## 식생 장부와 실제 배치

두 판 모두 지금의 [전수 조사 도구](../../tools/woodland/audit/census.py)를 사용한다. 맵 자체를 가져오기 전에 실행한다. 주의할 구간을 보고하는 종료값 1은 [표와 좌표](../nature/census.md)를 직접 검토하고 누락·오류가 있는 실행은 폐기한다.

```bash
for v in before after; do
  opts=()
  gate=()
  if [[ $v == after ]]; then
    opts=(--before "$out/count-before/census.json")
    gate=(--reject-miniatures)
  fi
  python3 tools/woodland/audit/census.py --game "$out/$v" --out "$out/count-$v" "${opts[@]}" || test $? = 1
  python3 "$scripts/vegetation.py" abc def ghi jkl mno --root "$out/$v" \
    --sight "$PWD/docs/nature/checks/gl-sight.json" --areas "$PWD/docs/preart/checks/counts.json" \
    --legacy-root "$out/before" --trails "$out/trails.json" --canopy "$out/count-$v/raw" \
    "${gate[@]}" > "$out/$v.json"
done
```

## 게임 카메라와 입력

이동과 정지 구도를 구분한다. 24개 보행은 120틱 뒤의 화면을 찍는다. 15개 이동은 60틱 동안 15회 자세와 시선을 기록한다. 구판에 보관한 이미지는 맵당 앞 6장과 H의 15장이고 신판은 모두 15장이다. 38개 고정 구도는 캐릭터를 한 번 놓고 바닥에 안착시킨 화면이다. 시야 검사용 맵 자리와 별도로 선택한 길가, 폭포가 포함된다.

```bash
gl=(xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' godot -w --rendering-method gl_compatibility --audio-driver Dummy --disable-render-loop --fixed-fps 60)
for v in before after; do
  root="$out/$v"
  export XDG_DATA_HOME="$out/$v-profile"
  godot --headless --path "$root" --import > "$out/$v.import"
  for kind in screens motion fixed; do
    mkdir -p "$out/$kind/$v"
    python3 "$scripts/seasonal_play.py" "$out/$kind/$v" --stamp "$root"
  done
  shots=shots
  if [[ $v == before ]]; then shots=probe; fi
  s=0
  for group in abc def ghi jkl mno; do
    s=$((s+1))
    d="$out/screens/$v"
    "${gl[@]}" --path "$root" --resolution 1280x720 --script res://tools/woodland/audit/nine.gd -- "$group" "$d" > "$d/$group.log" 2>&1
    for i in 0 1 2; do
      m=${group:$i:1}
      d="$out/motion/$v"
      mkdir "$d/$m"
      "${gl[@]}" --path "$root" --resolution 768x432 --script res://tools/woodland/weather/measure.gd -- \
        "$m" "$d/$m" "$cases/route.json" record "$cases/$shots.json" > "$d/$m.log" 2>&1
      d="$out/fixed/$m-$v"
      mkdir "$d"
      FIELD="$m" EYE_MAPS="$m" DEST="$d" CASES="$cases/$m.json" \
        "${gl[@]}" --path "$root" --resolution 1280x720 --script res://tests/spring/qa-eye/views.gd -- --stage="$s" > "$d/screen.log" 2>&1
    done
  done
done
python3 "$scripts/seasonal_play.py" "$out" --before "$out/before" --after "$out/after" > "$out/paths.json"
python3 "$scripts/view_pairs.py" "$out/fixed" --before "$out/before" --after "$out/after" > "$out/views.json"
python3 "$scripts/shrub_assets.py" --logs "$out/screens/after" > "$out/shrubs.json"
```

## 계절 효과 연속 촬영

[카메라와 프레임 기록](checks/season-clips.json)에서 각 구간의 실제 위치와 방향, 촬영 장수를 확인한다. 입력으로 지정한 발 위치와 지형에 접지한 최종 위치는 다를 수 있다. 앞 절에서 가져온 통합본으로 게임 시간과 셰이더 시간을 같은 간격으로 진행한다. 60틱 중 네 틱마다 한 장씩 저장하므로 15fps로 재생한다. 이 값은 녹화 속도다. GPU 성능은 별도로 측정해야 한다.

```bash
python3 - "$out/air.json" <<'PYTHON'
import json, sys
from pathlib import Path
book = {}
for row in json.loads(Path("docs/seasons/checks/season-clips.json").read_text())["shots"]:
    book.setdefault(row["map"], []).append(row["view"])
Path(sys.argv[1]).write_text(json.dumps(book))
PYTHON
for tag in petals rain mist maple embers snow; do
  d="$out/air/$tag"
  mkdir -p "$d"
  python3 "$scripts/seasonal_play.py" "$d" --stamp "$out/after"
  "${gl[@]}" --path "$out/after" --resolution 960x540 --script res://tools/woodland/audit/season_clips.gd -- \
    "$out/air.json" "$d" "$tag" > "$d/record.log" 2>&1
  grep '^SHOT ' "$d/record.log"
done
```

[계절 효과 영상](gallery/moving-seasons.mp4)에서 꽃잎, 비, 폭포 아래의 물안개, 단풍잎, 검은 붓획에 납작하게 붙은 주홍 불티, 눈발 순으로 살핀다. 명암이 다른 배경에서 효과가 실제로 구별되는지, 길이나 단서가 묻히지 않는지도 이동 화면과 대조한다.

### 잔불의 시간 변화

[불씨 6초](gallery/embers.mp4)는 같은 자리를 90프레임 촬영한다. [계절 효과 영상](gallery/moving-seasons.mp4)에는 앞 36프레임만 넣었다. 다음 명령은 위에서 만든 촬영 목록에서 L 한 곳의 길이만 바꾼다.

```bash
python3 - "$out/air.json" "$out/long.json" <<'PYTHON'
import json, sys
from pathlib import Path
shots = json.loads(Path(sys.argv[1]).read_text())
for v in shots['l']:
    if v['name'] == 'embers':
        v['frames'] = 90
Path(sys.argv[2]).write_text(json.dumps(shots))
PYTHON
mkdir -p "$out/long"
"${gl[@]}" --path "$out/after" --resolution 960x540 --script res://tools/woodland/audit/season_clips.gd -- \
  "$out/long.json" "$out/long" embers > "$out/long.log" 2>&1
```

[밝기 비교](checks/coal-light.json)에서 대상은 960×540 화면의 우측 비탈이다. 왼쪽 위가 원점이며 X는 690 이상 960 미만, Y는 139 이상 300 미만이다. [조정 직전](checks/slope-plate.json)과 이후의 첫 36프레임을 사용한다. 8비트 RGB에서 R이 105보다 크고 R−B와 1.3×(R−G)가 모두 48을 넘은 적이 있는 화소를 각 영상에서 선택한다. 이 화소들에서 밝기 0.2126R + 0.7152G + 0.0722B를 계산하고 15프레임 간격의 차이에 절댓값을 취해 평균을 냈다. 두 판에서 선택된 화소 수가 다르므로 미술 판정에는 같은 시점의 영상을 같이 본다. [붓획 비교](checks/ink-off.json)는 불씨의 시간 변화 조정 전에 양쪽 모두 식생과 발광을 끈 별도 실험이다.

## 단서 가림

[가림 시험](../nature/glsight.md)에서 각 맵의 저비용 검사 결과를 `$out/gl/<맵>` 아래에, 표준 출력과 오류는 `$out/gl/<맵>.log`에 모은다. `glfull`에도 같은 구조를 쓴다. [2323c06](https://github.com/batteryhob/saejae-maps/tree/2323c0655b385bbac55644455ff71a5c6a756b0d)에서 15개 맵을 검사했다. 최초 결과에 수변 보완판과 장마판의 같은 관찰 쌍을 덮어써 직전 349쌍을 복원했다. 최초와 직전 두 판에서 다시 볼 대상을 합치고 F의 관문 두 곳은 반드시 전체 화면으로 재검했다.

최종 배포판은 가을에만 쓰이는 셰이더 변경분을 [실행본 대조표](checks/coal-retake.json)로 확인했다. 아래 명령은 현재 판 전체를 [직전 15맵 기록](checks/gl-weather.json)과 비교한다. J·K·L만 다시 검사할 때는 `fields=jkl`로 실행한다. 당시 측정에는 그 세 맵의 보행 6구간, 고정 구도, 이동, 단풍·불씨 영상 및 4스테이지 패드 4개 경로를 다시 포함했다. 나머지 맵은 앞선 검사 결과를 유지했다.

```bash
fields=abcdefghijklmno
baseline=docs/seasons/checks/gl-weather.json
for pass in gl glfull; do
  d="$out/$pass"
  mkdir -p "$d"
  python3 "$scripts/seasonal_play.py" "$d" --stamp "$out/after"
  for ((i=0;i<${#fields};i++)); do
    m=${fields:$i:1}
    opts=()
    if [[ $pass == glfull ]]; then
      pairs=$(python3 -c 'import json,sys; print(",".join(json.load(open(sys.argv[1]))[sys.argv[2]]))' "$out/again.json" "$m")
      if [[ -z "$pairs" ]]; then continue; fi
      opts=(--full --only="$pairs")
    fi
    "${gl[@]}" --path "$out/after" --resolution 640x360 --script res://tools/woodland/audit/gl_sight.gd -- \
      "$m" "$d/$m" "${opts[@]}" > "$d/$m.log" 2>&1 || test $? = 1
  done
  PYTHONPATH="$scripts" python3 - "$out" "$baseline" "$fields" "$pass" <<'PYTHON'
import json, sys
from pathlib import Path
from sight_pairs import verify, regressed
root, prior = map(Path, sys.argv[1:3])
fields, step = sys.argv[3:]
full = root / 'glfull' if step == 'glfull' else None
result = verify(prior, root / 'gl', full, root / 'after', fields)
if full is None:
    if 'f' in fields:
        result['f'] = sorted(set(result['f']) | {'f_b10-BOSS', 'f_b14-BOSS'})
    dst = 'again.json'
else:
    dst = 'gl-sight.json'
(root / dst).write_text(json.dumps(result, indent=2, allow_nan=False))
if full and regressed(result):
    raise SystemExit(1)
PYTHON
done
```

전체를 다시 찍는 경우에는 `sight_pairs.py`의 `--baseline docs/seasons/checks/gl-weather.json`도 같은 기준이다. 이전 판에서 정면으로 보인 단서가 고개를 돌려야만 보이거나 어느 쪽에서도 보이지 않으면 최종 명령이 실패한다. 가려졌던 곳은 재검 목록에 수동으로도 추가해 전체 화면으로 본다. 지문은 원본 데이터와 스크립트를 묶으며 자동 생성되는 UID·import 파일은 제외한다. 배포 ZIP은 이 파일까지 포함해 별도로 대조한다. 수치 검사로 원화와의 유사도나 플레이어의 첫인상을 승인하지 않는다.

## 식재 간격, 화재, 이전 판과 비교

현재 저장소에서 위의 `out`을 그대로 쓴다. 전체 조사 결과에는 배치표에 있으나 제자리에 보이지 않는 행도 남긴다. C·K·L의 이동과 솎기는 [별도 대조](../nature/omit.md)에서 원인을 확인한다.

```bash
python3 -B tools/woodland/placement/compare_art.py "$out/after"
python3 -B tools/woodland/placement/compare_art.py --reference tools/woodland/audit/assets-d6de672.json "$out/before"
python3 -B "$scripts/shrub_assets.py" --logs "$out/screens/after"
godot --headless --path "$out/after" --fixed-fps 60 --script res://tools/woodland/shrubs/plant.gd -- abcdefghijklmno --check
python3 -B tools/woodland/audit/charcheck.py --out "$out/char" --game "$out/after"
```

[패드 경로 20개](../nature/verify.md#20개-진행-시험)는 가져오기 전 게임 사본에서 실행한다. Godot 초기 가져오기가 만든 파일이 입력 해시에 섞이지 않아야 한다. 1스테이지는 같은 다섯 계획을 순서대로 `play.py --stage 1 --pad --tail`에 지정한 뒤 `tests/reaudit/first/check.py --runs`로 다섯 실행 폴더를 한꺼번에 읽을 수도 있다. 가상 패드 재생은 이동·저장·복귀의 회귀 검증이다. 실제 화면의 시야와 식생 평가는 위 GL 검사로 구별한다.
