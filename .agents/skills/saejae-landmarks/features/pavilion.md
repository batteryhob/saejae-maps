# 전망을 살리는 정자와 공용 처마

## Sub-features

- [현 설치표](../../../../jeongja/sites.json)는 B·D·E·G·H·I·J·L·M 9곳이다. [미설치 대조군](../../../../jeongja/README.md) 중 A·C·N·O는 조망과 길 여유가 부족하다. F·K는 관문과 다리 등 다른 지물이 있어 전망 자리를 비워 둔다.
- `pose` 순서는 월드 `x, y, z`, Y축 회전각(도), 균등 배율이다. 정자의 +Z가 계단이다. `eye, look, fov`는 검수용이다.
- [충돌](../../../../jeongja/body.gd)과 [외형 연결](../../../../jeongja/placement.gd)이 같은 자리를 읽고 [정자](../../../../jeongja/pavilion.gd)가 주춧돌·계단·계절색을 맞춘다. 마루는 휴식처로 진행 기록을 추가하지 않는다.

## How to get to it (user POV)

D 너럭여울에서 폭포 위 산길을 따라 걷는다. 올라가는 길에서 지붕이 먼저 보이고 계단으로 자연스럽게 이어지는지 본다. 마루에 올라 몸을 돌리고 먼 능선과 폭포를 찾은 다음 난간과 기둥을 따라 내려온다. G·H는 등반을 마치는 순간에도 앞으로 계속 입력한다. 캐릭터가 기둥 안에 서거나 카메라가 처마를 뚫으면 그 위치를 기록한다.

## Driving it with Godot

1. 새 위치는 [후보지 실측](../../../../docs/vistas15/panorama.md)을 보고 산길·등반 착지·걷는 마루 시점에서 비교한다. 채택하면 `sites.json`, [충돌 조각](../../../../pieces/d/annex.tscn)과 [외형 조각](../../../../art/d/annex.tscn), `NEEDED.pieces`, `jeongja/maps`, [시선 방향표](../../../../tests/vistas15/headings.json)와 [출발점](../../../../tests/vistas15/deck_walk.gd)을 함께 맞춘다. 기존 정자를 옮길 때 위치는 `pose` 한 곳에서 바꾼다.
2. [지형 맞춤](../../../../jeongja/jeongja_fit.gd)의 기초와 `OUTLINED` 부재를 확인한다. `pavilion.gd`의 `_cap`은 정자 자체를 제외하고 벼랑 위 충돌면을 잰다. `_on_ledge`가 주초 6곳과 계단 3곳에서 받침 높이 차 −0.60~+0.26 m를 벗어나거나 땅을 찾지 못하면 위치를 옮긴다. `fit_ledge`를 끄거나 계곡 바닥의 `ground.height()`만 써서 통과시키지 않는다. [풀 비우기](../../../../jeongja/clearing.gd)는 마루 밑과 계단 앞의 낮은 식생에 한정한다. 장마 맵에는 [처마](../../../../jeongja/eaves.gd) 안팎의 비 경계를 본다.
3. D와 A를 먼저 대조하고 공용 변경이면 전맵으로 확장한다. `eaves.py`는 NumPy가 필요하며 정자·관문·성황당 세 지붕을 함께 읽는다.

```bash
python3 "$qa" drive "$run" jeongja/test_placement.gd d a
python3 "$qa" drive "$run" tests/vistas15/deck_walk.gd "$run/work/project/tests/vistas15/headings.json" '{output}/deck' bdgh
python3 "$qa" drive "$run" tests/vistas15/landings.gd
python3 "$qa" drive "$run" tests/vistas15/leave_d.gd
python3 -B tests/vistas15/eaves.py --negative
python3 "$qa" drive "$run" jeongja/test_placement.gd
python3 "$qa" capture "$run" tests/vistas15/sites.json dgh
python3 "$qa" capture "$run" tests/vistas15/summits.json jkm
```

## Gotchas

- `deck_walk.gd`의 `bdgh`는 일부 접근로만 돈다. `reached=4`, `wall=0`, `air=0`, `ok=true`를 확인한다. `drive`는 헤드리스라 난간으로 1.39 m 더 가는 분기와 촬영은 실행하지 않는다. [전맵 보행과 시야 대조](../../../../docs/vistas15/verify.md) 6절에서 15맵에 `docs/seasons/checks`를 네 번째 인수로 주고 [check_walk.py](../../../../tests/vistas15/check_walk.py)로 349쌍을 확인한다. `inspect`에 나온 건물은 게임 화면에서 다시 본다.
- 현 설치표에서는 `installed=true` 9곳과 `false` 6곳, 모두 `failures=0`이어야 한다. `landings.gd`는 G·H의 등반 종료 위치에서 출발해 길까지 달린다. `arrived=true`, `wall=0`, `air=0`을 확인하고 등반 자체는 별도로 플레이한다. `eaves.py`의 0°·−15°에서 `blocked=0`이어도 먹선은 실제 화면에서 다시 본다.
- [처마 검사](../../../../tests/vistas15/eaves.py)의 실패는 서까래 끝, 기와·목재 경계, 재질 바인딩부터 추적한다. 같은 거리에서 정면과 아래쪽 사선으로 세 지붕의 기와 밑을 비교한다. 기와색이 목재에 쐐기처럼 파고들거나 서까래 끝이 떨어져 보이면 가공 단계로 돌아간다.
- `jeongja/maps/d.tscn`의 I·B는 먹선과 붓칠 비교용이다. 공중 카메라 연출로 실제 마루 전망을 판정하지 않는다. [원지형 측정기](../../../../tests/vistas15/panorama.gd)는 정자가 들어간 작업 사본에서는 실행을 거부한다.
- D의 [강둑 처리](../../../../jeongja/bank_d.gd)는 별도 경로다. [빠른 이탈 검사](../../../../tests/vistas15/leave_d.gd)에서 분리한 정자에 `detached=true children=0`, 0·1·4틱 이탈 각각에 `freed=true`가 있어야 한다. 4틱에는 `planted`가 양수여야 하며 세 번 모두 [D의 공용 재질](../../../../art/d/field.gd) 원본이 그대로여야 한다. 식생 수를 고정해 새 배치의 합격선으로 쓰지 않는다.
