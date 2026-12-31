# 계류·폭포·물안개와 젖은 바위

## Sub-features

- [수계 API](../../../../docs/hydro/api.md)와 [공통 물 그림](../../../../art/shared/hydro/summer.gd)의 역할을 구분한다. `grove.gd`의 `RIVERS`는 A·F·G·H·I·J, 그중 양안의 풀과 젖은 흙을 맞추는 `BANKS`는 G·H·I·J다. D는 [별도 물 그림](../../../../art/shared/hydro/d_water.gd)을 쓴다.
- 수면 높이·하상·낙차·물길 판정은 지형 자료에서 읽는다. 수면 그물, 포말, 벽에 밴 먹, 수중 화면과 움직이는 물안개는 아트에서 책임진다.

## How to get to it (user POV)

D의 폭포 아래에서 올려다보고 서쪽 지류 합류부를 지난다. G~I에서는 물 위쪽에서 아래를 보고 여울에서 양안을 따라 걸은 뒤 폭포 옆으로 돌아선다. 수면 바로 위와 잠긴 시점, 낙수점과 하류가 함께 보이는 각도에서 선이 끊기거나 풀이 잠기는 곳을 찾는다. 다리와 맞닿는 A·F도 양쪽 들목에서 본다.

## Driving it with Godot

1. 먼저 D와 H의 점 조회와 단면을 대조한다. 공통 경로를 바꾸면 나머지 물길에도 같은 검사를 적용하고 결과의 맵·물길 개수가 원자료와 일치하는지 본다.

```bash
python3 "$qa" drive "$run" tests/hydro/continuity.gd '{output}/d.json' d
python3 "$qa" drive "$run" tests/hydro/continuity.gd '{output}/h.json' h
```

2. `maps/<맵>_water.gd`와 `src/geo/water.gd`의 `sections`, `falls`, `at`을 읽는다. [연속성 검사](../../../../tests/hydro/continuity.gd)의 `passed_lines`와 `raw_required`일 때 `passed_raw_joins`를 확인한다. 하상 단절·역류·맞지 않는 수위는 물길 ID, 단면, 좌표와 함께 [지형 담당](../../saejae-terrain/SKILL.md)에게 넘긴다.
3. 그림만 어긋나면 `art/shared/hydro/`의 `Course.lay`에서 수면을 따라가고 [Drop.hang](../../../../art/shared/hydro/drop.gd)에서 낙차 윗입술과 소의 연결을 본다. 폭은 `water.falls()` 각 행의 `width`를 쓴다. `fall.line` 각 점의 `wet`은 등반 제한 범위이고 `water.at(x,z)`의 `wet`은 그 위치의 침수 여부다. `summer_channel.gdshader`, `summer_fall.gdshader`, `summer_deep.gdshader`와 `sansu_water.gdshaderinc`에서 흐름, 흰 물과 고인 물, 잠수 경계를 함께 확인한다.
4. 공통 경로의 [fall_wash.gd](../../../../art/shared/season/fall_wash.gd)는 벽 재질 복제 전에 `apply_to`를 호출한다. 12마디를 따라 젖은 자리에서 바깥 바위로 먹이 풀려야 한다. `BLEED`의 기준 거리는 `1.7 × √낙차 + 2.0` m다. G~I는 `Vapour.rise`가 실제 착수점에서 물안개를 띄우며 다른 공통 맵은 `_impact`를 쓴다. [계절 영상](seasons.md)의 `mist`와 보행에서 발판·단서 가림을 확인한다.
5. [실제 수면 검사](../../../../tools/woodland/audit/nine.gd)의 `check_water`를 `maps=adfghij`로 실행한다. A·F·G·H·I·J의 `SummerWater`는 수로·낙차 ID를 확인한다. `check_spillways`는 강과 폭포로 향하는 수면이 끝줄 전체를 공유하는지, 포말의 양이 경계에서 줄지 않는지, 물이 꺾이는 선에서 위치와 가로 UV가 맞고 하단이 소에 닿는지 검사한다. 새 공통 맵은 `grove.gd`와 `nine.gd`의 `RIVERS`에 모두 등록한다.
6. D의 `Yeoul`은 `check_yeoul`로 검사한다. 수면 삼각형의 접힘과 퇴화, 중심선 시작점 수(상류·물벼랑 아래·서쪽 지류), 흐름 방향 UV의 간격, 물벼랑 위 15개 점의 위치와 가로 UV, 보조 물줄기의 돌출을 확인한다. 남쪽 턱은 한 줄기로 이어져야 한다.
7. 물색과 움직임은 실제 카메라로 대조한다. D 물벼랑 위에서 하류를 보고 돌아선 뒤 측면과 아래 소에서도 찍는다. G 안개폭포 위는 XZ (26.3, -138), 좌우 172°, 상하 -30°, I 큰낙수 위는 XZ (10, -76), 좌우 -157°, 상하 -29°에서 시작한다. 물결이 턱 앞에서 가로로 끊기는지, 물보라가 바위 위로 뜨는지 살핀다.

## Gotchas

- `POOLS`와 `FALLS`는 각 4개 한도다. 새 맵에서 넘으면 그물 코드와 셰이더 배열을 함께 확장하고 마지막 낙차까지 찍는다. 초과 오류가 있는 결과는 반려한다.
- D의 `install`은 [구워 둔 수면](../../../../art/shared/hydro/d_water.res)을 읽는다. [D의 수계 원본](../../../../maps/d_water.gd)이나 [수면 생성 코드](../../../../art/shared/hydro/d_water.gd), [물가 곡선](../../../../art/d/fall/bank.gd)의 `channel`을 바꾸면 `bake(water, path)`로 새 경로에 후보를 만들고 수로 6구간, 낙차 2개, 소 2곳과 `channel, fall, spray, pearls` 면을 대조한다. 후보를 적용한 별도 사본에서 같은 구도로 다시 찍는다. 지형 단면이 맞아도 이전 수면이 남을 수 있다.
- K의 `k_w5`는 마른 폭포다. 물가에 나무를 덧심을 때는 [기존 조망 보존 절차](../../../../tools/woodland/placement/infill/README.md)로 폭포가 가려지지 않는지 확인한다.
