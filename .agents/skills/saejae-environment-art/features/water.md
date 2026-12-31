# 계류·폭포·물안개와 젖은 바위

## Sub-features

- [수계 API](../../../../docs/hydro/api.md)와 [공통 물 그림](../../../../art/shared/hydro/summer.gd)의 역할을 구분한다. `grove.gd`의 `RIVERS`는 A·F·G·H·I·J, 그중 양안의 풀과 젖은 흙을 맞추는 `BANKS`는 G·H·I·J다. D는 [별도 물 그림](../../../../art/shared/hydro/d_water.gd)을 쓴다.
- 물낯의 잔물결은 `sansu_water.gdshaderinc::ss_ruffle`이다. [바람머리](movement.md)가 지나는 동안만 일고 급류와 흰 물, 걷는 사람의 발밑에서는 준다. 34 m부터 옅어져 80 m에서 사라지며 맵별 `FORCE`는 읽지 않는다. 물에 얹는 자리는 `stream_ink` 한 곳이고 물빛인 `SS_DEEP`(눈석임물은 `SS_DEEP_COLD`)과 `SS_FOAM`만 쓴다. 물살의 붓과 물빛은 건드리지 않는다.
- 수면 높이·하상·낙차·물길 판정은 지형 자료에서 읽는다. 수면 그물, 물가의 젖은 흙, 포말, 벽에 밴 먹, 수중 화면과 움직이는 물안개는 아트에서 책임진다.
- D와 나머지 물길은 [계류 채색](../../../../art/shared/hydro/current.gdshaderinc)의 `stream_ink`를 공유한다. [물감과 붓](../../../../art/shared/hydro/sansu_water.gdshaderinc)의 `ss_water`로 얕은 물, 여울, 깊은 소의 세 색을 잇고 `ss_galpil`로 흐름을 따라 끊기는 은빛 획을 얹는다. 여울은 `open`만큼 종이에 가깝게 비우고(D·F 1, J .55, 나머지 0) 깊고 느린 소에는 옥빛을 남긴다. `ss_submerged`는 잠겼을 때 같은 색을 쓴다. 눈 녹은 물·새벽·장마·노을은 이 바탕에 계절 채색을 더한다.
- 수면과 강둑에 돌 모양과 돌 그림자를 그리지 않는다. 돌은 실제 입체물로, 젖은 흙은 넓은 농담으로 읽혀야 한다. 흐르는 물과 흰 물결이 수심과 흐름, 낙수, 걸음에 반응하는지 본다.
- 물가는 그물의 변이 아니라 땅의 붓이 그린다. [shore.gd](../../../../art/shared/hydro/shore.gd)가 그려진 물에서 수면 높이와 물가까지의 거리를 1 m 칸에 적어 땅·벽·물길 재질에 건넨다. [shoal.gdshaderinc](../../../../art/shared/hydro/shoal.gdshaderinc)의 `sh_shore`는 마른 모래, 젖은 흙, 잠겼다 난 흙을 칠해 물 밑까지 잇고, 물의 가장자리는 `stream_ink`의 `cover`가 그 위에서 푼다. 지형과 수심, 충돌은 읽기만 한다.
- 낙수의 발치에는 [surf.gd](../../../../art/shared/hydro/surf.gd)가 흰 갈필 자국을 수면 가까이 앞뒤 세 줄로 놓는다. 낙수 가장자리로 갈수록 작아지며 물이 튈 자리에 여유가 없으면 좁히거나 뺀다. G~J에만 있고 A·D·F는 [물보라](../../../../art/d/fall/spray.gdshader)가 발치를 덮는다.

## How to get to it (user POV)

D의 폭포 아래에서 올려다보고 서쪽 지류 합류부를 지난다. G~I에서는 물 위쪽에서 아래를 보고 여울에서 양안을 따라 걸은 뒤 폭포 옆으로 돌아선다. 수면 바로 위와 잠긴 시점, 낙수점과 하류가 함께 보이는 각도에서 선이 끊기거나 풀이 잠기는 곳을 찾는다. 다리와 맞닿는 A·F도 양쪽 들목에서 본다. 물가는 발밑과 맞은편, 비스듬히 누운 먼 둑을 모두 본다.

## Driving it with Godot

