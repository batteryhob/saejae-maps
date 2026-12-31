# 새 맵에 철과 빛을 입히고 진행 순서로 보기

## Sub-features

[교체 규약](../../../../docs/replacement.md)에 맞춰 `art/<맵>/ground.tscn`의 `GroundArt`에 [ground.gd](../../../../art/shared/ground.gd)를 붙인다. `src/view/blockout.gd`의 `dress → _skin → _wear`에서 지면 자식 `Skin`이 되고 원래 면을 `Surface`로 받는다. `metadata/saejae_season`과 아래 자식 연결을 함께 맞춘다. 기존 `Shrines`와 건축 연결은 보존한다.

## How to get to it (user POV)

타이틀에서 해당 스테이지를 골라 낮은 문과 중턱, 높은 문에서 같은 종류의 피사체를 본다. 다음 맵으로 넘어갔다가 거슬러 내려온다. 길의 모서리와 낮은 풀, 앞산과 뒷산의 간격이 계속 읽히는지 확인한다.

|진행과 메타데이터|현장에서 구별할 것|실제 연결|
|---|---|---|
|A~C `thaw`|잔설이 줄고 밤에서 새벽으로 밝아진다|새벽 `FirstLight`, `firstlight/firstlight.gd`의 `PLACE`, `dawn.gd`|
|D~F `spring`|길가의 꽃, 수관의 꽃, 날리는 꽃잎과 지면 낙화를 각각 본다|`Blossom.grove`는 D만 `../Dressing`, E·F는 `../SeasonStudy`|
|G~I `summer`|흐림에서 부슬비와 폭우로 이어진다. 젖은 길과 폭포는 구분된다|`Monsoon`, `monsoon/monsoon.gd`의 높이별 `DAYS`와 `wet.gd`|
|J~L `autumn`|노을과 억새에서 K 중턱의 탄 숲, L 한쪽 사면의 잔불까지 본다|`dusk/dusk.gd`의 `REEDS`, `burn.gd`, `coals.gdshaderinc`|
|M~O `winter`|쌓인 눈과 내리는 눈이 함께 늘고 설면에 바위와 마른 풀이 남는다|`frost/frost.gd`의 `RISE`·`SNOW`, `Flurry`|

## Driving it with Godot

1. [공통 경로](../../../../art/shared/season/grove.gd)는 `SeasonStudy`가 `stage.playable`을 기다린다. 새 ID는 잔설 `PHASE`, 공기 `FROST`, 해당할 때만 `AUTUMN`·`WINTER`·`SummerFloor.GRASS`·[수계 표](water.md)를 설정한다. D는 [Dressing](../../../../art/d/field.gd)의 `apply_style`과 `site/`를 확인한다. [배치 장부](stands.md) 누락이나 맵 이름 불일치, `Unsupported study host`는 실제 실패다.
2. [turn.gd](../../../../art/shared/season/turn.gd)의 `relight`가 한낮 셰이더를 계절별로 복사한다. `BRUSH`, `WATER`, `LAND`, `PAINTS`가 찾는 include와 전처리기 줄바꿈을 지킨다. `_surfaces`부터 `Vale.dress_tree`까지 새 재질이 같은 빛을 받는지 점검한다.
3. [nine.gd](../../../../tools/woodland/audit/nine.gd)의 `WALK`, `FOREST`, `HIGH`와 `SEASONS`, `scope`, 물길 목록을 대조한다. 현재 A~O는 총 24경로다. 새 ID는 입구 밖 보행, 시야가 다른 두 번째 경로, 해당 계절의 동작 표본과 조사 범위를 추가한다.
4. 아래는 [계절 동작](../../../../tools/woodland/audit/season_clips.gd)을 같은 위치에서 다시 찍는다. 저장된 목록에서 위치만 얻고 실제 화면은 현재 판에서 만든다. 가을은 [탄 숲 조사](../../../../docs/nature/charcheck.md)도 실행한다.

```bash
python3 - "$out/air.json" <<'PY'
import json, sys
from pathlib import Path
book = {}
for row in json.loads(Path("docs/seasons/checks/season-clips.json").read_text())["shots"]:
    book.setdefault(row["map"], []).append(row["view"])
Path(sys.argv[1]).write_text(json.dumps(book))
PY
for tag in petals rain mist maple embers snow; do
  XDG_DATA_HOME="$run/work/air-$tag" "${gl[@]}" --resolution 960x540 \
    --script res://tools/woodland/audit/season_clips.gd -- "$out/air.json" "$out/$tag" "$tag" \
    >"$out/$tag.log" 2>&1 && grep '^SHOT ' "$out/$tag.log" || break
done
python3 -B tools/woodland/audit/charcheck.py --out "$out/char" --game .
```

## Gotchas

- 여섯 로그에 실제 프레임이 있는지 확인한다. 예전 촬영 목록에 새 맵이 자동으로 들지 않는다. `DAYS`의 앞 맵 끝과 다음 맵 첫 값을 맞추고, 기도굴 안에는 낙화가 드는지 살핀다.
- 주홍 불티는 검은 붓획에 붙고 숯마다 다른 시점에 밝아졌다 식어야 한다. 세로 줄이나 떠다니는 불점, 밝은 바위를 덮는 잔광은 반려한다. 움직임 검사는 [보행](movement.md)에서 다시 본다.
