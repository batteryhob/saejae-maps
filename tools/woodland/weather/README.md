# C·D 날씨 시험

C 송곳니재의 가을 노을과 D 너럭여울의 여름비를 미리 보는 **외부 시험용** 도구다. 본편 3·4스테이지에는 이 날씨를 넣지 않았다. 게임은 이 폴더를 읽지 않는다. 스크립트는 실행 중인 화면만 바꾸고 결과는 지정한 출력 폴더에만 쓴다.

[능선과 암벽의 먹선 비교](https://saejae-seasons.chipperpilot128.chatgpt.site/ridge/)

## 촬영

Godot 4.7.2를 쓰며 화면이 있는 환경에서 저장소 최상위 폴더를 기준으로 실행한다. 출력 폴더는 프로젝트 밖에 절대 경로로 미리 만든다. 낮과 비는 같은 이름의 PNG가 있으면 건너뛰므로 촬영할 때마다 새 폴더를 쓴다.

```bash
godot --headless --path . --import

qa="$PWD/tools/woodland/weather"
out="$(dirname "$PWD")/saejae-weather"
mkdir -p "$out/day" "$out/rain" "$out/dusk"
shoot() {
  godot -w --path "$PWD" --rendering-method gl_compatibility --audio-driver Dummy \
    --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script "$@"
}

# C 낮 4장
shoot "$qa/measure.gd" -- c "$out/day" "$qa/route.json" scout "$qa/day.json"
# D 여름비 6장
shoot "$qa/silver/study.gd" -- d "$out/rain" "$qa/boulders.json" scout "$qa/wetshots.json"
# C 가을 노을 3장
shoot "$qa/sunset/study.gd" -- "$out/dusk" c-s3 c-s2 c-s1
```

C 낮은 날씨를 바꾸지 않은 게임 화면이다. `route.json`과 `boulders.json`에는 걷는 경로가, `day.json`과 `wetshots.json`에는 촬영할 구간과 프레임이 있다. 저장소의 이 경로에서 13장을 다시 촬영했다. 같은 환경에서 외부 시험본으로 찍은 13장과 파일별로 일치했다.

## 확인한 범위

- 직전 시험본과 낮 4쌍, 비 6쌍, 노을 3쌍을 비교했다. 낮과 비의 5개 경로에서 1,680틱의 접지와 위치 기록 420개, 발걸음과 식생 표본이 일치했다.
- 개별 바위 두 구역, 소나무 수관, 풀밭, 억새의 검사 영역에는 픽셀 차이가 없었다. 움직이는 비와 잎은 촬영할 때마다 픽셀이 달라질 수 있다.
- 전체 장면이나 성능을 보증하는 시험은 아니다. 상용 GPU의 프레임 시간과 떨림은 아직 확인하지 않았다.
