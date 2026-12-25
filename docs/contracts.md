# 1스테이지 구현 계약

독립된 탐험맵 A, B, C를 여러 작업자가 동시에 구현할 때 따르는 규격이다. 배치는 `docs/map-a.md`, `docs/map-b.md`, `docs/map-c.md`가 정한다. `[가설]`은 계산이나 설계 판단으로 정한 시작값이며 측정값이 아니다.

## 1. 데이터, 조각, 표현을 섞지 않는다
|층|담는 것|있는 곳|
|---|---|---|
|데이터|id, 좌표, 고도, 연결|`maps/<map>_data.gd`의 `const DATA`|
|조각|충돌, 판정, 상태|실행할 때 만드는 `Pieces/<id>`, `Props/<id>`, `Player`. 모두 그룹 `piece`, meta `id`와 `kind`|
|표현|메시, 재질, 빛, 포즈, 글자|조각마다 하나인 자식 `Skin`, 맵의 `Sky`와 `Hud`, 오토로드 `Veil`|

- 표현은 앞의 두 층을 읽기만 하고, 앞의 두 층은 표현을 참조하지 않는다. `Skin`, `Sky`, `Hud`를 모두 지워도 같은 입력은 같은 결과를 낸다.
- 기본 `Skin`은 충돌 면에서 뽑은 무채색 메시다. 걷는 면, 막힌 사면, 잡히는 벽, 젖은 벽을 명도로만 구분한다. 질감, 색, 장식은 넣지 않는다.
- 아트는 `res://art/<map>/<id>.tscn`으로 넣는다. 파일이 있는 id만 `Skin`이 바뀌고 나머지는 그레이박스로 남는다. 장면 루트에 `on_state(state: String)`가 있으면 조각의 상태를 받는다.
- 충돌까지 바꿀 때는 `res://pieces/<map>/<id>.tscn`을 넣는다. `map_root.gd`가 빌더 대신 그 장면을 쓴다. id, 레이어, meta는 그대로 둔다. `art/`와 `pieces/`는 지금 만들지 않는다.

## 2. 파일마다 작성자는 하나다
|담당|파일|결정권|완료 증거|
|---|---|---|---|
|MAP-A, MAP-B, MAP-C|`maps/a.tscn`, `maps/a_data.gd`, `docs/map-a.md`. B와 C도 같은 규칙|배치, 고도, id|검사 오류 0건. `routes`와 `beats`를 입력만으로 재현|
|GROUND|`src/geo/ground.gd`, `src/schema.gd`|지면 높이와 충돌, 데이터 검사|`height()`와 아래로 쏜 레이의 차이 5 cm 이하|
|ROCK|`src/geo/wall.gd`, `src/geo/solids.gd`|벽, 지물, 다리의 충돌|벽면과 접합부에 레이가 빠지는 틈 없음. 모든 돌출부에 캡슐이 선다|
|PLAYER|`src/player/player.gd`, `camera.gd`, `pose.gd`|이동, 등반, 카메라, 손발|벽에서 정지, 상하좌우, 사선, 이탈, 정상 진입, 하강을 입력만으로 수행|
|JOURNEY|`project.godot`, `main.tscn`, `src/main.gd`, `src/journey.gd`, `src/map_root.gd`, `src/props/*.gd`|입력 맵, 레이어 이름, 전환, 저장, 상호작용, 안개 계산, 통합 부팅|A, B, C를 왕복하고 저장을 복원한 뒤 상태가 같음|
|VIEW|`src/view/blockout.gd`, `hud.gd`, `atlas.gd`, `veil.gd`|그레이박스, HUD, 지도 그리기, 마우스 모드, 일시정지|표현을 지운 실행과 플레이 결과가 같음|

`qa/**`와 `README.md`는 Codex가 쓴다. 남의 파일은 고치지 않고 필요한 변경을 보고에 적는다. 다른 파일이 오기 전에는 `Saejae/`를 저장소 밖의 임시 작업 폴더에 복사하고, 없는 파일을 대역으로 채워 4절의 시험 맵 `x`로 확인한다.

