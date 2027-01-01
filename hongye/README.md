# 홍예다리와 가랑잎골 구름다리

맵 데이터의 `links` 가운데 A·B·F에 홍예를 얹고 K의 두 골짜기에는 목재 구름다리를 놓는다. 홍예다리의 기존 길과 상판 충돌은 지도가 맡는다. 비탈진 A만 물가 쪽 아치 아래에 별도 충돌을 둔다. 석축과 홍예는 정자의 화강암 안료와 먹선을 쓴다.

## 홍예 윗돌과 흙길

[윗돌](paving.gd)은 다리의 길이로 난수 씨앗을 정해 매번 같은 자리에 한 메시로 쌓는다. 양쪽 갓돌은 가운데 두께 약 34~43 cm로 잡고, 안쪽은 줄마다 간격을 달리한 점에서 가장 가까운 영역을 잘라 얇은 박석으로 맞춘다. 박석도 중심 두께가 18~24 cm 정도다. 이 치수는 게임 시점과 기존 아치에 맞춘 미술 기준이다. 양쪽 면의 모를 깎고, 얕은 줄눈과 흙이 보이도록 아래의 원래 돌을 살짝 눌러 둔다. 양쪽 들목에는 같은 박석을 한 줄씩 이어 깐다. 높은 쪽은 두 방향으로 기운 삼각면, 낮은 쪽은 어깨를 따라 감싸는 지도 자락의 경사에 맞춰 내린다. 새 충돌은 만들지 않는다.

[채색](paving.gdshader)은 한 돌 안에서 중심에서 모서리로 갈수록 먹을 진하게 머금고, 발이 닿는 중심과 틈에 길의 흙빛을 남긴다. 돌마다 다른 붓 자국은 모형 좌표에 고정한다. 가로로 긴 검은 선이 생기지 않게 [밑돌과 진입부](../art/shared/season/stone_link.gdshader)의 가로 줄눈은 끈다. 전체가 어느 한 색으로 덮이지 않도록 밤·새벽의 A·B와 낮의 F를 모두 본다.

갓돌의 수직면은 같은 메시의 두 번째 표면으로 나눠 석축의 화강암 재질을 그대로 쓴다. 돌결의 투영 축과 축척도 석축에 맞춘다. 접촉 음영은 밑동으로 내려갈수록 짙게 하고, 보행면의 흙빛과 줄눈의 먹은 수직면까지 내리지 않는다.

양쪽 갓돌만 별도의 먹선 메시 `Paving/Meok`에 모은다. [바위 먹선](../art/shared/season/ink_land.gdshader)의 굵기 계수는 0.53으로 둔다. 몸은 석축과 함께 재어 벽 앞에는 선이 서지 않고, 붓은 따로 쥐어 석축의 선은 가늘어지지 않는다. 갓돌이 석축과 겹쳐 실루엣이 끊기는 곳에는 모따기가 끝나는 모서리를 따라 청먹을 얹는다. 모서리는 갓돌 정점색의 알파에 기록하며 바깥쪽에만 선이 보인다. 이 선은 카메라에서 8 m를 넘으면 옅어져 30 m에서 사라진다. 박석과 들목에는 흙빛과 틈의 음영을 남긴다.

## 열다섯 맵의 다리

다리는 A·B·F·K에만 있다. 틈은 원래의 직선 상판보다 1 m 넘게 낮은 구간의 폭이다. K는 양 끝을 잇는 직선의 경사를 적었다. 중앙 처짐은 그 직선에서 마루까지 내려간 높이다.

