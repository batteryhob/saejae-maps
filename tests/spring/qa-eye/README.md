# 플레이어 시야와 정북 상공도 검수

저장소 루트에서 Python 3.10 이상, Godot 4.7.2, Linux X11 환경으로 실행한다. 화면 없이 입력과 경로만 점검할 때는 `--dry-run`을 쓴다.

```sh
tool=tests/spring/qa-eye/capture.py
out=$(mktemp -d)
python3 -B "$tool" --stage 2 --maps d e f --dry-run
python3 -B "$tool" --stage 2 --out "$out/entry" --sight
python3 -B "$tool" --stage 1 --maps a --out "$out/control" \
  --cases tests/viewpoints/vistas.json --before docs/evidence/vistas.json
```

개발 저장소에서 [공용 광선 검사](../../viewpoints/sweep.gd)와 [조망 촬영](../../viewpoints/vista.gd)을 가져와 [맵 선택을 처리하는 코드](views.gd)와 함께 실행한다. 다른 게임 사본은 `--source`로 지정한다.

화면이 없으면 촬영 명령 앞에 `xvfb-run -a -s "-screen 0 1920x1920x24"`를 붙인다. 같은 디스플레이에서 `qa-travel`과 촬영 잠금을 공유한다. 필요하면 두 도구에 같은 `SAEJAE_QA_DISPLAY_LOCK` 파일 경로를 지정한다. 직접 같은 잠금을 한 번 더 걸지 않는다.

- `--source`를 생략하면 상위 프로젝트를 찾는다. `--out`은 프로젝트 밖의 새 폴더다. 생략하면 임시 폴더를 만들고 위치를 출력한다. 게임 사본, 캐시와 플레이어 프로필은 종료 시 정리한다.
- `entry-d/000-map/`의 1280×720 사진은 직접 진입 후 235틱 대기와 32틱 전진 시점의 실제 카메라다. `--plan`에 [이동 계획](../qa-travel/README.md)을 주면 `shot` 또는 `sample` 단계 끝을 찍는다. `--ticks`에 추가 틱을 나열하고 `--tick-run`으로 대상 구간을 0부터 지정한다. `live.json`에 입력 틱, 위치, 활성 카메라를 기록한다.
- `north-d/d-north.png`는 HUD와 거리 안개를 숨긴 1440×1440 직교 투영이다. 위쪽은 −Z다. `--sight`의 별도 관찰자 광선 결과는 실제 플레이어 화면과 구분한다.
- `--trace`에 실제 주행의 `frames.jsonl`들을 주면 도달 좌표에서 정지 조망 후보를 추린다. `--cases`에 출력된 `cases.json`을 주면 같은 위치와 방향을 재현한다. 포털 자동 전환을 막고 72프레임 안정시킨 화면이다. `--before`는 기존 `vistas.json`의 카메라와 32×18 충돌 격자를 대조한다. 실제 가림과 구도는 원본 화면으로 검사한다. `--no-entry --no-north`로 기본 촬영을 생략할 수 있다.

## 꼬리 노출

여우를 조사하기 전 틱만 골라 `SAEJAE_TAIL_PIXELS=1` 환경변수와 `--plan`, `--ticks`를 함께 준다. 같은 틱의 원본 화면 뒤 꼬리만 숨겼다가 다시 복원하여 두 번 더 그린다. `engine.log`의 `TAIL_DIFF`는 원래 그림과 다른 픽셀 수와 외접 사각형이다. 그림자가 포함될 수 있고, 복원 시 차이가 0이 아니면 검사를 중단한다. 실제 눈으로 식별되는지는 원본에서 따로 판단한다.

## 지형과 동선 대조

`--tilt`를 추가하면 정북 사진과 같은 엔진에서 남쪽과 남서쪽의 사선 사진을 함께 기록한다. 각 사진은 외부 직교 관측으로 촬영하며 지도 UI와 원거리 안개를 끈다. 플레이어 카메라는 바꾸지 않는다. `*-ortho.json`에 구도와 지도 평면에 그릴 수 있는 경로의 중심선, 마당, 절벽 기준선, 다리, 지물 좌표가 함께 들어 있다. 이 설계선은 실제 입력 궤적과 구별한다.

정북 기준의 설계도는 같은 사진 폴더의 수치 파일로 만든다. 좌표와 격자, 지물은 이 파일의 값을 쓰며 보행 가능 영역을 추측하지 않는다. 다음 명령은 첫 맵 재현 예다.

```sh
python3 -B tests/spring/qa-eye/capture.py --stage 2 --maps d --no-entry --tilt --out "$out/atlas"
python3 -B tests/spring/qa-eye/atlas.py "$out/atlas/north-d/d-ortho.json" 너럭여울 "$out/d-network.svg"
```