## 3. 편집기 캐시 없이 부팅한다
- 엔진은 Godot 4.7.2다. `project.godot`에 렌더러 `gl_compatibility`, `physics/3d/physics_engine="Jolt Physics"`, 물리 60 Hz를 적는다. 애드온은 없다.
- `class_name`, `uid://`, `@tool`을 쓰지 않는다. `const Ground := preload("res://src/geo/ground.gd")`처럼 경로로 부른다. 의존은 `map_root.gd`에서 아래로만 두고, 하위 파일은 `setup()`으로 참조를 받는다.
- 임포트가 필요한 파일은 `.godot/`가 없으면 `load()`에 실패한다. 글꼴은 `FontFile.new()`의 `load_dynamic_font("res://fonts/NanumGothic-Bold.ttf")`로 읽는다. 텍스처와 모델 파일은 쓰지 않는다.
- 오토로드는 `Journey`(`src/journey.gd`)와 `Veil`(`src/view/veil.gd`)이다. 코드에서는 `get_node(^"/root/Journey")`로 찾는다. 전역 이름으로 쓰면 `-s` 검사 스크립트가 그 파일을 preload할 때 컴파일에 실패할 수 있다.
- 입력은 `_physics_process`에서 `Input` 조회로 읽는다. 검사에 쓰는 `Input.action_press()`는 `_input()`을 부르지 않는다. 마우스 이동만 이벤트로 받는다.
- 장면 파일은 `main.tscn`과 맵 세 개뿐이다. 맵 장면에는 `script = map_root.gd`, `data_script = <map>_data.gd`인 Node3D 루트 하나만 둔다. 데이터는 `data_script.get_script_constant_map()["DATA"]`로 읽는다.
- `godot --path Saejae`는 이어하기와 새로 시작이 있는 제목 화면을 연다. `godot --path Saejae res://maps/b.tscn`은 맵만 연다. 뒤에 `-- --entry=BC`를 붙이면 그 자리에서 시작한다. 맵만 열어도 출입구로 다른 맵에 간다.

## 4. 맵 데이터
- 맵마다 원점이 따로 있다. 단위는 m와 도다. x는 동쪽, z는 남쪽, y는 고도다. `yaw` 0은 북쪽(-z)이고 양수는 서쪽으로 돈다. 왼쪽과 오른쪽은 점을 적은 순서대로 걸을 때의 방향이다.
- id는 `a_`, `b_`, `c_`로 시작한다. 예외는 `start`, `AB`, `BC`, `BOSS`다. 저장과 아트가 id를 쓰므로 한번 넘긴 id는 바꾸지 않는다. `why`는 `docs/map-<map>.md` 근거 표의 결정 ID이며 ridges, floors, walls, arenas, beats에 반드시 쓴다.
- 아래 `x`는 구조를 확인하는 시험 맵이다. 실제 배치의 출발점으로 쓰지 않는다. `gate`와 `npc`의 필드는 props 표에 있다.

> **예제 검사 결과 · 인계 보류.** 예제 x는 출시 대상 A·B·C와 무관한 데이터 형식 견본이다. 2026-12-25 검수에서 필드 형식은 맞았지만 지형을 생성한 다음 네 건의 오류가 발생했다. x_f1과 x_f3의 높이가 1.5 m 다른 곳에서 간격이 2.9 m였고, 양쪽 경로에서 각각 검출했다. x_f3과 x_f2의 고도차 9.9 m 구간에서도 간격이 2.6 m였다. 외곽 가장자리 (x −104, z −32)에도 보행으로 연결되는 격자가 있었다. 잘못된 배치를 잡는 회귀 검사에만 이 결과를 사용한다.