|다리|폭 × 길이, 경사|틈|밑길|외형|
|---|---|---|---|---|
|B `b_l1`|3.4 × 14.0 m, 1.2°|11.0 m|골목 `b_f2` 9.3 m|**홍예** `b.glb`. 상판 6 m 밑의 개구부 8.7 m|
|F `f_l1`|3.4 × 24.1 m, 4.7°|15.6 m|마른 길 `f_f9` 10.0 m, 냇물 `f_f24` 10.7 m|**홍예** `f.glb`. 상판 6 m 밑의 개구부 10.4 m|
|A `a_l1`|2.0 × 11.8 m, 30.2°|9.8 m|물가 길 `a_f3` 3.8 m|**홍예** `a.glb`. 밑길 위로 홍예의 가장 높은 부분을 당기고 비탈 쪽을 길게 뻗었다. 처음부터 양쪽에서 건넌다.|
|K `k_l1`|3.2 × 57.1 m, 0.6°|52.6 m|서쪽 갈래 `k_fw` 폭 15 m|**목재 구름다리** `gureum_west.glb`. 중앙 처짐 4.75 m|
|K `k_l2`|3.2 × 67.3 m, 1.7°|60.8 m|동쪽 갈래 `k_fe` 88.6 m|**목재 구름다리** `gureum.glb`. 중앙 처짐 5.60 m|

여울 35곳(A 3, D 9, G 7, H 5, I 9, J 2)에는 다리를 놓지 않는다. 폭 1.9~8.8 m, 깊이 0.07~0.31 m의 얕은 물을 발로 건너는 길이다. 길을 따라 12 m 안에서 낮은 쪽 둑은 수면보다 높아야 1.11 m라 홍예가 들어갈 높이가 없다. 다리를 놓으려면 `links`와 접근로를 새로 만들어야 하므로 길과 수계가 바뀐다.

## K 서쪽 구름다리

[서쪽 다리](../art/k/k_l1.tscn)는 `k_fs1`에서 `k_fk1`로 이어진다. 수평 길이 57.078893 m, 폭 3.2 m다. [마루](gureum_west.glb)와 [충돌 장면](../pieces/k/k_l1.tscn)은 양 끝 높이 89.5 m와 90.1 m를 잇는 직선에서 중앙을 4.75 m 낮춘다. 중앙의 발판 높이는 85.05 m다. 동쪽과 같은 무채색 원형에서 서쪽 경간에 맞춰 다시 가공한다. 판재 136장을 깔고 양쪽 난간을 각각 34칸으로 나눈다. 중간 밧줄은 마루의 곡선을 따른다.

[서쪽 가공본](gureum_west.glb)은 삼각형 104,796개, SHA-256 `5ec1e24f168f299197217a6831628bb303a23e5cd4117d652c1c226deacc5267`.

```bash
candidate=$(mktemp -d)
python3 -B tools/hongye/gureum.py "$originals/gureum-gray.glb" "$candidate/gureum_west.glb" --west &&
cmp hongye/gureum_west.glb "$candidate/gureum_west.glb"
```

[밑길 검사](test_bridges.gd)는 `k_fw` 중앙선에서 왼쪽 8 m, 오른쪽 7 m를 다리 축에 투영한다. 상판 양옆 5 cm 안쪽까지 약 10 cm 간격으로 마루 밑면과 충돌면을 모두 대조한다. `width_m=15`이고 최소 머리 위 여유가 3 m 이상이어야 한다.

## K 동쪽 구름다리

