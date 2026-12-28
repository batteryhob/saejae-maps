# D 카메라 재촬영

검수 지점의 원래 마우스 입력과 게임 카메라를 쓴다. 이전 20 fps 궤적에서 2프레임마다 한 번씩 렌더하므로 영상은 10 fps다. 게임 물리 틱은 60 Hz로 유지했다. 근접 처리만 바꾼 산허리 실험과 최종 배치의 사진은 각각 1280×720이고 영상은 960×540이다. 비교 사진은 모두 후처리를 끈 원본이다. 지형과 풍경을 별도 배경 화면으로 대체하지 않았다.

- `reference/`는 위치 보정 전 20 fps의 궤적이다. 기본 위치, 회전, 물리 틱을 비교하는 기준이다.
- `results/`는 이번 촬영 기록이다. `photo`는 최종 아트 사본, `film`은 해당 왕복 촬영에 해당한다. 산허리 영상은 나무 이동과 가지 가림 보정 시점에 먼저 찍었다. 통합 후 뿌리 끝 맞춤은 정지 사진에서 확인한다. `steps`는 냇가 마지막 자세에서 전진과 후진을 추가한 검사다.
- `check.py`는 로그를 이전 궤적과 대조한다. 상영 속도를 바꾸더라도 월드 시간이 뒤로 가지 않도록 역회전 마우스 입력도 따로 실행했다. 회전 입력이 정확히 같은 때를 궤적에서 찾아 비교한다.
- `results/dither.json`은 산허리 12초 창에서 재계산한 상관계수다. `shelf-old`와 `shader`를 대조한다. `shelf-new`에는 이미 나무가 옮겨졌으므로 같은 가지에 대한 수치로 인용하지 않는다.
- `results/photos.sha256`은 [검수 웹페이지](https://saejae-turn.chipperpilot128.chatgpt.site/fix/)의 원본 PNG들에 대한 해시다. 사진은 해당 페이지의 파일명으로 열 수 있다.

## 재촬영 명령

Godot 4.7.2, X11, 임포트된 별도 아트 사본이 필요하다. 아래 명령은 이 파일이 있는 곳에서 실행한다. 아트 사본은 P, 원맵 사본은 RAW로 구분한다. 기존 촬영 자료를 보존하려면 새 출력 폴더를 지정한다. PNG를 원하면 `RAWDATA`를 설정하지 않는다. 한글 경로나 공백이 있는 위치도 큰따옴표로 묶는다.

```bash
export P=/path/to/imported-art-copy
export RAW=/path/to/imported-plain-copy
bash control.sh "$RAW" /tmp/new-plain-control
export D_STYLE=light D_ECO=on D_MUK=all STRIDE=3 WIDTH=960
D_SEASON=autumn PICK=shelf FRAMES=0-959-2 REVERSE=480 bash repeat.sh "$P" /tmp/new-shelf
D_SEASON=summer PICK=falls FRAMES=0-219-2 BENCH=110 REVERSE=110 bash repeat.sh "$P" /tmp/new-falls
D_SEASON=summer PICK=streamside FRAMES=310-484-2 REVERSE=85 bash repeat.sh "$P" /tmp/new-bank
D_SEASON=summer PICK=streamside WIDTH=704 FRAMES=399-459-5 SCOUT=step bash repeat.sh "$P" /tmp/new-steps
D_SEASON=summer PICK=streamside WIDTH=1280 FRAMES=200,399 bash repeat.sh "$P" /tmp/still-bank
D_SEASON=summer PICK=falls WIDTH=1280 FRAMES=0,60 bash repeat.sh "$P" /tmp/still-falls
D_SEASON=autumn PICK=shelf WIDTH=1280 FRAMES=240 bash repeat.sh "$P" /tmp/still-shelf
python3 -B check.py
```

마지막 명령은 동봉한 촬영 기록을 검사한다. 새 기록을 검사하려면 각 명령의 표준 출력과 오류를 `results`와 같은 파일명으로 저장하고 그 폴더를 `check.py`의 첫 인자로 지정한다.

## 역회전의 기준

`control.gd`는 아트가 없는 원맵 사본에서 세 영상의 마우스 입력과 대기 틱을 그대로 실행하고 화면 출력 없이 게임 카메라의 변환을 기록한다. 같은 방향으로 움직인 원맵과 아트 사본끼리 눈 위치와 카메라 회전을 비교한다. 또한 정방향은 이전 궤적과도 비교한다. 허용 오차는 위치 1mm, 각도 0.001°다.

역방향을 단순히 정방향 영상의 프레임 역순과 겹치면 냇가에 약 20cm 차이가 난다. 게임 카메라가 지나온 방향에 따라 `_reach`와 `_slide`를 보간한다. 이 차이는 그대로 출력해 둔다. 같은 방향의 원맵 입력 재생을 역방향 기준으로 삼는다.