1. 먼저 D와 H의 점 조회와 단면을 대조한다. 공통 경로를 바꾸면 나머지 물길에도 같은 검사를 적용하고 결과의 맵·물길 개수가 원자료와 일치하는지 본다.

```bash
python3 "$qa" drive "$run" tests/hydro/continuity.gd '{output}/d.json' d
python3 "$qa" drive "$run" tests/hydro/continuity.gd '{output}/h.json' h
```

2. `maps/<맵>_water.gd`와 `src/geo/water.gd`의 `sections`, `falls`, `at`을 읽는다. [연속성 검사](../../../../tests/hydro/continuity.gd)의 `passed_lines`와 `raw_required`일 때 `passed_raw_joins`를 확인한다. 하상 단절·역류·맞지 않는 수위는 물길 ID, 단면, 좌표와 함께 [지형 담당](../../saejae-terrain/SKILL.md)에게 넘긴다.
3. 그림만 어긋나면 `art/shared/hydro/`의 `Course.lay`에서 수면을 따라가고 [Drop.hang](../../../../art/shared/hydro/drop.gd)에서 낙차 윗입술과 소의 연결을 본다. 폭은 `water.falls()` 각 행의 `width`를 쓴다. `fall.line` 각 점의 `wet`은 등반 제한 범위이고 `water.at(x,z)`의 `wet`은 그 위치의 침수 여부다. `summer_channel.gdshader`, `summer_fall.gdshader`, `summer_deep.gdshader`와 `sansu_water.gdshaderinc`에서 흐름, 흰 물과 고인 물, 잠수 경계를 함께 확인한다.
4. 공통 경로의 [fall_wash.gd](../../../../art/shared/season/fall_wash.gd)는 벽 재질 복제 전에 `apply_to`를 호출한다. 12마디를 따라 젖은 자리에서 바깥 바위로 먹이 풀려야 한다. `BLEED`의 기준 거리는 `1.7 × √낙차 + 2.0` m다. 진한 먹(`deep_`)은 물가에 군데군데만 고이고 중간 먹과 옅은 먹을 거쳐 돌빛으로 돌아간다. `fw_near`는 한쪽 먹을 넓게, 맞은쪽을 좁게 풀고 큰 낙차의 발치에서는 `mist_`가 먹을 걷는다. 장마의 `mon_ground`는 이미 먹이 앉은 바위(`inked_`)를 다시 적시지 않는다. 물 양쪽이 한 색으로 어두우면 이 셋을 본다. G~I는 `Vapour.rise`가 실제 착수점에서 물안개를 띄워 바람(`SW_WAY`) 쪽으로 민다. A·F는 `_impact`의 물보라와 물방울을, J는 그중 물방울만 쓴다. [계절 영상](seasons.md)의 `mist`와 보행에서 발판·단서 가림을 확인한다.
5. [실제 수면 검사](../../../../tools/woodland/audit/nine.gd)의 `check_water`를 `maps=adfghij`로 실행한다. A·F·G·H·I·J의 `SummerWater`는 수로·낙차 ID를 확인한다. `check_spillways`는 강과 폭포로 향하는 수면이 끝줄 전체를 공유하는지, 포말의 양이 경계에서 줄지 않는지, 물이 꺾이는 선에서 위치와 가로 UV가 맞고 하단이 소에 닿는지 검사한다. `check_landings`는 실제 낙수 그물에서 각 가닥이 소의 수위를 통과하는 지점을 구하고 수면 재질의 포말 안에 드는지 본다. 새 공통 맵은 `grove.gd`와 `nine.gd`의 `RIVERS`에 모두 등록한다.
6. D의 `Yeoul`은 `check_yeoul`로 검사한다. 수면 삼각형의 접힘과 퇴화, 중심선 시작점 수(상류·물벼랑 아래·서쪽 지류), 흐름 방향 UV의 간격, 물벼랑 위 17개 점(`Course.BANDS + 1`)의 위치와 가로 UV, 보조 물줄기의 돌출을 확인한다. 첫 90cm에서 절벽 쪽으로 되감기거나 마루 양 끝에서 8cm 넘게 벗어난 꼭짓점도 찾는다. 남쪽 턱은 한 줄기로 이어져야 한다.
7. [D·G·I 촬영표](../../saejae-integration-qa/features/camera.md)에서 물색과 움직임을 대조한다. D 물벼랑 위에서 하류와 상류를 보고, `d-side`에서 주 물줄기가 둥글게 넘어간 뒤에 가는 물줄기가 갈라지는지 본다. 옆으로 이동해 보조 물줄기가 공중에서 시작하거나 넓은 띠처럼 휘지 않는지 확인한다. 물벼랑의 흰 면에 선 묽은 먹 골은 뒤의 바위에 붙박여 있고 떨어지는 물이 군데군데 끊는다. 골이 물과 함께 흘러내리면 반려한다. G 안개폭포와 I 큰낙수는 강 끝의 포말이 낙차 직전에 가로로 사라지는지 확인한다. 세 곳 모두 아래 소에서 물보라와 수면이 닿는지 본다.
8. 물길은 이어지는데 색이 튀면 [공통 수면 속성](../../../../art/shared/hydro/film.gd)의 `CUSTOM0.y`를 강 끝과 다음 줄에서 대조한다. 안개폭포와 큰낙수에서는 각각 약 0.90과 1.00이 경계에서 0으로 초기화된 적이 있다. 상류 값을 이어받아야 하며 다른 폭포에 이 숫자를 고정하지 않는다. 흰 가닥의 자리가 어긋나면 `ss_spill`에 넘기는 가로 거리를 본다. 입술에서는 두 그물이 같은 미터 값을, 발치에서는 물길이 때리는 줄에서 잰 `strike`를 쓴다. D에서는 [개울과 낙수가 공유하는 붓결](../../../../art/d/fall/runnel.gdshaderinc)과 `_apron`의 끝줄을 확인한다. 서쪽 지류 합류부는 [위치별 실제 수위](../../../../docs/hydro/api.md)로 대조한다.
9. 떨어진 물이 소 위에서 일자로 잘리면 [낙수 그물](../../../../art/shared/hydro/drop.gd)의 `_landing`부터 확인한다. 낙차 설계점과 바위를 타고 돌아 나온 물은 어긋날 수 있다. `feet`에는 물줄기들이 소의 수위를 지나는 구간의 중심과 반폭, `jets.w`에는 앞뒤 반경을 보낸다. 소에 퍼지는 활(`receiving_pool`)과 G~J의 포말(`Surf.heap`)도 이 줄에서 잰다. D는 그물 대신 측량한 발치와 폭을 구워 둔다. 수면이 깊이를 적으므로 [surf.gdshader](../../../../art/shared/hydro/surf.gdshader)는 포말의 깊이를 눈 쪽으로 당겨 수면 앞에 칠하고, 바위와 사람에 가리는지는 당기기 전의 깊이로 잰다. 소에 닿기 전에 물이 끊기는지와 포말이 강둑까지 번지는지는 측면으로 돌아서 판정한다.
10. G·H·I에서 비가 올 때만 경계가 드러나면 [장마 채색](../../../../art/shared/season/monsoon/light.gdshaderinc)의 `mon_river`와 `mon_fall`을 비교한다. `contact`가 1인 지점에서는 두 면에 같은 흰빛과 안개가 남고 빗방울 고리가 물줄기를 가로지르지 않아야 한다. 상단과 하단의 젖은 바위, 물안개, 플레이어 가림은 따로 본다.
11. 같은 구도로 멈춰 본 뒤 걷고 회전한다. D 서쪽 합류부와 I 두 지류, G 하류에서 돌처럼 보이는 둥근 점, 수면에 붙은 그림자, 합류선을 따라 끊기는 색을 찾는다. 가까운 여울에서는 발을 멈춘 뒤 물결이 사라지는지, 깊은 소에서는 수면을 가로지르는 시점으로 위아래 물색과 포말의 위치를 본다. K 마른 폭포와 M의 언 개울, M~O 빙벽은 흐르는 물과 따로 본다.
12. [하류 어귀](../../saejae-integration-qa/references/outlets.json)에서는 물길을 트고 추락 방지는 분리한다. D·F·G·I·J는 [너럭여울 장면](../../../../maps/d.tscn)처럼 낙차 직전에 그림이 없는 `OutletBoundary`를 둔다. 두 기슭 사이에 머리 위를 가리는 바위나 발밑에 붙지 않는 밑면을 만들지 않는다. 양쪽에서 물줄기와 그늘을 보고, [보행 검사](../../../../tools/woodland/audit/nine.gd)의 `check_outlet`으로 이동 경계와 카메라의 통과를 따로 확인한다.
13. F·G·H·I·J에서 벽을 타지 않는 낙차는 `_over_ground`와 `_neck`이 같은 윗물 높이를 지켜야 한다. 턱의 수면 `brink`는 하상에서 윗물 깊이의 62% 높이에 판판하게 두고, 각 줄의 폭은 `_wet`이 잰 물 찬 폭을 따라 천천히 바꾼다. 낙차가 9 m보다 낮으면 `summer_fall.gdshader`의 `low`가 물을 가닥으로 갈라 뒤의 비탈이 드러난다. 그 사이로 풀빛이 비치면 물을 메우거나 바위로 가리지 말고 땅의 채색에서 고친다. 움푹 파인 곳을 들어 올릴 때 높은 기슭까지 수면이 타고 오르지 않게 한다. 암반을 손보면 [너럭여울 수심별 단면](../../../../tests/outlet/mouth.py), [달리기·점프](../../../../tests/river/leap.gd), [물안개골 우회](../../../../tests/summer/recovery/g/outlet/cross.gd)까지 확인한다. 출발점이 바위 내부에 잡힌 경우와 실제 보행으로 통과한 경우를 구분한다.
14. 물가는 위 촬영표의 시점에 양안의 발밑을 더해 본다. 흙이 드러난 폭이 자리마다 달라 풀이 물에 바로 닿는 데와 세 걸음쯤 드러난 데가 섞여야 한다. 마른 모래, 젖은 흙, 잠겼다 난 흙은 마른 붓끝으로 갈리고 같은 흙빛이 물 밑으로 이어진다. 물가를 따라 이어진 흰 테나 먹선, 같은 폭의 띠, 곧은 변은 반려한다. 둔치의 너비는 `summer.gd`의 `room`(A .34, F .42, J .80, 나머지와 D 1), 여울의 맑기는 `open`에서 맞춘다. 물가 지도와 `surf`를 이름으로 확인하는 자동 검사는 없으므로 화면으로 판정한다.