```gdscript
const DATA := {
	"map": "x", "title": "시험 맵", "default_entry": "start",  # title은 임시 표시명
	"bounds": Rect2(-105, -190, 200, 250),  # x, z, 너비, 깊이. 360,000 m² 이하. 바깥 20 m는 걸어서 닿지 않는다
	"base_y": 9.0, "kill_y": -30.0, "rough": 1.5,  # 능선이 없는 곳의 고도, 낙하 복귀 고도, floor 밖 요철 진폭 0~3
	"ridges": [  # pts: [x, 능선 고도, z, 왼쪽 경사, 오른쪽 경사]
		{"id": "x_r1", "why": "X-1", "pts": [[-84, 92, 40, 48, 57], [-78, 118, -40, 50, 54], [-52, 132, -150, 46, 58]]},
		{"id": "x_r2", "why": "X-1", "pts": [[70, 84, 45, 56, 48], [58, 108, -30, 55, 47], [76, 126, -120, 58, 50]]},
		{"id": "x_r3", "why": "X-1", "pts": [[-40, 112, -140, 46, 56], [10, 118, -130, 50, 54], [56, 120, -142, 47, 57]]}],
	"floors": [  # pts: [x, y, z, 왼쪽 폭, 오른쪽 폭, 왼쪽 사면, 오른쪽 사면]. kind는 trail, stream, gully, shelf, pad. pad만 모양이 다르고 나머지는 명도와 지도 표시용이다
		{"id": "x_f1", "kind": "trail", "why": "X-2", "pts": [[10, 4, 34, 3, 2.5, 57, 66], [-9, 8, -10, 2, 3.5, 20, 60], [3, 14, -52, 3, 4, 64, 70]]},
		{"id": "x_f2", "kind": "shelf", "why": "X-5", "pts": [[3, 66, -106, 3, 3, 60, 74], [-26, 70, -120, 2.5, 2.5, 63, 71], [-57, 60, -98, 2, 3, 70, 62], [-62, 45, -62, 2.5, 2, 58, 72], [-48, 30, -30, 2, 2.5, 66, 61], [-27, 17, -13, 3, 2, 60, 64]]},
		{"id": "x_f3", "kind": "stream", "why": "X-2", "pts": [[-20, 9, -30, 2.5, 2, 60, 64], [-19, 6.5, -11, 2, 2.5, 62, 58], [-9, 4.6, 14, 2, 2.5, 57, 60], [6, 4, 33, 2.5, 2, 56, 56]]},
		{"id": "x_f4", "kind": "trail", "why": "X-6", "pts": [[-26, 70, -120, 2.5, 2.5, 62, 68], [-42, 76, -143, 2.5, 3, 70, 58], [-52, 79, -160, 3, 3, 64, 66]]},
		# pad의 y는 꼭짓점 평균 위치의 고도, tilt는 (dy/dx, dy/dz), poly는 [x, z, 사면]
		{"id": "x_p1", "kind": "pad", "why": "X-3", "y": 15.1, "tilt": Vector2(0.02, -0.05), "poly": [[-17, -54, 62], [14, -50, 58], [21, -70, 71], [19, -92, 75], [3, -97, 75], [-14, -94, 75], [-20, -74, 66]]}],
	"walls": [{"id": "x_w1", "why": "X-4", "apron": 6.0, "line": [[-14, -95, 15.8, 62], [3, -99, 16.1, 66], [21, -93, 16.2, 64]],  # apron은 벽 앞 평지 폭 3~12. line: [x, z, 발치 y, 꼭대기 y]
		"relief": [{"id": "x_w1_p1", "kind": "cone", "u": 9.0, "y": 31.0, "out": 2.0, "half": 1.5, "root": 5.5}, {"id": "x_w1_p2", "kind": "fan", "u": 24.0, "y": 44.0, "out": 2.4, "half": 4.0, "root": 7.0},
			{"id": "x_w1_p3", "kind": "cone", "u": 7.0, "y": 48.5, "out": 1.8, "half": 1.4, "root": 5.0}, {"id": "x_w1_p4", "kind": "cone", "u": 3.5, "y": 37.0, "out": 1.6, "half": 1.3, "root": 4.5},
			{"id": "x_w1_r1", "kind": "rib", "u": 31.0, "y0": 24.0, "y1": 54.0, "out": 3.0, "half": 2.5}],
		"slick": [{"id": "x_w1_s1", "poly": [Vector2(12, 36), Vector2(19, 38), Vector2(18, 60), Vector2(13, 57)]}],  # (u, y)
		"ways": [["x_w1_p1", Vector2(20, 34.5), "x_w1_p2", "rim"], ["x_w1_p1", "x_w1_p3", "rim"], ["x_w1_p4"]]}],
	"solids": [  # at: [x, 바닥 y, z, yaw], size: 폭, 높이, 깊이. kind는 boulder, pine, house, cave. 굴과 집은 floor 위에 놓고 yaw는 입구 방향이다
		{"id": "x_rock1", "kind": "boulder", "size": Vector3(4, 3, 3.5), "at": [[13, 14.0, -57, 20]]}, {"id": "x_cave", "kind": "cave", "size": Vector3(5, 4, 5), "at": [[-16.5, 14.8, -76, -90]]}],
	"links": [{"id": "x_l1", "from": Vector3(-27, 17, -13), "to": Vector3(-9.5, 8.1, -9), "w": 1.6, "open": false}],  # 걷는 다리. from과 to는 윗면 양 끝의 중심, 32° 이하. false면 레버로 열 때까지 map_root가 충돌과 표시를 끈다
	"arenas": [{"id": "x_a1", "why": "X-3", "floor": "x_p1", "center": Vector3(1, 14.8, -70), "clear": 14.0, "exits": ["x_f1", "x_w1"]}],  # 반경 clear 안에는 불과 표적만 둔다
	"props": [  # 공통: id, kind, pos, yaw(생략하면 0)
		{"id": "start", "kind": "start", "pos": Vector3(9, 4.5, 28), "yaw": 25}, {"id": "AB", "kind": "portal", "pos": Vector3(-42, 76, -143), "yaw": 35, "to": "b", "w": 6.0},
		{"id": "x_prayer", "kind": "prayer", "pos": Vector3(-16, 14.8, -76), "yaw": 90}, {"id": "x_plinth", "kind": "plinth", "pos": Vector3(-13.5, 14.5, -69), "yaw": 90},
		{"id": "x_stone1", "kind": "stone", "pos": Vector3(-60, 45, -61)}, {"id": "x_loot1", "kind": "loot", "pos": "x_w1_p3", "item": "sansam"}, {"id": "x_fire1", "kind": "fire", "pos": Vector3(1, 14.8, -70), "arena": "x_a1"},
		{"id": "x_dummy1", "kind": "dummy", "pos": Vector3(-1, 15.1, -76), "arena": "x_a1"}, {"id": "x_dummy2", "kind": "dummy", "pos": Vector3(4, 15.1, -75.5), "arena": "x_a1"},
		{"id": "x_fox1", "kind": "fox", "pos": Vector3(-20, 8.2, -24), "reveals": ["x_loot1"]}, {"id": "x_lever1", "kind": "lever", "pos": Vector3(-28, 17.9, -15), "link": "x_l1"}, {"id": "x_hint1", "kind": "hint", "pos": Vector3(0, 15.7, -89), "r": 5.0, "text": "{look_up}로 벽 위를 살피고 솟은 바위를 골라 오르세요."}],
	"routes": [{"id": "x_main", "kind": "main", "via": ["start", "x_f1", "x_p1", "x_w1", "x_f2", "x_f4", "AB"]}, {"id": "x_return", "kind": "return", "via": ["AB", "x_f4", "x_f2", "x_l1", "x_f1", "start"]},
		{"id": "x_carry1", "kind": "carry", "via": ["x_stone1", "x_f2", "x_l1", "x_f1", "x_p1", "x_plinth"]}, {"id": "x_side1", "kind": "side", "via": ["x_f1", "x_f3", "x_fox1"]}],
	"beats": [{"id": "x_b1", "why": "X-4", "pos": Vector3(-9, 8, -10), "see": ["x_w1"], "hide": ["AB", "x_prayer"]}]}
```

