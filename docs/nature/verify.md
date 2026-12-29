# 통합본 다시 재기

Godot 4.7.2, Python 3.10 이상, Bash와 Git을 사용했다. 전체 저장소의 `integration/af-nature-15`를 기준으로 한다. 프로젝트 ZIP에는 검사 도구가 없다. 최초 가져오기가 만든 UID가 측정 대상에 섞이지 않도록 임시 사본에서 실행한다.

```bash
set -euo pipefail
out=$(mktemp -d)
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
mkdir "$out/game"
git archive HEAD | tar -xf - -C "$out/game"
cd "$out/game"
python3 -B tools/woodland/placement/compare_art.py .
python3 -B tools/woodland/j_o/build.py --out "$out/plant" --check j k l m n o
```

[계절과 카메라](artchecks.md), [단서별 판정과 고해상도 확인](glsight.md)에는 렌더링 명령이 따로 있다. 다음은 패드 검사를 방해하지 않게 가져오기 전 게임을 복사해 물을 재는 방법이다.

```bash
cp -R "$out/game" "$out/view"
(
  cd "$out/view"
  godot --headless --path . --import
  godot --headless --path . --fixed-fps 60 --script "$PWD/docs/nature/checks/riverart-check.gd" -- afghij
  xvfb-run -a -s '-screen 0 1280x720x24' godot -w --path . --rendering-method gl_compatibility \
    --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 \
    --script "$PWD/docs/nature/checks/riverart-check.gd" -- afghij
)
```

각 실행에서 6개 맵과 14개 낙차가 나와야 한다. 각 `crest` 양쪽 수가 같고 `hidden`, `pierced`, `bad`가 모두 0이며 엔진 오류가 없는지 확인한다. 빌드 시간은 부하에 따라 달라진다. [검수 때의 수치](checks/water-mesh.txt)를 참고한다.

## 20개 진행 시험

각 시험은 별도 폴더에 사본과 원시 기록을 보관한다. 장시간 실행되며 수 GB의 공간이 필요하다. 아래 명령은 위에서 만든 임시 사본에서 이어서 실행한다.

```bash
mkdir -p "$out"/s{2,3,4,5}
python3 -B tests/reaudit/first/check.py --out "$out/s1" > "$out/s1.json"
python3 -B tests/spring/qa-travel/suite.py --group cross --out "$out/s2" --timeout 5400
python3 -B tests/summer/route.py > "$out/story.json"
for plan in "$out/story.json" tests/summer/return.json tests/summer/saves/{cross,all}.json
do
  name=$(basename "$plan" .json)
  mkdir -p "$out/s3/$name"
  python3 -B tests/spring/qa-travel/play.py --pad --tail --stage 3 --out "$out/s3/$name" \
      --timeout 5400 "$plan" > "$out/s3/$name.log" 2>&1
  run=$(head -1 "$out/s3/$name.log")
  python3 -B tests/spring/qa-travel/review.py --same-source "$run" > "$out/s3/$name.json"
  python3 -B tests/summer/saves/evidence.py "$run" > "$out/s3/$name-events.json"
done
python3 -B tests/highpass/travel/run.py --stage 4 --group cross --out "$out/s4" --timeout 5400
python3 -B tests/highpass/travel/run.py --stage 5 --group cross --out "$out/s5" --timeout 5400
```

1스테이지는 `s1.json`, 2·4·5스테이지는 각각 실행 폴더의 `summary.json`, 3스테이지는 개별 검수 결과의 첫 원소를 파일 이름으로 묶은 사전이 비교 대상이다. [통합 전](../preart/checks/)과 [통합 후](checks/)의 같은 이름 `s1.json`~`s5.json`에서 모든 깊이의 `run`과 `project_sha256`만 제외해 비교했다. 별도로 각 실행의 `manifest.json`에서 `sha256` 중 `project/`로 시작하는 키의 접두어를 떼고 [다운로드한 ZIP](checks/package.json)의 `files`와 일치하는지 검사했다.
