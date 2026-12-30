# 기도굴과 소원성취돌

적용 범위는 A~I다. 작은 성황당은 돌을 줍는 곳이고, 돌을 쌓는 서낭돌은 기도굴 앞에 있다. 관문 앞 석등은 F와 I에 두 기씩 있다. 조령관과 4~5스테이지에는 이 외형을 붙이지 않았다.

## 지도와 충돌

- A~I는 같은 [기도굴 장면](cave.tscn)과 `cave.glb`를 사용한다. 입구 원형과 실내는 공유하고, 산비탈과 맞물리는 외부 암반과 앞마당만 맵에 맞춘다.
- 지도의 `*_cave` 위치와 각도가 기준이다. `pieces/<맵>/<맵>_cave.tscn`은 해당 지도의 데이터로 원래 굴 판정을 만들고, [bank.gd](bank.gd)에서 뒤와 양옆을 잇는 암반을 추가한다. 추가한 암반은 같은 삼각형을 표시와 충돌에 쓴다. 입구 조각의 잔돌과 균열에는 원래의 단순한 굴 판정을 유지한다.
- 굴 중심을 기준으로 입구는 −Z, 뒷산은 +Z다. 산과 만나는 가장자리에서는 실제 지면 높이와 법선을 따라 암반을 부드럽게 잇는다. 맵 고도가 바뀌면 `SITES`의 뒷산 X·Z, 좌우 폭과 `RIDGES`의 높이·좌우 경사를 다시 확인한다. 안쪽이 막히지 않는지, 서낭돌 옆이 열렸는지, 높은 곳에서 옆면과 뒷산 사이가 뜨지 않는지 확인한다.
- [skin.gd](skin.gd)는 실제 지면 위 1.5cm에 돌바닥을 놓고 가장자리의 붓결을 따라 본래 흙과 눈을 드러낸다. 기도 위치는 빈 외형 장면으로 두어 기본 표시물이 튀어나오지 않게 한다. A·D·G·H는 기도 판정이 야외라 그 자리까지 바닥이 길어진다. 나무 위치를 확정한 뒤 암반과 겹친 뿌리를 제외하고, 돌바닥 높이의 풀과 관목을 근경과 중경 양쪽에서 제거한다.
- [성황당](../seonghwang/shrines.gd)은 12개 원위치에 남고, 운반 중에는 사당이 따라오지 않는다. 지면에서 선반으로 돌려보낼 때는 두 상태 모두 `rest`라 별도로 외형도 갱신한다.
- [서낭돌](../seonghwang/plinth.gd)은 그 스테이지에서 쌓은 수를 0~4개로 보여준다. 사당과 [석등](../seokdeung/pair.gd)은 별도 보행 충돌을 만들지 않는다. 석등 창 안쪽은 비워 두며 별도 발광체를 넣지 않는다. 관문을 여는 조건과 기도·저장 위치는 기존 맵을 따른다.

## 재생성과 검사

이미 가공한 GLB가 저장소에 들어 있다. 아래 무채색 원본은 재가공할 때만 필요하다. 정자의 목재·기와·화강암 안료와 먹선 설정을 공유한다.

| Higgsfield 원본 | 작업 ID | 가공 후 삼각형 수 |
| --- | --- | ---: |
| cave.glb | `07fc455a-0322-416f-87e2-0873c48d57a7` | 46,000 |
| shrine.glb | `ed1551a8-9f15-4b1b-a906-cb04db096ef0` | 32,000 |
| lantern.glb | `874ba415-e570-475b-8eb6-e3bad5151eba` | 22,000 |

Python에 numpy, scipy, fast-simplification 0.2.0이 필요하다. 각 도구는 가공 전에 원본 해시를 확인한다.

```sh
python tools/grotto/build.py originals/cave.glb grotto/cave.glb
python tools/seonghwang/build.py originals/shrine.glb seonghwang/shrine.glb
python tools/seokdeung/build.py originals/lantern.glb seokdeung
```

저장소 루트에서 Godot 4.7.2로 실행한다. 두 번째 명령 끝에 `-- 1`을 붙이면 1스테이지만 확인할 수 있다.

```sh
godot --headless --import
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://seonghwang/test_journey.gd
```

검사는 각 맵의 암반 연결, 통로 높이, 공통 굴 원본, 기도 자리의 돌바닥과 접근 안내, 식생 필터, 돌 들기·내려놓기·복귀, 맵 사이 운반, 서낭돌 누적과 석등 배치 및 소등 상태를 확인한다. 물건 앞까지는 테스트가 플레이어를 이동시킨다. 기도 저장은 실행하지 않는다. 다리와 레버는 [별도로 검사한다](../hongye/README.md).
