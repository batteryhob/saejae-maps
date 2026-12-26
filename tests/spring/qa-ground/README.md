# 봄 맵 이동·교체 일괄 검사

저장소 루트에서 Python 3.10 이상과 Godot 4.7.2로 실행한다. Python 표준 라이브러리만 사용한다.

```sh
python3 -B tests/spring/qa-ground/run.py
```

d·e·f의 같은 소스 사본을 순서대로 검사한다. 출력은 별도 임시 폴더에 보존한다. `--out`으로 프로젝트 밖에 만들 새 폴더를 정할 수 있다. `--fields e`, `--part ground`, `--part art`, `--godot`, `--source`도 지원한다. 교체 검사는 실제 아트를 입히기 전 사본이 필요하다.

- `runs.json`에 맵별 종료값이 남는다. 0이 아니면 해당 로그와 결과를 확인한다. `*-coverage.json`은 누락, 접지 이탈, 밟은 바닥 ID, 정상 도달 경로를 대조한다. `*-art/summary.json`은 [교체와 카메라 검사](../qa-art/README.md) 결과다.
- 돌을 든 실제 모터로 직진·방향 보정, 길 왕복, 마당 두 축 왕복, 연결부·물건 접근, 최대 경사 구간 다섯 폭, 벽 진입과 정상행 각 갈래를 확인한다. 지면과 벽머리 검사는 기존 `tests/terrain_spec.gd`와 `tests/cap_spec.gd`를 사용한다.
- 시작할 때만 시험 구간으로 이동한다. 자동 전환을 끄고 다리는 열어 둔다. 장애물이 있는 직선, 자동 등반 조작 실패는 로그의 실제 좌표에서 재검증한다. 모든 지점 자유 이동, 세 맵 연속 진행, 전투·픽셀 판독은 별도 검사다.

개별 구간 재현 예시

```sh
python3 -B tests/spring/qa-ground/tool.py --field e --carry --only e_f9 slope
python3 -B tests/spring/qa-ground/tool.py --field e --carry --all-ways --debugtop tops
```

F의 바위 턱길 `f_f8`은 최대 경사 구간과 별개로 중앙과 좌우 0.5 m, 1 m에서 왕복한다. 다리와 물길이 겹치는 자리에서는 발밑 충돌체로 다리 통과를 확인한다. 마른 골 `f_f11 → f_f1`의 끝은 일방향 낙차다. 하행은 5 m 이상 낮은 바닥에 착지 후 안정적으로 서야 한다. 역방향은 달리기와 반복 점프로 턱에 접근하면서도 끝내 올라서지 못해야 한다. 의도한 체공 기록은 `directional_checks`에 구분한다.

F의 물길 `f_f9`에서는 바위 `f_rock3`가 중앙을 가린다. 왕복 모두 중앙선 정지와 충돌체 ID를 확인한 후 돌 2 운반에서 기록한 북쪽 세 지점(z = −362 m)을 따라 전 구간을 왕복한다. 중앙선의 정지 좌표와 대조 결과는 `direct_obstacle_checks`에 남긴다. 등반 중 높이차 7 m 미만, 횡이동 14 m 이상인 턱은 수평 입력을 먼저 넣은 뒤 올라선다.
