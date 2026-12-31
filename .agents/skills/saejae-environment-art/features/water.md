# 계류·폭포·물안개와 젖은 바위

## Sub-features

- [수계 API](../../../../docs/hydro/api.md)와 [공통 물 그림](../../../../art/shared/hydro/summer.gd)의 역할을 구분한다. `grove.gd`의 `RIVERS`는 A·F·G·H·I·J, 그중 양안의 풀과 젖은 흙을 맞추는 `BANKS`는 G·H·I·J다. D는 [별도 물 그림](../../../../art/shared/hydro/d_water.gd)을 쓴다.
- 물낯의 잔물결은 `sansu_water.gdshaderinc::ss_ruffle`이다. [바람머리](movement.md)가 지나는 동안만 일고 급류와 고인 소에서는 준다. 물살의 붓과 물빛은 건드리지 않는다.
- 수면 높이·하상·낙차·물길 판정은 지형 자료에서 읽는다. 수면 그물, 포말, 벽에 밴 먹, 수중 화면과 움직이는 물안개는 아트에서 책임진다.
- D와 나머지 물길은 [계류 채색](../../../../art/shared/hydro/current.gdshaderinc)의 `stream_ink`를 공유한다. [물감과 붓](../../../../art/shared/hydro/sansu_water.gdshaderinc)의 `ss_water`로 얕은 물, 여울, 깊은 소의 세 색을 잇고 `ss_galpil`로 흐름을 따라 끊기는 은빛 획을 얹는다. `ss_submerged`는 잠겼을 때 같은 색을 쓴다. 눈 녹은 물·새벽·장마·노을은 이 바탕에 계절 채색을 더한다.
- 수면과 강둑에 돌 모양과 돌 그림자를 그리지 않는다. 돌은 실제 입체물로, 젖은 흙은 넓은 농담으로 읽혀야 한다. 흐르는 물과 흰 물결이 수심과 흐름, 낙수, 걸음에 반응하는지 본다.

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
4. 공통 경로의 [fall_wash.gd](../../../../art/shared/season/fall_wash.gd)는 벽 재질 복제 전에 `apply_to`를 호출한다. 12마디를 따라 젖은 자리에서 바깥 바위로 먹이 풀려야 한다. `BLEED`의 기준 거리는 `1.7 × √낙차 + 2.0` m다. 진한 먹(`deep_`)은 물가에 군데군데만 고이고 중간 먹과 옅은 먹을 거쳐 돌빛으로 돌아간다. 장마의 `mon_ground`는 이미 먹이 앉은 바위(`inked_`)를 다시 적시지 않는다. 물 양쪽이 한 색으로 어두우면 이 둘을 본다. G~I는 `Vapour.rise`가 실제 착수점에서 물안개를 띄우며 다른 공통 맵은 `_impact`를 쓴다. [계절 영상](seasons.md)의 `mist`와 보행에서 발판·단서 가림을 확인한다.
5. [실제 수면 검사](../../../../tools/woodland/audit/nine.gd)의 `check_water`를 `maps=adfghij`로 실행한다. A·F·G·H·I·J의 `SummerWater`는 수로·낙차 ID를 확인한다. `check_spillways`는 강과 폭포로 향하는 수면이 끝줄 전체를 공유하는지, 포말의 양이 경계에서 줄지 않는지, 물이 꺾이는 선에서 위치와 가로 UV가 맞고 하단이 소에 닿는지 검사한다. `check_landings`는 실제 낙수 그물에서 각 가닥이 소의 수위를 통과하는 지점을 구하고 수면 재질의 포말 안에 드는지 본다. 새 공통 맵은 `grove.gd`와 `nine.gd`의 `RIVERS`에 모두 등록한다.
6. D의 `Yeoul`은 `check_yeoul`로 검사한다. 수면 삼각형의 접힘과 퇴화, 중심선 시작점 수(상류·물벼랑 아래·서쪽 지류), 흐름 방향 UV의 간격, 물벼랑 위 15개 점의 위치와 가로 UV, 보조 물줄기의 돌출을 확인한다. 첫 90cm에서 절벽 쪽으로 되감기거나 마루 양 끝에서 8cm 넘게 벗어난 꼭짓점도 찾는다. 남쪽 턱은 한 줄기로 이어져야 한다.
7. [D·G·I 촬영표](../../saejae-integration-qa/features/camera.md)에서 물색과 움직임을 대조한다. D 물벼랑 위에서 하류와 상류를 보고, `d-side`에서 주 물줄기가 둥글게 넘어간 뒤에 가는 물줄기가 갈라지는지 본다. 옆으로 이동해 보조 물줄기가 공중에서 시작하거나 넓은 띠처럼 휘지 않는지 확인한다. G 안개폭포와 I 큰낙수는 강 끝의 포말이 낙차 직전에 가로로 사라지는지 확인한다. 세 곳 모두 아래 소에서 물보라와 수면이 닿는지 본다.
8. 물길은 이어지는데 색이 튀면 [공통 수면 속성](../../../../art/shared/hydro/film.gd)의 `CUSTOM0.y`를 강 끝과 다음 줄에서 대조한다. 안개폭포와 큰낙수에서는 각각 약 0.90과 1.00이 경계에서 0으로 초기화된 적이 있다. 상류 값을 이어받아야 하며 다른 폭포에 이 숫자를 고정하지 않는다. D에서는 [개울과 낙수가 공유하는 붓결](../../../../art/d/fall/runnel.gdshaderinc)과 `_apron`의 끝줄을 확인한다. 서쪽 지류 합류부는 [위치별 실제 수위](../../../../docs/hydro/api.md)로 대조한다.
9. 떨어진 물이 소 위에서 일자로 잘리면 [낙수 그물](../../../../art/shared/hydro/drop.gd)의 `_landing`부터 확인한다. 낙차 설계점과 바위를 타고 돌아 나온 물은 어긋날 수 있다. `feet`에는 물줄기들이 소의 수위를 지나는 구간의 중심과 반폭, `jets.w`에는 앞뒤 반경을 보낸다. 소에 닿기 전에 물이 끊기는지와 포말이 강둑까지 번지는지는 측면으로 돌아서 판정한다.
10. G·H·I에서 비가 올 때만 경계가 드러나면 [장마 채색](../../../../art/shared/season/monsoon/light.gdshaderinc)의 `mon_river`와 `mon_fall`을 비교한다. `contact`가 1인 지점에서는 두 면에 같은 흰빛과 안개가 남고 빗방울 고리가 물줄기를 가로지르지 않아야 한다. 상단과 하단의 젖은 바위, 물안개, 플레이어 가림은 따로 본다.
11. 같은 구도로 멈춰 본 뒤 걷고 회전한다. D 서쪽 합류부와 I 두 지류, G 하류에서 돌처럼 보이는 둥근 점, 수면에 붙은 그림자, 합류선을 따라 끊기는 색을 찾는다. 가까운 여울에서는 발을 멈춘 뒤 물결이 사라지는지, 깊은 소에서는 수면을 가로지르는 시점으로 위아래 물색과 포말의 위치를 본다. K 마른 폭포와 M의 언 개울, M~O 빙벽은 흐르는 물과 따로 본다.
12. [하류 어귀](../../saejae-integration-qa/references/outlets.json)에서는 물길을 트고 추락 방지는 분리한다. D·F·G·I·J는 [너럭여울 장면](../../../../maps/d.tscn)처럼 낙차 직전에 그림이 없는 `OutletBoundary`를 둔다. 두 기슭 사이에 머리 위를 가리는 바위나 발밑에 붙지 않는 밑면을 만들지 않는다. 양쪽에서 물줄기와 그늘을 보고, [보행 검사](../../../../tools/woodland/audit/nine.gd)의 `check_outlet`으로 이동 경계와 카메라의 통과를 따로 확인한다.
13. F·G·H·I·J에서 벽을 타지 않는 낙차는 `_over_ground`와 `_neck`이 같은 윗물 높이를 지켜야 한다. 움푹 파인 곳을 들어 올릴 때 높은 기슭까지 수면이 타고 오르지 않게 한다. 암반을 손보면 [너럭여울 수심별 단면](../../../../tests/outlet/mouth.py), [달리기·점프](../../../../tests/river/leap.gd), [물안개골 우회](../../../../tests/summer/recovery/g/outlet/cross.gd)까지 확인한다. 출발점이 바위 내부에 잡힌 경우와 실제 보행으로 통과한 경우를 구분한다.

## Gotchas

- `POOLS`와 `FALLS`는 각 4개 한도다. 새 맵에서 넘으면 그물 코드와 셰이더 배열을 함께 확장하고 마지막 낙차까지 찍는다. 초과 오류가 있는 결과는 반려한다.
- D의 `install`은 [구워 둔 수면](../../../../art/shared/hydro/d_water.res)을 읽는다. [D의 수계 원본](../../../../maps/d_water.gd)이나 [수면 생성 코드](../../../../art/shared/hydro/d_water.gd), [물가 곡선](../../../../art/d/fall/bank.gd)의 `channel`을 바꾸면 `bake(water, path)`로 새 경로에 후보를 만들고 수로 6구간, 낙차 2개, 소 2곳과 `channel, fall, spray, pearls` 면을 대조한다. 후보를 적용한 별도 사본에서 같은 구도로 다시 찍는다. 지형 단면이 맞아도 이전 수면이 남을 수 있다.
- K의 `k_w5`는 마른 폭포다. 물가에 나무를 덧심을 때는 [기존 조망 보존 절차](../../../../tools/woodland/placement/infill/README.md)로 폭포가 가려지지 않는지 확인한다.