[가랑잎골](../maps/k_data.gd)의 `k_l2`로 칼등에서 동쪽 벼랑까지 소원성취돌을 옮긴다. 양쪽 암반의 낮은 석축과 큰 나무 받침은 [곡성 태안사 능파각](https://encykorea.aks.ac.kr/Article/E0058976)의 설명을 참고했다. 깊은 산골 위에 한 경간으로 놓이는 모습은 [대둔산 금강구름다리](https://encykorea.aks.ac.kr/Article/E0014301)처럼 현대 산악 현수교에서 볼 수 있다. 조선 시대 새재에 이 구조가 있었다는 기록은 확인하지 못했다. 게임의 목재와 밧줄 조합은 창작이다.

- [장면](../art/k/k_l2.tscn)과 [배치](gureum.gd)는 지도에 있는 양 끝점과 보행 판정을 읽는다. GLB는 +X 방향으로 수평 67.26812 m, 양쪽 끝 Y=0, 중앙 Y=−5.60 m다. 두 끝의 높이 차 2 m를 적용하면 서쪽·중앙·동쪽의 마루 높이는 139.0·134.4·141.0 m가 된다. 기둥은 수직이다. 상판은 이 곡선에 고정되고 난간과 밧줄은 시각 요소다.
- [충돌 장면](../pieces/k/k_l2.tscn)은 [곡선](span.gd)을 따라 160구간을 잇는다. 양끝 5%는 발판과 돌받침이 땅에 안착하는 구간이다. 이어지는 2.5%에서 경사를 서서히 붙여 포물선에 잇는다. 마루 중앙은 `anchor`와 실제 조회 높이가 일치해야 한다. 곡선을 고칠 때는 마루 가공기와 충돌식을 함께 고친 뒤 `--fine`으로 두 표면을 대조한다.
- Higgsfield `3729509f-56b0-448f-a067-d3cba0da2413`, `tripo_h3_5_text_to_3d`, `high_poly`, `geometry_quality=detailed`, `face_limit=360000`, `texture=false`, `pbr=false`. 입력은 아래 글 한 건이다. 원본 +X가 경간, +Y가 위, Z가 폭이다. 무채색 원형은 349,274 삼각형, SHA-256 `dff034a4301d9662cb5eb84f52fa8a9dbdd5adfee6cecc8ee33c05aab77f201c`.
- [가공기](../tools/hongye/gureum.py)는 +X, +Z 쪽 기둥을 분리해 절단면을 닫고 세로 축을 보정한다. 원형 중앙에서 판재 간격을 추출한다. 실제 폭에 맞춰 160장을 새로 켜고 발판 밑에 받침을 잇는다. 기둥은 발판에서 약 2.26 m, 몸통 지름은 약 34 cm다. 낮은 이단 초석, 기둥 위쪽의 모깎은 턱, 가로 못과 밧줄 감기를 분리했다. 주 밧줄은 양끝에서 발판 판정 위 1.91 m, 중앙에서 마루 위 1.12 m를 지나며 세 가닥으로 꼰다. 주 밧줄은 마루의 양 끝 완화 구간을 고려해 4차 곡선으로 보정했다. 상판 중앙이 5.60 m, 주 밧줄 중앙이 6.39 m 내려온다. 중간 밧줄은 마루 위 중앙 54 cm에서 양끝 64 cm까지 완만하게 올라간다. 양쪽 40칸에서 매듭 사이에 되풀이되는 굴곡이 생기지 않도록 마루와 밧줄 사이의 높이를 검사한다. 주 밧줄과 땅에 고정하는 줄은 세 가닥의 골을 따라 색의 농담을 바꾼다. 양쪽 뒤축은 작은 초석과 목재 고정쇠로 마감한다. 중간 교각은 없다. 정자의 Pine, Maru, Granite를 쓴다. 먹선은 기둥·보·초석을 한 몸으로 재어 다리의 바깥 윤곽에만 세우고, 밧줄과 매듭, 마루 판자에는 별도 외곽선을 돌리지 않는다. `Built.settle`이 K의 노을과 골안개를 적용한다.
- 양쪽 진입로의 1:2 비탈에 나무 문지방을 잇고 초석은 통행 폭 밖으로 물렸다. 서쪽 들목의 볼록한 흙이 판자를 덮지 않도록 첫 판자의 윗면을 4.4 cm 높이고 안쪽 2.48 m까지 서서히 낮춘다. 문지방이 판자 옆에 검은 삼각형으로 튀어나오지 않도록 판자 밑으로 들어가는 부분은 폭 3.20 m로 좁힌다. 이음매를 끝 판자의 실제 폭에 맞춘 뒤 비탈 아래에서 폭 3.30 m까지 넓힌다. 발판 판정과 중앙 처짐은 유지한다.
- `--fine`으로 두 구름다리의 양쪽 들목을 검사한다. 바깥 60 cm부터 안쪽 2.5 m까지 길이 방향 2.5 cm, 폭 방향 5 cm 간격으로 다리마다 목재 16,250점을 잰다(`thresholds`). `corners=4`는 양쪽 끝 네 모서리에서 문지방과 끝 판재의 옆면이 4 mm 미만의 차이로 맞아야 통과한다. 판자 위로 지면이 솟은 점과 문지방·판자가 빠진 점은 0개여야 한다. 목재와 발판 판정 사이의 최대 높이 차는 6 cm 이내, 초석과 통행 폭 사이의 여유는 양수여야 한다.
- [게임용 가공본](gureum.glb)은 삼각형 115,332개, SHA-256 `e057a4b95f0b1af1f5166758f1695dad427b21283685ea5ee80e6995c9b1d425`. 원본 파일은 재가공할 때만 필요하다.

```bash
candidate=$(mktemp -d)
python3 -B tools/hongye/gureum.py "$originals/gureum-gray.glb" "$candidate/gureum.glb" &&
cmp hongye/gureum.glb "$candidate/gureum.glb"
```

<details><summary>원형 생성 입력</summary>

Single complete ancient Korean mountain pass suspension footbridge. Isolated game sculpture in uniform unpainted gray clay. Very long straight narrow walkway of dozens of tight fitted hand-hewn transverse pine planks with rough rounded edges and stout beams under. At each end two impressive vertical squared timber anchor posts, four massive posts total, simple chamfered caps, thick recognizable wrapped hemp lashings, low diagonal wood braces outside the path. Each side has a strong gently drooping twisted main rope, delicate vertical hangers, a waist-high rope handrail. Open air all along both sides and beneath, unobstructed walking path. Upright bilateral symmetric, level approaches, both ends identical. Full bridge seen obliquely from above.

제외 요청

ground, landscape, rocks, base, water, people, ornaments, flags, roof, torii, metal, chains, sign, arch, central piers, missing planks, gaps, ruins, rail across passage, paint, outlines

</details>

## 석등

A·B·F 홍예다리 양 끝에 한 쌍씩, 총 12기를 둔다. K의 두 구름다리에는 석등을 두지 않는다. [다리 끝 석등](../seokdeung/bridgehead.gd)의 위치와 방향은 각 다리 장면의 `spots`에서 고친다. 기둥은 다리의 경사와 무관하게 수직을 유지한다. [관문 석등](../seokdeung/avenue.gd)과 같은 모형·화강암·먹선과 발치 정리를 쓴다. 날씨와 관계없이 초를 켠 채로 시작한다. [점등 제어](../grotto/README.md#불-켜고-끄기)로 각 석등을 따로 끄고 켤 수 있다. 빛은 재질로 표현하며 광원 노드나 통행 판정을 추가하지 않는다.

## 홍예를 더하거나 뺄 때

1. 다리의 폭, 틈, 밑길을 잰다. 홍예 돌을 빼고도 밑길 위로 3 m가 남아야 한다.
2. 다리마다 단면을 맞춰 전용 GLB를 만든다. 기존 모형 전체를 한 축으로 늘리면 돌의 종횡비와 홍예 아래 높이가 달라진다. 아치와 접속부의 단면을 먼저 맞춘다.
3. `art/b/b_l1.tscn`처럼 `art/<맵>/<다리>.tscn`을 만들고 `length_m`에 다리의 수평 길이를 적는다. 현장에 채택한 다리는 이 장면과 전용 GLB가 모두 있어야 한다.
4. `src/map_root.gd`의 `NEEDED`, `test_bridges.gd`의 `HONGYE`와 위 표를 함께 고친다.

## A·B·F의 원본과 가공

A는 [생성 스크립트](../tools/hongye/lay.py)에서 F의 화강암을 아치, 벽체, 양쪽 접속부로 나눠 비탈에 맞춰 다시 쌓는다. 아치 안쪽은 호를 따라 배치하고 양쪽 끝의 깎인 돌은 기존 경사 발판을 따른다. 실행 중 F의 모형을 불러오지 않는다. 양쪽 끝까지 포장한 전용 모델이다. 물가에 닿는 포장 아래에서 자라던 낮은 풀만 [식생 배제 처리](landing.gd)로 걷어낸다. 다리와 상관없는 포기의 난수나 위치는 바꾸지 않는다.

A의 [물가 쪽 어깨](shoulder.gd)는 [충돌 장면](../pieces/a/a_l1.tscn)에만 둔다. 그 아래서 머리가 돌에 겹치거나 돌아오지 못하는 경우는 [실제 입력 검사](../tests/vistas15/arch_corner.gd)로 확인한다. 발치에서는 양옆의 낮은 돌만 기존 경사를 따라 최대 14cm 물렸다. 모형을 바꾸면 밑면과 [물가 석축 발치](../tests/vistas15/arch_foot.gd)를 함께 재검한다.

B·F의 모형은 상판 폭에서 끝난다. 지형과 만나는 곁의 발판은 [bridge.gd](bridge.gd)에서 지도 충돌면을 읽어 드러난 곳에만 화강암을 덧댄다. 보행 충돌은 원래 지도가 소유한다. 그림을 다시 내보내면 [세 모델 검사](../tests/vistas15/masonry.py)와 상판·자락 및 밑길 검사를 함께 돌린다.

B와 F의 무채색 GLB 원본은 Higgsfield 작업 기록에서 받는다.

- B `6b29d046-629b-48be-9641-94fc91b8b420`
- F `c3c789bb-bb20-4696-b2f4-0deed7f53939`

두 다리 모두 삼각형 60,000개를 기준으로 음영을 계산한 뒤, 앞뒤로 겹친 면과 모서리 하나에 붙은 작은 사면체를 제거한다. 자락의 경사에 맞춰 갓돌 가장자리를 세분한 최종 삼각형 수는 B 60,536개, F 61,242개다. F는 중앙 천장의 튀어나온 부분을 곡선에 맞추고 측면 경계와 상판은 보존한다. 이 F에서 다시 쌓은 A는 55,376개다. B는 상판 아래로 두 겹 튀어나오던 띠와 벽의 각진 단차를 [별도 가공](../tools/hongye/course.py)으로 줄인다. 통행면과 아치 안쪽은 유지한다. 가공기는 임시 GLB를 다시 열어 남긴 면의 위치·법선·UV·색과 상판·홍예 구분, 정자의 화강암 안료 원본을 대조한다. 상판과 옆면에서 좌표가 같은 점을 합쳤을 때 모든 모서리가 서로 반대 방향인 두 면을 잇는지도 확인한다. 검사에 실패하면 기존 파일을 교체하지 않는다.

Python에 numpy, scipy, fast-simplification 0.2.0이 필요하다. 저장소 루트에서 실행한다.

```sh
python tools/hongye/fit.py b originals/b.glb hongye
python tools/hongye/fit.py f originals/f.glb hongye
python3 -B tools/hongye/course.py hongye/b.glb hongye/b.glb
# A만 다시 만들 때는 저장소의 hongye/f.glb를 그대로 두고 아래에서 시작한다.
python3 -B tools/hongye/lay.py hongye
```

## 다섯 다리 검사

```sh
python3 -B tests/vistas15/masonry.py --negative
godot --headless --import
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://hongye/test_bridges.gd
```

`test_bridges.gd`는 모든 맵의 `links`를 돌며 다리 위와 밑길을 양방향으로 걷는다. K의 두 구름다리는 곡선, 홍예다리 세 곳은 직선 상판을 충돌면과 대조한다. 아래 명령으로 다섯 다리의 접속부를 5 cm 간격으로 검사한다. 홍예다리 세 곳의 갓돌 수와 두께를 확인하고 발판 안쪽은 2 cm 간격으로 박석의 틈까지 잰다. B·F는 양 끝에서 상판 옆으로 26 cm까지 갓돌 가장자리를 1 cm 간격으로 더 잰다. 들목 보행과 석등별 점등을 따로 확인한다.

```sh
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://hongye/test_bridges.gd -- abfk --fine
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://tests/vistas15/bridge_walk.gd -- abf
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://tests/fire_sources.gd -- abf
```