### 지면은 산을 세운 뒤 길로 깎는다
- 산의 높이는 `base_y`와 모든 능선의 부드러운 최댓값(반경 8 m)이다. 능선 하나는 `능선 고도 - 수평 거리 * tan(그쪽 경사)`로 낮아진다. 능선과 길의 평면 위치는 점을 지나는 Catmull-Rom 곡선으로 잇고, pad와 벽의 선은 곧게 잇는다. 고도와 폭과 각도는 직선으로 보간한다.
- floor 가장자리에서 `e` m 떨어진 땅은 `y ± e * tan(그쪽 사면)` 안에 있어야 한다. 산이 더 높으면 깎여 골짜기가 되고, 더 낮으면 그 각도의 낭떠러지가 된다. 높이가 다른 두 floor의 범위가 어긋나면 양쪽 가장자리까지의 거리 비율로 잇는다. 스위치백 사이의 급사면이 이렇게 생긴다.
- 점마다 사면은 32° 이하(걷는 어깨)나 52~80°(막힘)로 쓴다. 길 방향 경사는 30° 이하, 폭 합계는 3 m 이상이다. 이어지는 floor는 1 m 이상 겹치고 고도차는 0.5 m 이하다. 틈이 있으면 그 사이로 산이 솟는다. 높이가 다른 floor는 3 m 이상 띄운다.
- 골짜기의 모양은 사면각이 아니라 능선으로 만든다. 주능선에서 길 쪽으로 내려오는 지능선을 좌우로 엇갈려 길을 휘게 하고 앞을 가린다.
- 격자는 1.5 m, 충돌은 48 m 구획별 `ConcavePolygonShape3D`다. 계산은 Packed 배열로 펼쳐 `WorkerThreadPool`로 나눈다. 맵 로딩 목표는 6 s 이하다 `[가설]`.

