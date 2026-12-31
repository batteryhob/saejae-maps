# 산과 나무의 채색, 붓결, 외곽 먹선

## Sub-features

[산수 공통 셰이더](../../../../art/shared/season/sansu.gdshaderinc)의 색면과 붓결, [실루엣](../../../../art/shared/season/ink.gd)의 먹선은 독립 조절한다. 살짝 더 거친 수피를 원할 때는 줄기 채색만 바꿔 보고, 등성이가 뒤 산과 붙을 때는 경계에 먹이 서는지부터 확인한다.

## How to get to it (user POV)

E의 가까운 벼랑을 끼고 돌아 뒤 벽이 드러나는 순간과 이끼 낀 바위를 지난 순간에 멈춘다. 솔과 벚나무가 겹친 화면에서 줄기 굵기·껍질 결·그늘을 대조한다. 몸을 돌려도 바위의 갈필은 바위에 남아야 한다. 먼 능선은 얇고 푸르게 물러나며 가까운 면의 명암과 길의 선명함은 남아야 한다.

## Driving it with Godot

1. **색면.** `SS_INK`~`SS_INK4`의 짙은 쪽빛에서 밝은 돌색으로 가는 명도 단계, 따뜻한 `SS_GLOW`와 푸른 그늘을 유지한다. `vale.gd`의 골 바닥·기복·추위와 철별 빛을 먼저 대조한다. 봄 연두와 진분홍, 장마의 먹빛과 흰 물, 노을의 금빛 억새와 잿빛 바위, 설면과 청회색 음영을 같은 시야에서 비교한다.
2. **채색의 결.** `art/shared/season/`에서 [지면의 ss_land](../../../../art/shared/season/sansu_land.gdshaderinc)와 [폭포 뒤 먹](../../../../art/shared/season/fall_wash.gdshaderinc)은 `sansu.gdshaderinc::ss_sujik`으로 벽을 내려긋는다. `ss_flank`가 벽이 보는 쪽을, `ss_plumb`가 한지 결을 세우는 각도를 정한다. 획은 접힌 골(`gather_`)에 몰리고 골과 골 사이는 종이를 비운다. 고른 간격으로 그으면 빗자국이나 막대 무늬가 된다. [바위 셰이더](../../../../art/d/stone/stone.gdshader)와 정자 받침의 `ss_jun`은 둥근 돌의 틈과 경사, `sansu_bark.gdshaderinc::ss_bark`는 줄기, `sansu_crown.gdshaderinc::ss_needles/ss_dabs`는 솔잎과 활엽 덩어리를 따른다. `hanji.png` 결은 표면에 붙이고 `ss_mark`의 거리별 두 크기 혼합과 `textureGrad`를 유지한다. `SS_BARK_STROKE`와 `SS_LAND_STROKE`의 현 기준은 모두 1.08이다.
3. **볕과 그늘의 덩어리.** 벽 그물은 [면마다 법선이 갈라져](../../../../src/view/surface.gd) 낮은 해가 스치면 볕이 세모로 끊긴다. `ink.gd`의 `trace(…, true)`가 둘레까지 고른 법선을 정점 색의 `gba`에 적고 `hills`, `dusk/hills`, `pigment`의 `vertex()`가 `ss_swell`로 읽어 볕을 가르는 `NORMAL`에만 쓴다. 턱의 윗면과 적지 않은 그물(흰색)은 제 면을 쓴다. 정점 색의 `r`은 그늘의 먹이다. 새 벼랑 물감은 이 두 줄을 함께 받는다. 건물과 다리처럼 제 재질을 쓰는 `trace`에는 켜지 않는다. 켜면 그물에 적힌 재질이 사라진다.
4. **경계.** 벽·산·큰 바위는 `trace`가 `Meok`을 걸고 벽과 돌의 갈라진 면을 이어 준다. 줄기·수관은 `back`의 `SS_BACK`과 `next_pass`를 본다. 철별 셰이더를 바꾸면 먹 재질도 새 매개변수를 받아야 한다. `SS_TREE_INK=1.13`, `SS_ROCK_INK=1.19`는 붓결과 별개이며 `ss_near_gain`은 14~55 m에서 원래 값으로 돌아간다. `ss_touch`의 농담과 `ss_meok_at`의 깊이 차를 유지한다. 가까운 벽과 먼 산의 먹을 일괄로 올리지 않는다. 경계 밖의 [먼 능선](../../../../art/d/view/ranges.gdshader)은 골 안의 산보다 옅고 뒤로 갈수록 선이 끊긴다. 철별 빛에서도 이 차례가 지켜지는지 G의 물머리에서 본다. 길가의 갈색 테(`rim_`)는 붓이 마른 자리에만 남긴다.
5. **측정.** 아래는 [E의 전경 검사](../../../../tools/woodland/audit/near_ink.gd)다. 1280×720에서 `e_w3`와 `e_rock8` 각각의 선만 숨긴 동일 프레임을 비교한다.

```bash
saejae_art_gl "$out/ink.log" --resolution 1280x720 --script res://tools/woodland/audit/near_ink.gd
grep '^NEAR INK e_w3 darkened=' "$out/ink.log"
grep '^NEAR INK e_rock8 darkened=' "$out/ink.log"
```

## Gotchas

- D·E 기도굴 앞과 겨울 설면에서 [제자리 회전과 보행](movement.md)으로 인물 둘레에 회색 얼룩이 따라오지 않는지 본다. 지형 채색에 인물의 화면 좌표를 다시 넣지 않는다. [식생](../../../../art/shared/season/near_fade.gdshaderinc)의 `actor_base`와 [설면](../../../../art/shared/season/frost/frost.gd)의 `follow`는 별개다. 겨울에는 발의 `snow_feet` 위치에서 눈과 먹선이 함께 낮아져야 한다.
- K의 마른 폭포와 겨울 빙벽은 [표면 생성](../../../../src/view/surface.gd)의 `shell`이 남긴 `body=slick`을 [공통 숲](../../../../art/shared/season/grove.gd)의 `_slick`이 읽는다. 메시 순서로 면을 고르지 않는다. 미끄러운 벽의 채색이 틀리면 이 연결과 실제 등반 가능 면을 [절벽 검사](../../saejae-terrain/features/cliffs.md)로 대조한다.
- 두 관심 영역 각각에서 밝기가 0.12보다 더 떨어진 픽셀의 비율이 1% 이상 12.5% 미만이어야 한다. 이 검사는 프레임을 메모리에서 비교하고 수치만 남긴다. 수종별 선과 원경은 D·E와 눈 덮인 숲의 실제 전후 화면으로 확인한다.
- 검은 외곽이 잎마다 두르거나 낮은 풀·꽃·잔돌까지 지저분하면 `ink.gd`의 `LOW`, `ss_limb`와 그물 분류를 확인한다. 회전 시 화면에 붙는 무늬, 갈라진 면의 이중선, 먼 산의 번쩍임은 반려한다. `src/view/blockout.gd`의 MSAA 4×로 같은 조건에서 확인한다.
