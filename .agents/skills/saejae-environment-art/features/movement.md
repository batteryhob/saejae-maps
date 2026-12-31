# 발밑의 풀과 걷는 동안의 거리 전환

## Sub-features

- [StreamGrid](../../../../art/shared/stream_grid.gd)는 성목의 밑동과 플레이어 사이 수평 거리를 쓴다. 접근할 때 28·44 m에 그루별 0~4 m를 더하고 물러날 때는 4 m 더 유지한다. 반면 [관목](../../../../art/shared/shrubs/thicket.gd)의 `REACH`는 눈에서 16·38·132 m다.
- 풀은 10 m 칸과 0.6 m 경계 여유를 둔다. `NEAR_SAMPLES=1102`, `MID_SAMPLES=216`은 후보 수다. 걸러진 포기와 한 포기에 든 잎 수를 구별한다.

## How to get to it (user POV)

E 안쪽 길에서 벚나무를 옆에 두고 접근·후퇴·제자리 회전을 반복한다. D 폭포 발치, H의 숲과 물가에서는 돌을 끼고 뛰며 낮게 돌아본다. 발목을 가리는 풀, 꽃과 고사리가 돌을 뚫는지, 풀밭이 원형으로 비는지, 줄기·수관이 한꺼번에 교체되는지 본다. 같은 장면에서 멈췄을 때와 움직일 때를 비교한다.

## Driving it with Godot

1. [공통 숲](../../../../art/shared/season/grove.gd)의 `_meadow`에서 씨앗, 근·중경 공통 후보 앞부분과 난수 소비 순서를 지킨다. `_reserve`의 빨강은 길 가운데, 초록은 높은 형태 제한, 파랑은 공터의 풀 제외, 알파는 마른 골의 키 제한이다. `_shelter`와 `_spring_herb`, 여름 [SummerFloor.herb](../../../../art/shared/season/summer_floor.gd)를 따라 그늘의 고사리·비비추와 볕의 원추리 색 덩어리를 가른다. 추가 포기만 `detail_starts` 이후에 둔다.
2. A~F의 `clearance.json`과 G~O의 [Footing](../../../../art/shared/season/footing.gd) 장애물·돌 반경을 확인한다. 물가와 건물 제외, `clearance.meadow`, `footprint.clear`, `_shade_under`가 최종 포기와 일치해야 한다. [near_fade](../../../../art/shared/season/near_fade.gdshaderinc)의 `brush_aside`는 뿌리를 고정하고 포기를 굽힌다. 풀 주변을 화면 좌표로 도려내지 않는다.
3. 같은 실행판의 식생과 실제 보행을 따로 남긴다. 아래 예시는 E 한 구간이다. 변경 전후에 같은 명령을 실행한다. `census.py`의 원자료는 큼직하므로 맵 범위를 먼저 지정한다.

```bash
python3 -B tools/woodland/audit/census.py --game . --out "$out/count" --maps "$maps" --keep
cases="$PWD/docs/seasons/cases"
id=e
mkdir "$out/move-$id" &&
XDG_DATA_HOME="$run/work/move-$id" "${gl[@]}" --resolution 768x432 \
  --script res://tools/woodland/weather/measure.gd -- "$id" "$out/move-$id" \
  "$cases/route.json" record "$cases/shots.json" >"$out/move-$id.log" 2>&1 &&
grep -E '^(PRODUCTION CAMERA|DRAW )' "$out/move-$id.log"
```

4. 변경 후 조사에는 `--before "$before/evidence/before/count/census.json"`을 붙인다. [전수 조사](../../../../docs/nature/census.md)의 종료 1은 좌표를 직접 검토하고 2는 집계 실패로 다시 실행한다. 실제 생긴 포기 수, 공백, 시야와 장부가 갈리는 까닭을 적는다. `.steps`, 연속 PNG와 `DRAW` 로그로 입력과 교체 시점을 대조한다.

## Gotchas

- `measure.gd`는 같은 이름의 프레임을 건너뛴다. 새 폴더에 실제 프레임이 있는지 확인한다. 짧은 표본으로 멀리서의 교체를 보지 못하면 거리를 가로질러 왕복하는 입력을 추가한다.
- 수관이 찌그러지면 `root_fit.gd`, `clearance.gd` 변환과 원본 세 그물을 따로 대조한다. 칸 전체가 바뀌면 `stream_trees`와 `_stream_tiles`를 확인한다. 미세한 떨림은 원본 PNG와 인코딩 영상을 먼저 분리하고 [붓결](brush.md)의 밉맵과 실루엣을 본다. 고정 틱 캡처 시간은 실제 기기 프레임 성능에서 제외한다.
