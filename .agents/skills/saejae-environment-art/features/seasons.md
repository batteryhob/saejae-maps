# 새 맵에 철과 빛을 입히고 진행 순서로 보기

## Sub-features

[교체 규약](../../../../docs/replacement.md)에 맞춰 `art/<맵>/ground.tscn`의 `GroundArt`에 [ground.gd](../../../../art/shared/ground.gd)를 붙인다. `src/view/blockout.gd`의 `dress → _skin → _wear`에서 지면 자식 `Skin`이 되고 원래 면을 `Surface`로 받는다. `metadata/saejae_season`과 아래 자식 연결을 함께 맞춘다. 기존 `Shrines`와 건축 연결은 보존한다.

## How to get to it (user POV)

타이틀에서 해당 스테이지를 골라 낮은 문과 중턱, 높은 문에서 같은 종류의 피사체를 본다. 다음 맵으로 넘어갔다가 거슬러 내려온다. 길의 모서리와 낮은 풀, 앞산과 뒷산의 간격이 계속 읽히는지 확인한다.

|진행과 메타데이터|현장에서 구별할 것|실제 연결|
|---|---|---|
|A~C `thaw`|잔설이 줄고 밤에서 새벽으로 밝아진다|새벽 `FirstLight`, `firstlight/firstlight.gd`의 `PLACE`, `dawn.gd`|
|D~F `spring`|길가의 꽃, 수관의 꽃, 날리는 꽃잎과 지면 낙화를 각각 본다. 볕 든 벽의 미색과 그늘진 벽의 쪽빛이 큰 덩어리로 갈린다|`Blossom.grove`와 `SpringLight.grove`는 D만 `../Dressing`, E·F는 `../SeasonStudy`. 빛은 `bloom/`의 `spring.gd`·`bloom.gd`|
|G~I `summer`|G에서 구름 너머로 비치던 해가 H 입구에서 사라지고 부슬비가 I의 폭우로 이어진다. 젖은 길과 폭포는 구분된다|`Monsoon`, `monsoon/monsoon.gd`의 높이별 `DAYS`와 `wet.gd`|
|J~L `autumn`|노을과 억새에서 K 중턱의 탄 숲, L 한쪽 사면의 잔불까지 본다|`dusk/dusk.gd`의 `REEDS`, `burn.gd`, `coals.gdshaderinc`|
|M~O `winter`|쌓인 눈과 내리는 눈이 함께 늘고 설면에 바위와 마른 풀이 남는다|`frost/frost.gd`의 `RISE`·`SNOW`, `Flurry`|

## Driving it with Godot