### 벽은 수직이고 돌출부는 벽에서 자란다
- `line`은 벽을 마주 보고 왼쪽에서 오른쪽으로 적는다. `u`는 첫 점부터 선을 따라간 길이, `y`는 절대 고도다. 높이 12~120 m, 선분 8 m 이상, 꺾임 40° 이하다. 마주 보는 벽은 14 m, 위아래로 잇는 벽은 10 m 이상 띄운다.
- `cone`은 꼬깔콘, `fan`은 부채꼴이다. `y`는 윗면 바깥 끝의 고도, `out`은 튀어나온 거리 1.5~3.5, `half`는 윗면의 반폭, `root`는 아래로 벽에 스며드는 길이다. `root`는 `out`의 2.5배 이상이고, `half`는 cone이 `out`의 1.2배 이하, fan이 1.5~4배다. 돌출부끼리 겹치지 않고 벽 양 끝에서 2 m 이상 떨어진다.
- 돌출부의 윗면은 벽 쪽으로 15~25° 올라간다. 밑면은 수직에서 30° 넘게 내밀지 않고 벽으로 이어진다. 평평한 밑면과 네모난 선반은 만들지 않는다.
- `rib`은 `y0`부터 `y1`까지 뻗는 세로 능각이고 `out`은 5 이하다. `groove`는 `out`이 -1.5~0인 세로 홈이며 발치 3 m와 꼭대기 2 m에는 두지 않는다. ROCK은 여기에 0.35 m 이하의 잔 요철만 더한다.
- `slick`은 젖어서 붙을 수 없는 면이다. 이 다각형은 물체 `slick`(레이어 1)으로, 나머지 벽면은 `grip`(레이어 1과 2)으로 만든다.
- `ways`는 발치에서 시작하는 등반로다. 돌출부 id, 경유점 `Vector2(u, y)`, `"rim"`을 순서대로 적는다. 직선 구간은 `slick`을 지나지 않고, 쉬는 곳 사이는 22 m 이하다 `[가설]`. 보상이 없는 돌출부로 끝나는 길도 둔다.
- 접합부에서 GROUND는 벽마다 사면 75°인 띠 모양 floor 두 개를 더한다. 발치 띠는 선 앞 `apron`부터 선 뒤 5 m까지 발치 고도이고, 꼭대기 띠는 선 뒤 5~11 m의 꼭대기 고도다. 모든 floor의 영향은 선 뒤 5 m 경계를 넘지 않는다. MAP은 `apron` 바깥에도 floor를 잇는다. 없으면 산이 벽 앞을 다시 덮는다.
- 접합부에서 ROCK은 발치 2 m 아래부터 벽면을 세우고, 꼭대기에서 뒤로 8 m를 평평하게 덮은 뒤 1 m에 걸쳐 0.4 m 내린다. 양 끝은 바위 쪽으로 9 m 꺾어 막는다. 요철을 뺀 벽면은 선에서 0.5 m 넘게 벌어지지 않는다. 지면 격자의 계단은 선 뒤 2.9~7.1 m에 생기므로 벽면과 덮개 안에 숨는다.

### props의 종류
|kind|추가 필드|동작|`state()`|
|---|---|---|---|
|`start`, `portal`|portal은 `to`, `w`|portal의 `yaw`는 나가는 방향이다. 폭 `w`, 깊이 4 m에 들어서면 `to` 맵의 같은 id로 간다. 도착 자리는 6 m 안쪽이고 맵 안을 본다|`on`|
|`gate`|`w`, `requires: ["climb", "fire"]`|C의 `BOSS`다. 조건을 채우고 들어서면 `boss_reached`를 낸다. 못 채웠으면 남은 조건을 `notice`로 알린다. 보스 장면은 없다|`shut`, `open`|
|`prayer`, `plinth`|없음|prayer는 기도하면 저장한다. plinth는 든 돌을 쌓고 스테이지 전체 개수를 보인다|`on`. plinth는 `0`~`4`|
|`stone`, `loot`|loot는 `item: "gotgam"`, `"herb"`, `"sansam"` 중 하나|돌은 한 번에 하나만 든다. 돌출부 id는 loot의 `pos`에만 쓴다|돌은 `rest`, `carried`, `stacked`. loot는 `there`, `taken`|
|`fox`, `npc`|fox는 `reveals`, npc는 `role: "artisan"`, `lines: [String]`|여우를 찾으면 `reveals`의 id가 지도에 뜬다|`hidden`, `found`. npc는 `new`, `met`|
|`fire`, `dummy`|`arena`|불을 차면 플레이어 반대쪽으로 불씨가 7 m, 좌우 35° 튄다. 그 안의 표적이 3 s 멈춘다. 불은 8 s 뒤 다시 붙는다 `[가설]`. 표적은 적이 아닌 중립 기둥이다|`lit`, `out`. 표적은 `idle`, `stunned`|
|`lever`, `hint`|lever는 `link`, hint는 `r`, `text`|레버는 link를 영구히 연다. hint는 처음 들어설 때 한 번 뜬다. `{kick}` 같은 토큰은 HUD가 버튼 이름으로 바꾼다|`shut`, `open`. hint는 `new`, `seen`|

