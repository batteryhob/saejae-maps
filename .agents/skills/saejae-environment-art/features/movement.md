# 발밑의 풀과 걷는 동안의 거리 전환

## Sub-features

- [StreamGrid](../../../../art/shared/stream_grid.gd)는 성목의 밑동과 플레이어 사이 수평 거리를 쓴다. 접근할 때 28·44 m에 그루별 0~4 m를 더하고 물러날 때는 4 m 더 유지한다. 반면 [관목](../../../../art/shared/shrubs/thicket.gd)의 `REACH`는 눈에서 16·38·132 m다.
- 바람은 [wind.gdshaderinc](../../../../art/shared/season/wind.gdshaderinc) 하나다. 바람머리 `sw_gust`가 `SW_WAY` 쪽으로 초속 `SW_PACE` m로 건너가고 풀·관목은 `sw_carry`, 가지는 `sw_bough`, 땅과 억새의 밝은 물결은 `sw_sheen`, 물낯은 `ss_ruffle`, 꽃잎·낙엽·비·눈은 같은 방향을 읽는다. 맵별 세기와 재질 연결은 [wind.gd](../../../../art/shared/season/wind.gd)의 `FORCE`와 `dress`다. 새 맵은 `FORCE`에 한 값을 더한다.
- 풀은 10 m 칸과 0.6 m 경계 여유를 둔다. [D](../../../../art/d/field.gd)의 근·중경 후보는 1,102·216개다. 공통 `_meadow`의 근경은 B·C 495개, 나머지 568개이고 중경은 `StreamGrid.meadow_prefix`로 97·111개를 쓴다. 걸러진 포기와 한 포기에 든 잎 수를 구별한다.
- 풀의 칸은 [StreamAhead](../../../../art/shared/stream_ahead.gd)가 걷는 동안 감춘 채 나눠 짓고, 경계를 넘는 프레임에 교체한다. 준비가 늦은 칸은 그 프레임에 마저 지어 빈 곳을 남기지 않는다. 보이는 시점과 내용은 한 번에 지을 때와 같다. 물러난 칸은 두 칸 거리까지 보관한다. 경계를 연속으로 넘으면 회수가 한 번 밀릴 수 있다. 순간 이동과 `_process(0.0)`은 그 자리에서 짓고 푼다.

## How to get to it (user POV)

E 안쪽 길에서 벚나무를 옆에 두고 접근·후퇴·제자리 회전을 반복한다. D 폭포 발치, H의 숲과 물가에서는 돌을 끼고 뛰며 낮게 돌아본다. 발목을 가리는 풀, 꽃과 고사리가 돌을 뚫는지, 풀밭이 원형으로 비는지, 줄기·수관이 한꺼번에 교체되는지 본다. 같은 장면에서 멈췄을 때와 움직일 때를 비교한다.

## Driving it with Godot

1. [공통 숲](../../../../art/shared/season/grove.gd)의 `_meadow`가 부르는 `plot`·`_pick`·`_weed`와 D의 `open`·`till`에서 씨앗, 근·중경 공통 후보 앞부분과 난수 소비 순서를 지킨다. 한 칸의 내용이 자리와 정밀도 말고 다른 것(걸은 길, 시각, 이웃 칸)에 기대면 미리 지은 칸이 달라진다. 고친 뒤 [나눠 짓기 검사](../../../../tests/season/stream.gd)를 돌린다. `_reserve`의 빨강은 길 가운데, 초록은 높은 형태 제한, 파랑은 공터의 풀 제외, 알파는 마른 골의 키 제한이다. `_shelter`와 `_spring_herb`, 여름 [SummerFloor.herb](../../../../art/shared/season/summer_floor.gd)를 따라 그늘의 고사리·비비추와 볕의 원추리 색 덩어리를 가른다. 추가 포기만 `detail_starts` 이후에 둔다.
2. A~F의 `clearance.json`과 G~O의 [Footing](../../../../art/shared/season/footing.gd) 장애물·돌 반경을 확인한다. 물가와 건물 제외, `clearance.meadow`, `footprint.clear`, `_shade_under`가 최종 포기와 일치해야 한다. [near_fade](../../../../art/shared/season/near_fade.gdshaderinc)의 `brush_aside`는 뿌리를 고정하고 포기를 굽힌다. 바람에는 `sw_lay`가 줄기의 길이를 지키며 눕힌다. 옆으로 밀기만 하면 이삭이 두 배 넘게 늘어난다. 풀 주변을 화면 좌표로 도려내지 않는다.
3. [전수 조사](../../../../docs/nature/census.md)는 같은 범위로 변경 전후에 실행한다. 종료 1은 `gaps.csv` 좌표를 직접 검토해야 한다. 종료 2, 누락된 맵, 집계 오류가 있으면 검사부터 복구한다. 게임 복사본과 대용량 원자료는 `work`에 남긴다. 새 보충 식생은 그물별 `catalog`를 등록한다. [분류 회귀 검사](../../../../tools/woodland/audit/test_census.py)에서 산불과 건물 바닥, 바위 회피로 옮긴 좌표가 구별되는지 확인한다. `rows.gone`과 `rows.unexpected`는 각각 있어야 할 자리의 누락과 비워야 할 자리의 잔존이다.

