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
3. 그림만 어긋나면 `art/shared/hydro/`의 `Course.lay`에서 수면을 따라가고 [Drop.hang](../../../../art/shared/hydro/drop.gd)에서 낙차 윗입술과 소의 연결을 본다. 폭은 `falls().width`를 쓴다. `wet`은 등반 제한이다. `summer_channel.gdshader`, `summer_fall.gdshader`, `summer_deep.gdshader`와 `sansu_water.gdshaderinc`에서 흐름, 흰 물과 고인 물, 잠수 경계를 함께 확인한다.
4. [fall_wash.gd](../../../../art/shared/season/fall_wash.gd)의 `apply_to`는 벽 재질 복제 전에 호출한다. 12마디를 따라 젖은 자리에서 바깥 바위로 먹이 풀려야 한다. `BLEED`의 기준 거리는 `1.7 × √낙차 + 2.0` m다. G~I는 `Vapour.rise`가 실제 착수점에서 물안개를 띄우며 다른 공통 맵은 `_impact`를 쓴다. [계절 영상](seasons.md)의 `mist`와 보행에서 발판·단서 가림을 확인한다.

## Gotchas

- `POOLS`와 `FALLS`는 각 4개 한도다. 새 맵에서 넘으면 그물 코드와 셰이더 배열을 함께 확장하고 마지막 낙차까지 찍는다. 초과 오류가 있는 결과는 반려한다.
- D는 `field.gd`의 `d_water.gd.install`과 `settle_mist`를 따라간다. `Water.tscn`을 따로 두지 않는다. K의 `k_w5`는 마른 폭포다. 의도한 마른 자리에 물을 추가하지 않는다. 물가에 나무를 덧심을 때는 [기존 조망 보존 절차](../../../../tools/woodland/placement/infill/README.md)로 폭포가 가려지지 않는지 확인한다.