### 검사가 막는 것
- `pos.y`와 바닥의 차이가 1 m를 넘으면 오류다. 1 m 이내면 실행할 때 바닥에 붙인다. 모르는 키, 중복 id, 없는 참조도 오류다. 구조로 표현할 수 없는 배치는 새 키를 만들지 말고 보고한다.
- `routes`의 앞뒤 요소는 실제로 닿아야 한다. floor가 겹치거나, 벽의 발치나 꼭대기 띠에 겹치거나, 8 m 이내로 뛰어내린다. `main`은 벽을 하나 이상 지난다. `return`과 돌마다 하나인 `carry`는 벽을 지나지 않는다. `beats`는 `pos`의 눈높이에서 `anchor()` 1 m 위로 레이를 쏜다. `see`는 대상 3 m 앞까지 트이고 `hide`는 막혀야 한다.
- 공통 개수는 prayer, plinth, fox 각 1개, 45 m 이상 벽 1개 이상, arena 1개 이상이다. arena마다 fire 1개, dummy 2개 이상, `exits` 2개 이상, `clear` 14 m 이상이다. 14 m는 불씨 7 m, 회피 4 m, 여유 3 m의 합이다 `[가설]`. 45 m 벽은 기력 한 통으로 오르는 40 m를 넘어 돌출부를 골라야 한다. `ways`가 3개 이상이고 그중 2개 이상이 `rim`에 닿는다.
- 맵별 개수는 A가 start, house, AB, stone 1개, hint 2개 이상, B가 AB, BC, stone 2개, npc 1개, C가 BC, BOSS, stone 1개다. A의 hint는 첫 벽 앞에서 `{look_up}`을, 불 옆에서 `{kick}`을 알린다. `default_entry`는 A가 start, B가 AB, C가 BC다. 두 맵에 같은 좌표열이 있으면 오류다. `x`에는 맵별 개수를 적용하지 않는다.
- 산속 판정은 `main`이 지나는 floor 위에서 20 m마다 눈높이로 길 양옆의 하늘선 각도를 잰다. 표본의 80%에서 높은 쪽이 35°, 낮은 쪽이 20° 이상이다 `[가설]`. 세로 화각 65°로 수평을 보면 화면 위 끝이 32.5°다. 입구에서 걸어서 닿는 면적 중 선언한 floor 밖은 35% 이하다 `[가설]`.

## 5. 다른 담당이 부르는 함수와 신호
```gdscript
# src/schema.gd  결과는 "id.필드: 이유"의 목록이고 비면 통과다
static func check(data: Dictionary) -> PackedStringArray  # 구조. 오류면 map_root가 종료 코드 2로 끝낸다
static func check_built(data: Dictionary, ground: RefCounted) -> PackedStringArray  # 고도, 겹침, routes. push_error 뒤 계속한다
static func check_stage(maps: Array) -> PackedStringArray  # 세 맵의 DATA. 출입구 짝, 돌 4개, 중복
# src/geo/ground.gd, wall.gd, solids.gd  build는 넘겨받은 빈 조각에 물체를 직접 자식으로 붙인다
func setup(data: Dictionary) -> void; func build(piece: Node3D) -> void  # ground는 DATA 전체, wall은 walls의 한 행을 받는다
static func build(row: Dictionary, piece: Node3D) -> void  # solids.gd. solids와 links의 한 행
var origin: Vector2; var cell: float; var size: Vector2i; var heights: PackedFloat32Array  # ground.gd. heights[iz * size.x + ix]
func height(x: float, z: float) -> float; func floor_at(x: float, z: float) -> String  # ground.gd. 충돌 면의 높이. bounds 밖은 규칙으로 계산한다
func point(u: float, y: float) -> Vector3; func stand(perch_id: String) -> Vector3  # wall.gd. 벽면 위의 점, 돌출부에서 설 자리
# src/player/player.gd  CharacterBody3D, 그룹 "player", 원점은 발바닥
signal climb_started(wall_id: String); signal topped(wall_id: String, gain: float); signal slipped(reason: String); signal landed(drop: float)
func setup(map: Node3D) -> void; func place(at: Transform3D) -> void; func carry_point() -> Transform3D  # place는 도착과 낙하 복귀에만 쓴다
# src/props/prop.gd  Area3D, 그룹 "prop". kind마다 이 파일을 extends하는 파일 하나
signal state_changed(state: String); func state() -> String; func prompt() -> String; func interact() -> void  # 지금 쓸 수 없으면 prompt가 ""
func kick(from: Vector3) -> bool; func hit(from: Vector3) -> bool  # 받았으면 true
# src/map_root.gd  그룹 "map"
signal playable(); var data: Dictionary; var ground: RefCounted; var walls: Dictionary; var player: CharacterBody3D
func piece(id: String) -> Node3D; func anchor(id: String) -> Vector3; func pins() -> Array; func drop_carried() -> void
# src/journey.gd  /root/Journey. 여기에 없는 변경 함수는 JOURNEY 담당 파일에서만 부른다
signal changed(key: String, id: String); signal notice(text: String); signal saved(prayer_id: String); signal boss_reached()
signal travel_started(from_map: String, to_map: String, portal_id: String); signal map_entered(map_id: String, entry_id: String)
var traveling: bool; func carried() -> String; func stacked() -> int; func revealed(map_id: String) -> PackedInt32Array; func has_save() -> bool; func resume() -> void
# src/view/blockout.gd, src/view/hud.gd
static func dress(map: Node3D) -> void; func setup(map: Node3D) -> void  # dress는 모든 조각에 Skin을, 맵에 Sky와 bounds 밖 300 m의 충돌 없는 원경을 만든다
```
- `map_root.gd`는 구조 검사, 지면 계산, 높이 검사, 조각, prop, 물리 프레임 2회, 플레이어 배치, `dress`, `Hud`, `playable`, `map_entered` 순서로 연다. `Veil`은 시작할 때와 `travel_started`에 화면을 가리고 `map_entered`에 연다. `traveling` 동안 플레이어는 입력을 무시한다.
- `anchor()`는 prop의 `pos`, 벽의 꼭대기 중앙, 돌출부의 설 자리, floor의 가운데 점, arena의 `center`를 준다. `pins()`는 안개가 걷혔거나 여우가 알려 준 `{"id", "kind", "pos"}` 목록이고 벽은 발치 중앙에 찍는다. HUD는 돌출부 위치를 표시하지 않는다.
- 충돌 레이어는 1 `world`, 2 `climb`, 3 `player`, 4 `trigger`다. 지면과 지물은 1, 플레이어는 3, prop은 4에 둔다.