1. [공통 경로](../../../../art/shared/season/grove.gd)는 `SeasonStudy`가 `stage.playable`을 기다린다. 새 ID는 잔설 `PHASE`, 공기 `FROST`, 해당할 때만 `AUTUMN`·`WINTER`·`SummerFloor.GRASS`·[수계 표](water.md)를 설정한다. [Dressing](../../../../art/d/field.gd)은 D의 봄 전용이다. `read_plan → paint → 물리 틱 대기 → settle_mist` 뒤 `active_style="light"`와 `mist_settled`를 확인한다. 이때 `light`는 설치 완료 표시다. [배치 장부](stands.md)가 없거나 `map`·`version`이 맞지 않으면 `stage.stop`이 까닭을 남기고 게임을 종료값 2로 끝낸다. `Unsupported study host`도 실제 실패다.
2. [turn.gd](../../../../art/shared/season/turn.gd)의 `relight`가 한낮 셰이더를 계절별로 복사한다. 다섯 빛은 `firstlight/dawn.gd`, `bloom/bloom.gd`, `monsoon/wet.gd`, `dusk/dusk.gd`, `frost/frost.gd`다. 그늘이 희게 뜨면 `src/view/blockout.gd`의 그림자 없는 채움빛부터 본다. [soak.gd](../../../../art/shared/season/soak.gd)가 산수 재질에서만 그 빛을 걷고 인물과 지물에는 남긴다. `BRUSH`, `WATER`, `LAND`, `PAINTS`가 찾는 include와 전처리기 줄바꿈을 지킨다. `_surfaces`부터 `Vale.dress_tree`까지 새 재질이 같은 빛을 받는지 점검한다.
3. [nine.gd](../../../../tools/woodland/audit/nine.gd)의 `WALK`, `FOREST`, `HIGH`와 `SEASONS`, `scope`, `RIVERS`를 대조한다. 현재 A~O는 총 24경로다. 새 ID에는 입구 밖 보행과 다른 시야의 두 번째 경로를 등록한다. [집계기](../../../../tools/woodland/audit/census.py)의 `MAPS / PLAN`, [관목 검증](../../saejae-level-review/scripts/shrub_assets.py)의 `catalog / observed` 범위와 [보행 검증](../../saejae-level-review/scripts/seasonal_play.py)의 `GROUPS`·`walks` 예상 태그까지 늘린다. 공통 실행문에서 전체 `maps` 값과 관목 검사를 여는 조건도 함께 갱신한다. 새 맵이 실제 경로·장부·PNG에 모두 나오는지 확인한다.
4. [계절 동작](../../../../tools/woodland/audit/season_clips.gd)은 한 번에 한 이름만 받는다. 첫 실행에 저장한 위치와 프레임 수를 같은 판정에 쓴다. 새 표본은 고유 이름으로 [촬영 목록](../../../../docs/seasons/checks/season-clips.json)의 `view` 형식에 맞춰 두 판에서 같은 입력으로 추가한다. 가을은 [탄 숲 조사](../../../../docs/nature/charcheck.md)도 실행한다.

```bash
python3 - "$before/evidence/air.json" "$pass" <<'PY'
import json, sys
from pathlib import Path
path = Path(sys.argv[1])
if sys.argv[2] == "after":
    if not path.is_file(): raise SystemExit("변경 전 촬영 목록이 없음")
    sys.exit(0)
book = {}
for row in json.loads(Path("docs/seasons/checks/season-clips.json").read_text())["shots"]:
    book.setdefault(row["map"], []).append(row["view"])
path.write_text(json.dumps(book))
PY
for tag in petals rain mist maple embers snow; do
  mkdir "$out/$tag"
  saejae_art_gl "$out/$tag.log" --resolution 960x540 \
    --script res://tools/woodland/audit/season_clips.gd -- "$before/evidence/air.json" "$out/$tag" "$tag"
  grep "^SHOT $tag .*floor=true " "$out/$tag.log"
done
python3 -B - "$before/evidence/air.json" "$out" "$shrubs" <<'PY'
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(sys.argv[3]).parent))
from seasonal_play import png
for rows in json.load(open(sys.argv[1])).values():
    for row in rows:
        tag = row["name"]
        folder = Path(sys.argv[2]) / tag
        frames = [folder / f"{tag}-{i:03d}.png" for i in range(row["frames"])]
        if len({png(f, (960, 540)) for f in frames}) != len(frames): raise SystemExit(tag)
PY
python3 -B "$raw/tools/woodland/audit/charcheck.py" --out "$run/work/char" --game "$raw"
cp "$run/work/char/charcheck.json" "$out/"
```

5. D의 식생·먹선·안개 또는 건물 재질을 바꿀 때는 [빠른 이탈 검사](../../../../tests/vistas15/leave_d.gd)를 추가한다. [건축물](../../../../art/shared/season/built.gd)은 공통 숲의 `built` 또는 D의 `mist_settled`를 기다린다. `Built.settle`이 거짓이면 후속 식재와 채색을 멈춘다.

```bash
python3 "$qa" drive "$run" tests/vistas15/leave_d.gd
```

