# 산과 나무의 채색, 붓결, 외곽 먹선

## Sub-features

[산수 공통 셰이더](../../../../art/shared/season/sansu.gdshaderinc)의 색면과 붓결, [실루엣](../../../../art/shared/season/ink.gd)의 먹선은 독립 조절한다. 살짝 더 거친 수피를 원할 때는 줄기 채색만 바꿔 보고, 등성이가 뒤 산과 붙을 때는 경계에 먹이 서는지부터 확인한다.

## How to get to it (user POV)

E의 가까운 벼랑을 끼고 돌아 뒤 벽이 드러나는 순간과 이끼 낀 바위를 지난 순간에 멈춘다. 솔과 벚나무가 겹친 화면에서 줄기 굵기·껍질 결·그늘을 대조한다. 몸을 돌려도 바위의 갈필은 바위에 남아야 한다. 먼 능선은 얇고 푸르게 물러나며 가까운 면의 명암과 길의 선명함은 남아야 한다.

## Driving it with Godot

1. **색면.** `SS_INK`~`SS_INK4`의 짙은 쪽빛에서 밝은 돌색으로 가는 명도 단계, 따뜻한 `SS_GLOW`와 푸른 그늘을 유지한다. `vale.gd`의 골 바닥·기복·추위와 철별 빛을 먼저 대조한다. 봄 연두와 진분홍, 장마의 먹빛과 흰 물, 노을의 금빛 억새와 잿빛 바위, 설면과 청회색 음영을 같은 시야에서 비교한다.
2. **채색의 결.** `art/shared/season/`에서 [지면의 ss_land](../../../../art/shared/season/sansu_land.gdshaderinc)와 [바위 셰이더](../../../../art/d/stone/stone.gdshader)가 쓰는 `sansu.gdshaderinc::ss_jun`은 바위 틈과 경사, `sansu_bark.gdshaderinc::ss_bark`는 줄기, `sansu_crown.gdshaderinc::ss_needles/ss_dabs`는 솔잎과 활엽 덩어리를 따른다. `hanji.png` 결은 표면에 붙이고 `ss_mark`의 거리별 두 크기 혼합과 `textureGrad`를 유지한다. `SS_BARK_STROKE`와 `SS_LAND_STROKE`의 현 기준은 모두 1.08이다.
   - [길과 지물 발치](../../../../art/shared/season/ground_wear.gdshaderinc)는 `trail_at`에서 농도와 접지 음영을 합치고 흙색은 `ss_land`에서 정한다. [배치 검사](../../saejae-landmarks/features/README.md#지물-발치와-석축의-이끼)를 거친 뒤 길 한가운데 있는 D 성황당과 풀밭에 선 E 성황당에서 이중 채색을 비교한다.
   - [공통 산길](../../../../art/shared/season/hill_surface.gdshaderinc)은 [기본 지형](../../../../art/shared/season/hills.gdshader)과 [가을 지형](../../../../art/shared/season/dusk/hills.gdshader)의 붓결·그림자·길섶·물가를 함께 계산한다. [너럭여울](../../../../art/d/looks/light/pigment.gdshader)은 중심에서 4.5 m까지의 거리를 읽고 폭포 위 바윗길을 추가한다. 가을은 억새와 그을음, 겨울은 `STILL_LAND` 안에서 눈 높이와 눌린 길을 더한다. L의 노을과 O의 설면을 함께 대조한다.
3. **경계.** 벽·산·큰 바위는 `trace`가 `Meok`을 걸고 벽과 돌의 갈라진 면을 이어 준다. 줄기·수관은 `back`의 `SS_BACK`과 `next_pass`를 본다. 철별 셰이더를 바꾸면 먹 재질도 새 매개변수를 받아야 한다. `SS_TREE_INK=1.13`, `SS_ROCK_INK=1.19`는 붓결과 별개이며 `ss_near_gain`은 14~55 m에서 원래 값으로 돌아간다. `ss_touch`의 농담과 `ss_meok_at`의 깊이 차를 유지한다. 가까운 벽과 먼 산의 먹을 일괄로 올리지 않는다.
4. **측정.** 아래는 [E의 전경 검사](../../../../tools/woodland/audit/near_ink.gd)다. 1280×720에서 `e_w3`와 `e_rock8` 각각의 선만 숨긴 동일 프레임을 비교한다.

```bash
saejae_art_gl "$out/ink.log" --resolution 1280x720 --script res://tools/woodland/audit/near_ink.gd
grep '^NEAR INK e_w3 darkened=' "$out/ink.log"
grep '^NEAR INK e_rock8 darkened=' "$out/ink.log"
```

## Gotchas

- [마당의 더미](../../../../art/shared/piles/README.md)는 J의 2번 경사와 K의 4·5번 그을린 바닥, M의 4번 설면을 양쪽에서 본다. 낙엽은 넓게 포갠 색면과 가까운 잎맥, 눈은 흰 마루와 쪽빛 그늘로 구분한다. 주변에 작은 조각이 고리처럼 둘러서거나, 경사 아래로 밑면이 뜨거나, 눈에 잔가지용 채색이 덮이지 않아야 한다.
- D·E 기도굴 앞과 겨울 설면에서 [제자리 회전과 보행](movement.md)으로 인물 둘레에 회색 얼룩이 따라오지 않는지 본다. 지형 채색에 인물의 화면 좌표를 다시 넣지 않는다. [식생](../../../../art/shared/season/near_fade.gdshaderinc)의 `actor_base`와 [설면](../../../../art/shared/season/frost/frost.gd)의 `follow`는 별개다. 겨울에는 발의 `snow_feet` 위치에서 눈과 먹선이 함께 낮아져야 한다.
- K의 마른 폭포와 겨울 빙벽은 [표면 생성](../../../../src/view/surface.gd)의 `shell`이 남긴 `body=slick`을 [공통 숲](../../../../art/shared/season/grove.gd)의 `_slick`이 읽는다. 메시 순서로 면을 고르지 않는다. 미끄러운 벽의 채색이 틀리면 이 연결과 실제 등반 가능 면을 [절벽 검사](../../saejae-terrain/features/cliffs.md)로 대조한다.
- 두 관심 영역 각각에서 밝기가 0.12보다 더 떨어진 픽셀의 비율이 1% 이상 12.5% 미만이어야 한다. 이 검사는 프레임을 메모리에서 비교하고 수치만 남긴다. 수종별 선과 원경은 D·E와 눈 덮인 숲의 실제 전후 화면으로 확인한다.
- 검은 외곽이 잎마다 두르거나 낮은 풀·꽃·잔돌까지 지저분하면 `ink.gd`의 `LOW`, `ss_limb`와 그물 분류를 확인한다. 회전 시 화면에 붙는 무늬, 갈라진 면의 이중선, 먼 산의 번쩍임은 반려한다. `src/view/blockout.gd`의 MSAA 4×로 같은 조건에서 확인한다.