## 6. 진행 상태는 Journey만 바꾼다
```json
{"v": 1, "map": "b", "prayer": "b_prayer", "marks": {"lesson": ["climb", "fire"], "taken": [], "found": ["a_fox1"], "met": [], "opened": [], "hinted": []},
 "stones": {"a_stone1": {"at": "plinth"}, "b_stone1": {"at": "ground", "map": "b", "pos": [12.0, 48.5, -90.0]}}, "fog": {"a": [12, 13], "b": [], "c": []}}
```
- 같은 요청을 두 번 받아도 결과가 같다. `lesson`의 `climb`은 벽을 10 m 이상 올라 꼭대기에 서면, `fire`는 불씨로 표적을 멈추면 기록한다. 안개 칸은 `bounds` 모서리부터 10 m씩이고 번호는 `ix + iz * 256`이다. 0.25 s마다 반경 30 m를 밝힌다.
- 돌의 `at`은 `carried`, `ground`, `plinth`다. 기록에 없는 돌은 데이터의 `pos`에 있다. `carried`는 스테이지 전체에서 하나 이하이고 `plinth`는 되돌리지 않는다. 쌓은 개수는 기록에서 세며 따로 저장하지 않는다.
- 돌을 든 채 출입구를 지날 수 있다. 맵은 돌의 출신이 아니라 이 기록을 보고 돌을 만든다. 내려놓으면 앞 0.9 m에서 아래로 쏜 레이가 닿은 바닥에 놓인다. 바닥이 없거나 `kill_y` 아래면 원래 자리로 돌아간다.
- 디스크에는 기도할 때만 쓴다. `user://s1.json.tmp`에 쓴 뒤 `user://s1.json`으로 이름을 바꾼다. 든 돌은 그 자리의 `ground`로 저장한다. `v`가 다르거나 깨진 파일은 저장이 없는 것으로 다룬다.
- 전환 중에 온 전환 요청은 무시한다. `travel_started`, 0.35 s 대기, 장면 교체, 도착, `map_entered` 순서다. 도착한 출입구는 플레이어가 판정 밖으로 나간 뒤에 켜진다. 시작 지점은 `--entry`, 출입구, 저장한 기도굴, `default_entry` 순서로 고른다.