```bash
opts=()
if [[ "$pass" == after ]]; then opts=(--before "$before/evidence/before/count/census.json"); fi
count="$run/work/count"
rc=0
python3 -B "$raw/tools/woodland/audit/census.py" --game "$raw" --out "$count" \
  --maps "$maps" --keep "${opts[@]}" || rc=$?
mkdir "$out/count"
cp "$count"/{census.json,summary.md,gaps.csv} "$out/count/"
python3 - "$out/count/census.json" "$maps" "$rc" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
if data["failed"] or set(data["maps"]) != set(sys.argv[2]) or int(sys.argv[3]) not in (0,1):
    raise SystemExit("집계 실패")
if int(sys.argv[3]): print("직접 검토 필요", sys.argv[1])
PY
```

4. [실제 카메라 입력](../../../../tools/woodland/weather/measure.gd)은 E 한 구간의 예다. 수정 전후 같은 ID를 지정한다. 경로 목록은 첫 실행에서 보존한다. [기본 검증](../../saejae-level-review/scripts/seasonal_play.py)의 `motion`은 `e-walk` 1초 15장, 접지 60틱·이동 2~6 m를 확인한다. 기본 입력은 전후에 같은 파일을 쓴다. 경로마다 플레이어·카메라 기록과 발 디딤을 대조한다. 교체 거리를 넘나드는 입력은 `route.json`에 추가하고 `shots.json`에도 같은 이름과 프레임 번호를 넣는다.

```bash
cases="$before/evidence/walk-input"
if [[ "$pass" == before && ! -d "$cases" ]]; then
  mkdir "$cases"
  cp docs/seasons/cases/{route,shots}.json "$cases/"
fi
id=e
move="$out/motion/$id"
mkdir -p "$move"
saejae_art_gl "$move.log" --resolution 768x432 \
  --script res://tools/woodland/weather/measure.gd -- "$id" "$move" \
  "$cases/route.json" record "$cases/shots.json"
grep '^PRODUCTION CAMERA ' "$move.log"
grep '^END ' "$move.log"
python3 -B - "$cases/shots.json" "$id" "$move" "$shrubs" "$before/evidence/before/motion" "$pass" <<'PY'
from pathlib import Path
import json, sys
folder = Path(sys.argv[3])
sys.path.insert(0, str(Path(sys.argv[4]).parent))
from seasonal_play import motion
current = motion(folder.parent, sys.argv[2])
if sys.argv[6] == "after":
    baseline = motion(Path(sys.argv[5]), sys.argv[2])
    if baseline[:2] != current[:2]:
        raise SystemExit("보행 좌표·카메라·발 디딤 변화")
route = {k:v for k,v in json.load(open(sys.argv[1])).items() if k.startswith(sys.argv[2])}
for key, frames in route.items():
    if not frames or not (folder / (key+".steps")).is_file(): raise SystemExit(key)
wanted = {f"{k}-{i:03d}.png" for k,v in route.items() for i in v}
if not wanted or wanted != {p.name for p in folder.glob("*.png") if p.stat().st_size}:
    raise SystemExit("보행 프레임 누락")
PY
```

5. `.jsonl`의 플레이어·카메라 위치와 접지, `.steps`의 발 디딤 시각, 연속 PNG와 `DRAW` 로그로 교체 시점을 대조한다. `END`의 실제 이동 거리와 접지 틱이 의도에 맞는지 확인한다.
6. [배치 검사](stands.md)에서 고정 소나무가 표시된 K를 재현하려면 4단계의 `id=e`에서 잠시 멈춘다. 변경 전 사본의 `$cases/route.json` 배열에 아래 두 행을 한 번만 추가하고 `shots.json`의 같은 두 이름에 각각 0~29의 정수 배열을 둔다. 전후 모두 `id=k`로 기본 `k-walk`까지 함께 실행한다. 두 추가 구간은 각 2초다. 마당에서 나무 옆 8 m와 길의 8 m를 지나며 카메라를 돌린다. `END` 앞의 두 값 30·30, 접지 120틱, 목표까지의 남은 거리와 회전 중 인물 가림을 확인한다. 기본 한 경로가 통과해도 추가 구간은 따로 판정한다.

```json
[
  ["k-pine-pad", -25, -209, -25, -217, 30, -32, -12, -6, 2],
  ["k-pine-eye", 92.8, 41.55, 92.8, 33.55, 25, 92, -30, -30, 2]
]
```

`k-pine-eye.jsonl`의 세 번째 필드가 실제 카메라의 월드 좌표다. `shared-sight.txt`의 `PINE 100.5 38.5 … camera` 행에서 `at` 뒤의 점과 가장 가까운 프레임을 찾는다. 기준판은 12번 프레임이 약 14 cm까지 다가갔다. 플레이어 발이 목표에 닿아도 카메라가 다른 쪽을 지나면 해당 잎의 가림은 미확인이다. 지형과 표식이 달라지면 새 위치에서 다시 잰다.

## Gotchas

- `measure.gd`는 같은 이름의 프레임을 건너뛴다. 새 폴더에 실제 프레임이 있는지 확인한다. 짧은 표본으로 멀리서의 교체를 보지 못하면 거리를 가로질러 왕복하는 입력을 추가한다.
- 수관이 찌그러지면 `clearance.gd` 변환과 원본 세 그물을 따로 대조한다. 밑동만 어긋나면 `rooting.gd`가 재질에 건 땅과 `rooting.gdshaderinc`를 본다. 칸 전체가 바뀌면 `stream_trees`와 `_stream_tiles`, `StreamAhead`의 `take`를 확인한다. 미세한 떨림은 원본 PNG와 인코딩 영상을 먼저 분리하고 [붓결](brush.md)의 밉맵과 실루엣을 본다. 고정 틱 캡처 시간은 실제 기기 프레임 성능에서 제외한다.
