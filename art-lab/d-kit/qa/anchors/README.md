# 낙수 안팎 시야 검수

D 검사용 사본에서 Godot 플레이어 카메라와 HUD를 유지한 채 특정 위치와 입력만 지정한다. 시작 위치는 행마다 다시 둔다. 이후 입력으로 이어지는 경로 검사는 옆 `path/` 폴더를 쓴다.

- `beads.json`은 샘 가운데 세 방향, 물턱·상류, 폭포 뒤와 소 중심, 전면·원경을 담는다. `icicles.json`은 p8·p10 발판에서 올려다보는 겨울 시점과 샘을 담는다.
- `inspect.json`은 p8·p9·p10 발판을 놓고 카메라를 틀거나 각 발판에서 전진을 62틱 입력해 벽에 매달렸는지 검사한다. `state`가 climb이고 `contacts`가 4인지 로그로 확인한다.
- `near.json`과 `frost.json`은 카메라가 폭포를 관통하는 낮은 각도와 겨울 물가를 추가로 살펴보는 후보 좌표다.
- 각 행은 파일 ID, X 또는 기준점 ID, Z, yaw 도, 상하 입력 틱 수, 전진 틱 수, 상하 입력 세기, 선택적 Y 순이다. 음수는 아래를 본다. 행마다 정해진 위치에 캐릭터를 놓으므로 촬영 위치가 걸어서 도달 가능한지는 별도 검사 대상이다.

Godot 4.7.2, GL Compatibility, Linux X11 환경에서 가져오기를 끝낸 사본으로 실행한다. `DEMO`에 게임 프로젝트의 절대 경로를 지정한다.

```bash
D_STYLE=light D_SEASON=summer SAMPLES="$PWD/beads.json" WIDTH=960 bash repeat.sh "$DEMO" "$PWD/summer" > summer.log 2>&1
D_STYLE=light D_SEASON=winter SAMPLES="$PWD/icicles.json" WIDTH=960 bash repeat.sh "$DEMO" "$PWD/winter" > winter.log 2>&1
```

## 좌표를 고정한 가림 비교

`pairs/shots.csv`는 수정 전후 게임 로그의 캐릭터 위치, 카메라 위치와 회전각, 바닥 접촉과 상태를 대조한다. `summer.jpg`는 물보라 안에서 카메라 시야를 보정하기 전후다. `winter.jpg`는 능선 웅덩이의 수면을 별도 메시로 나누기 전후다. 같은 원본 맵과 카메라에서 촬영했고 일부 물보라와 식생 움직임의 시점은 다를 수 있다. 장면의 사용자 인터페이스와 캐릭터는 게임 사본의 실제 표시를 유지했다.