## 7. 조작과 움직임
|동작|패드 번호|키보드와 마우스|
|---|---|---|
|`move_left`, `move_right`, `move_forward`, `move_back`|왼쪽 스틱|A, D, W, S|
|`look_left`, `look_right`, `look_up`, `look_down`|오른쪽 스틱|방향키, 마우스 이동|
|`attack`, `jump`, `dodge`, `kick`|2, 3, 1, 0. 왼쪽 버튼부터 시계 방향|왼쪽 버튼, Space, Q, F|
|`run`, `interact`, `map`, `menu`|7(L3), 10(RB), 4, 6. 9(LB)는 본편 막기용으로 비운다|Shift, E, M, Esc|

- 아래 수치는 모두 `[가설]`이다. 캡슐은 반지름 0.35 m, 높이 1.8 m, 눈높이 1.6 m다. 걷기 4 m/s, 달리기 6 m/s, 돌을 들면 4 m/s다. 바닥 한계 40°, 점프 높이 1.2 m, 달려 뛰는 거리 4.2 m, 회피 0.35 s에 4 m다. `run`은 짧게 누르면 스틱을 놓을 때까지, 길게 누르면 누르는 동안 달린다. `kill_y` 아래로 떨어지면 마지막 안전 지점 `safe`로 돌아간다.
- 등반은 위 1.6, 옆 1.4, 아래 2.2 m/s다. 기력 100은 벽에서 움직일 때 초당 4 줄고, 멈추면 그대로고, 설 수 있는 면에서 초당 40 찬다. 한 통은 25 s, 위로 40 m다. 다 쓰면 떨어진다.
- 레이는 `world`로 쏘고 처음 맞은 물체가 `climb`에도 있을 때만 붙는다. 기울기 50~120°인 면을 향해 0.15 s 밀거나 공중에서 닿으면 붙는다. 돌을 들면 붙지 못한다.
- 벽에서는 접면을 따라 연속으로 움직이고 한 틱에 0.15 m 넘게 튀지 않는다. 잡히지 않는 쪽으로는 그 방향 성분만 멈춘다. `jump`는 벽에서 작동하지 않고 `dodge`는 손을 놓는다. 끝에 매달리거나 다음 발판으로 뛰는 동작은 없다. 위쪽 면이 40° 이하이고 캡슐이 들어가면 올라서며, 꼭대기와 돌출부에 같은 규칙을 쓴다. 걷는 속도로 가장자리를 넘으면 벽을 보고 붙어 내려간다.
- `hand_l`, `hand_r`, `foot_l`, `foot_r` 네 접점은 매 틱 레이로 구하고 벽면과 5 cm 이내다. 멈추면 넷, 움직일 때는 둘 이상이 붙어 있다. `pose.gd`는 플레이어의 `Skin`이고 이 접점을 읽어 팔다리를 놓는다.
- 카메라는 세로 화각 65°, 지상 5.5 m, 등반 3.2 m다. 위로 75°까지 올려다본다. 등반 기본 시야는 몸 위아래 약 2.3 m만 담고 저절로 위를 보지 않는다. 다음 돌출부는 직접 올려다봐야 찾는다.
- `attack`은 칼을 뽑고 든 돌을 떨어뜨린다. 돌을 들면 칼을 넣는다. `attack`과 `interact`는 앞쪽 2.2 m, `kick`은 앞쪽 2 m 안의 가장 가까운 prop에 보낸다. 쌓을 곳이 없을 때 `interact`는 든 돌을 내려놓는다. 피해, 콤보, 적 AI는 없다.

## 8. 검수 연결점과 미확인 사항
- `Journey`, 맵 루트, 플레이어에 읽기 전용 `snapshot() -> Dictionary`를 둔다. Journey는 6절의 형식에 `carried`, `stacked`, `traveling`을 더한다. 맵은 `map`, `entry`, `playable`, `pieces: {id: {kind, state, pos}}`, `pins`를 준다.
- 플레이어는 `state`, `pos`, `vel`, `yaw`, `cam_yaw`, `cam_pitch`, `stamina`, `slope`, `wall`, `normal`, `contacts: [{limb, pos, normal, held}]`, `carrying`, `armed`, `focus`, `safe`를 준다. `state`는 `ground`, `air`, `climb`, `mantle`, `dodge`, `kick`, `swing`, `locked` 중 하나다.
- 검사는 `Input`과 `--entry`로만 진행한다. `--entry`는 `start`, 출입구, 기도굴만 받는다. 순간이동, 무적, 속도 변경, 상태 쓰기용 검사 함수는 만들지 않는다.
- 본편의 저장 형식과 아이템 id, 적의 크기와 공격 거리, 이 규격의 로딩 시간과 등반감은 확인하지 못했다. 본편은 `boss_reached`, `changed`, `snapshot()`에 연결한다.