`D_EXIT detached=true children=0`과 0·1·4틱 각각의 `freed=true`를 확인한다. 4틱의 `planted`는 양수여야 한다. `originals`는 `SPRING + PAINTS`에서 읽은 공유 원본 수다. 재질의 셰이더·다음 패스·골안개·사이트·봄 설정이 달라지면 반려한다. 이 검사는 타이틀로 빠르게 복귀한다. D→E의 실제 색 번짐은 [게임 카메라](../../saejae-integration-qa/features/camera.md)로 두 맵을 같은 프로세스에서 연 뒤 확인한다.

## Gotchas

- **바꾼 하늘과 소나무.** 계절 코드는 `Sky`의 자식을 직접 찾지 않고 [air.gd](../../../../art/shared/season/air.gd)의 `Air.new(stage)`로 연다. `art/<맵>/Sky.tscn`이 있으면 `ours`가 거짓이라 환경, 해, 보조광, 먼 산을 고치지 않고 해의 방향과 그림자 거리만 읽는다. `art/<맵>/<소나무 id>.tscn`이 있으면 그 자리는 `grove.gd`의 `given`에 들어가 숲이 비운다. [교체 규약](../../../../docs/replacement.md#사계절-그림을-적용하기-전-확인할-경계)에 남는 한계가 있다. 소나무 밑에는 원래 나무로 구운 그늘이 남고, G~O의 땅빛은 바꾼 해를 따르지 않는다. 이 경계나 하늘을 만지는 코드를 고치면 철마다 한 맵을 돌린다.

```bash
python3 "$qa" drive "$run" tests/season/boundary.gd adgkm
python3 "$qa" drive "$run" tests/season/boundary.gd adgkm --bare
```

- [구름 붓결](../../../../art/shared/season/cloud_brush.gdshaderinc)을 바꾸면 [15개 맵 하늘 촬영표](../../../../tests/vistas15/sky.json)를 [같은 순서로](../../../../docs/sky-brush/README.md#같은-구도-다시-찍기) 수정 전후에 찍고 능선 위 흰 띠를 확인한다. 카메라를 돌릴 때 화면에 붙는 무늬도 별도로 확인한다. 겨울 [frost.gd](../../../../art/shared/season/frost/frost.gd)의 `_over`가 [한낮 셰이더](../../../../art/d/looks/light/summer.gdshader)의 `void sky(){`와 공백 네 칸 뒤 `COLOR = col`을 찾아 눈구름을 넣는다. 이 두 줄을 고칠 때는 M과 O의 눈구름도 대조한다.
- J~O의 `check_mount`는 기도굴의 `Skin/Mountainside`에만 지형의 절벽 재질을 요구한다. `Granite/Rock`은 화강암 안료와 결, 바닥·선반·초·불꽃·반사광은 [굴 전용 외형](../../../../grotto/skin.gd)과 [촛불](../../../../grotto/candles.gd)을 따른다. L의 `Pieces/l_gwan`에는 물리 석축이 있고 보이는 네 석재 부위는 `Props/BOSS/Skin/Tower`에 있다. 공용 재질이나 경로를 바꾸면 [결함 대조 검사](../../saejae-skill-maintenance/SKILL.md)로 정상·누락 양쪽을 확인한다.

- 기본 여섯 장면은 D·I·H·J·L·O에서 각 36장이다. 새 표본 이름은 촬영 반복문에도 넣는다. `DAYS`의 앞 맵 끝과 다음 맵 첫 값을 맞추고, 기도굴 안에는 낙화가 드는지 살핀다. `charcheck.py`가 실패하면 `work/char`의 보고서·로그부터 보존한다.
- 주홍 불티는 검은 붓획에 붙고 숯마다 다른 시점에 밝아졌다 식어야 한다. 세로 줄이나 떠다니는 불점, 밝은 바위를 덮는 잔광은 반려한다. 움직임 검사는 [보행](movement.md)에서 다시 본다.