## Gotchas

- 수면에 그린 포말과 그 위에 튀는 물보라는 따로 검사한다. G 하류의 낮은 낙차처럼 양 끝이 가운데보다 늦게 물에 닿는 곳에서 가운데 한 줄의 폭만 쓰면 바깥 물줄기가 포말 밖으로 떨어진다. `_landing`에서 각 가닥의 수위 교점을 가로와 앞뒤 두 축으로 재고, `check_landings`에서 누락이 0인지 확인한다. 허용 거리는 그대로 둔다.
- G~J의 `Surf.heap`은 물보라가 밀려간 끝점과 바깥 모서리를 `water.at`으로 조회한다. `SHOAL`보다 얕은 자리에서는 폭을 줄여 보고 놓을 수 없으면 건너뛴다. 검수할 때는 `surf` 면 정점 네 개마다 밑점 하나와 `CUSTOM0.xy`의 이동량을 읽는다. 처음부터 끝까지 0, ¼, ½, ¾, 1 지점에서 바닥이 밑점보다 높거나 수계에 없는 자리를 찾는다. 채색한 가닥이 차지하는 화면의 폭은 G 첫 폭포 왼쪽 둑과 J의 낮은 턱에서 별도로 확인한다.

- `POOLS`와 `FALLS`는 각 4개 한도다. 새 맵에서 넘으면 그물 코드와 셰이더 배열을 함께 확장하고 마지막 낙차까지 찍는다. 초과 오류가 있는 결과는 반려한다.
- D의 `install`은 [구워 둔 수면](../../../../art/shared/hydro/d_water.res)을 읽는다. [D의 수계 원본](../../../../maps/d_water.gd), [수면 생성 코드](../../../../art/shared/hydro/d_water.gd)와 거기서 부르는 `course.gd`·`film.gd`, [물가 곡선](../../../../art/d/fall/bank.gd)의 `channel`, 벼랑 위 바위의 충돌면을 바꾸면 다시 굽는다. D를 열어 `playable`이 된 뒤 `bake(stage, water, path)`로 새 경로에 후보를 만든다. `water`는 `src/geo/water.gd`의 `of(stage)`다. 벼랑 위는 충돌면에 광선을 쏘아 재므로 맵을 열지 않고는 구울 수 없다.
- D의 후보는 수로 6구간, 낙차 2개, `channel, fall, spray, pearls` 면과 둘씩 든 메타데이터를 대조한다. `pools`는 소의 가운데와 반지름, `feet`는 때리는 줄의 가운데와 반폭, `jets`는 그 줄의 방향, 흰 물이 퍼지는 거리, 앞뒤 반경이다. `feet`가 없거나 `pools`가 둘이 아니면 `install`이 `Missing or incomplete D water mesh`를 내고 `Yeoul`을 만들지 않으며, 뒤따르는 `plant_ledge`도 실패한다. 이 검사만으로는 `jets` 누락이나 원소 수 오류를 모두 검출할 수 없다. 구운 파일을 새로 읽어 세 배열 모두 길이 2의 `PackedVector4Array`인지, 값이 유한하고 각 반경이 양수인지 확인한다.
- 구운 파일은 생성 코드와 한 묶음으로 옮긴다. 후보를 적용한 별도 사본을 새로 띄워 같은 구도로 다시 찍는다. 켜 둔 게임에 갈아 끼운 화면은 판정에 쓰지 않는다. 지형 단면이 맞아도 이전 수면이 남을 수 있다.
- 물 셰이더에는 `#include "res://art/shared/hydro/sansu_water.gdshaderinc"` 줄을 글자 그대로 둔다. [turn.gd](../../../../art/shared/season/turn.gd)가 이 글자를 찾아 철의 빛을 끼운다. `spray.gdshader`에는 이 줄이 없어 물보라와 물방울이 어느 철에도 낮 빛이다. A의 밤과 J의 노을에서 들뜨는지 본다. `hills.gdshader`에서 들여 쓴 `sh_shore(`도 [frost.gd](../../../../art/shared/season/frost/frost.gd)가 눈을 끼우는 자리이므로 모양을 바꾸지 않는다.
- K의 `k_w5`는 마른 폭포다. 물가에 나무를 덧심을 때는 [기존 조망 보존 절차](../../../../tools/woodland/placement/infill/README.md)로 폭포가 가려지지 않는지 확인한다.
- 박물관 그림과 사진, 사용자 원화에서는 관찰한 자리와 적용한 규칙만 검수 기록에 남긴다. 그림은 게임과 저장소에 넣지 않는다.

한 번 겪은 실수는 화면의 증상에서 거슬러 찾는다.

|화면의 증상|거슬러 볼 곳|
|---|---|
|어느 벽이나 둑만 젖은 흙 없이 물과 곧게 잘린다|`Shore.dress`에 넘긴 재질. 공통 맵은 `land`, `cliff`, 물길과 미리 복제한 `faces`, D는 `shader_land`, `shader_rock`, 물길이다. `shoal_frame.w`가 0이면 칠하지 않는다|
|맵 끝의 어두운 네모, 먼 둑의 점무늬|`sh_bank`는 지도 밖에서 99를 돌려준다. `sh_drag`는 화소가 덮는 길이(`foot_`)만큼 먼 잔결을 뭉갠다|
|장마의 물가에 올리브빛 얼룩|`mon_share`가 초록이 앞선 흙을 잎으로, 누런 흙을 길로 읽는다. 젖은 흙은 제 밝기의 푸른 잿빛으로 둔다|
|낮은 턱의 흰 판과 혹|13단계의 `brink`와 `_wet`. 벽 없는 턱에서는 `_neck`이 흰 물을 올리지 않고 `from.white`를 잇는다|
|낙수 옆선의 가로 톱니|`summer_fall.gdshader`의 `still`. 높이로만 읽는 결은 크게 뭉갠다|
|발치의 가로금, 소 가운데의 별과 소용돌이|9단계의 깊이와 때리는 줄|
|폭포 양옆의 검은 띠|4단계의 `deep_`, `fw_near`, `mon_ground`|
|옥빛 물의 잿빛 빗금|`ss_ruffle`의 물감과 획의 길이. [두 붓이 엇갈린 사례](style.md#gotchas)|
