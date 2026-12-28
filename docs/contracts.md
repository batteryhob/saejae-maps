# 1스테이지 구현 계약

독립된 탐험맵 A, B, C의 데이터 형식, 함수, 상태, 판정을 정하는 규격이다. 맵을 고치는 작업자와 이어받는 본편 팀이 함께 쓴다. 배치의 원본은 `maps/<map>_data.gd`다. 배치의 까닭은 `docs/map-<map>-build.md`, `map-<map>-revision.md`, `map-<map>.md`에 있고 앞의 것이 우선한다. `[가설]`은 계산이나 설계 판단으로 정한 시작값이며 측정값이 아니다. 요구와 코드가 다르면 요구를 남기고 그 자리에 `차이:`로 적는다.

## 1. 데이터, 조각, 표현을 섞지 않는다
|층|담는 것|있는 곳|
|---|---|---|
|데이터|id, 좌표, 고도, 연결|`maps/<map>_data.gd`의 `const DATA`|
|조각|충돌, 판정, 상태|실행할 때 만드는 `Pieces/<id>`, `Props/<id>`, `Player`. 모두 그룹 `piece`, meta `id`와 `kind`|
|표현|메시, 재질, 빛, 포즈, 글자|조각마다 하나인 자식 `Skin`, 맵의 `Sky`와 `Hud`, 오토로드 `Veil`|

- 표현은 앞의 두 층을 읽기만 하고, 앞의 두 층은 표현을 참조하지 않는다. `Skin`, `Sky`, `Hud`를 모두 지워도 같은 입력은 같은 결과를 낸다. `map_root.gd`가 맨 끝에 `blockout.gd`와 `hud.gd`를 경로로 부르며, 파일이 없거나 깨졌으면 경고만 내고 맵을 연다. 일시정지, `map`과 `menu` 입력, 마우스 가두기는 `Hud`가 맡으므로 HUD를 바꾸면 셋을 넘겨받는다. 마우스를 가두지 않으면 마우스로 시점이 돌지 않는다.
- 기본 상태는 무채색 블록아웃이다. 지형의 `Skin`은 충돌 면에서 뽑은 메시이고, 놓인 물건은 종류와 상태만 알리는 대역이다. 걷는 면, 막힌 사면, 잡히는 벽, 젖은 벽을 명도로만 구분한다. 질감, 색, 장식은 넣지 않는다.
- 아트는 `res://art/<map>/<id>.tscn`으로 넣는다. 파일이 있는 id만 `Skin`이 바뀌고 나머지는 그레이박스로 남는다. 하늘, 빛, 먼 산은 `Sky.tscn`, 몸은 `player.tscn`이다. 조작, 충돌, id는 그림 장면에 넣지 않는다. 딸려 온 충돌은 끄고 카메라는 지운다. 장면 루트에 `on_state(state: String)`가 있으면 놓인 물건의 상태를 받는다. 다리의 그림은 조각의 `visible`을 따라간다.
- 충돌까지 바꿀 때는 `res://pieces/<map>/<id>.tscn`을 넣는다. 지면의 id는 `ground`다. `map_root.gd`가 빌더 대신 그 장면을 쓴다. id, 레이어, meta는 그대로 둔다. 충돌은 지형이면 `StaticBody3D`, 물건이면 루트의 `Area3D`로만 만들고 그림을 섞지 않는다. 규칙에 어긋난 장면은 오류를 내고 버린 뒤 기본 조각을 세운다. `height()`, `floor_at()`, `stand()`, 지도, `check_built`는 교체한 뒤에도 데이터로 계산하므로 면을 옮기면 데이터도 고친다. 조건과 확인 순서는 [replacement.md](replacement.md)에 있다. `art/`와 `pieces/`는 지금 만들지 않는다.

## 2. 파일마다 작성자는 하나다
|담당|파일|결정권|완료 증거|
|---|---|---|---|
|MAP-A, MAP-B, MAP-C|`maps/a.tscn`, `maps/a_data.gd`, `docs/map-a*.md`. B와 C도 같은 규칙|배치, 고도, id|검사 오류 0건. `routes`와 `beats`를 입력만으로 재현|
|GROUND|`src/geo/ground.gd`, `src/schema.gd`, [terrain.md](terrain.md)|지면 높이와 충돌, 데이터 검사|`height()`와 아래로 쏜 레이의 차이 5 cm 이하|
|ROCK|`src/geo/wall.gd`, `src/geo/solids.gd`, [rock.md](rock.md)|벽, 지물, 다리의 충돌|벽면과 접합부에 레이가 빠지는 틈 없음. 모든 돌출부에 캡슐이 선다|
|PLAYER|`src/player/player.gd`, `camera.gd`, `pose.gd`, [peek-check.md](peek-check.md), [climb-camera.md](climb-camera.md)|이동, 등반, 카메라, 손발|벽에서 정지, 상하좌우, 사선, 이탈, 정상 진입, 하강을 입력만으로 수행|
|JOURNEY|`project.godot`, `main.tscn`, `src/main.gd`, `src/journey.gd`, `src/map_root.gd`, `src/props/*.gd`, [save-compat.md](save-compat.md)|입력 맵, 레이어 이름, 전환, 저장, 상호작용, 안개 계산, 통합 부팅|A, B, C를 왕복하고 저장을 복원한 뒤 상태가 같음|
|VIEW|`src/view/blockout.gd`, `hud.gd`, `atlas.gd`, `veil.gd`, [replacement.md](replacement.md), [horizon.md](horizon.md)|그레이박스, HUD, 지도 그리기, 마우스 모드, 일시정지|표현을 지운 실행과 플레이 결과가 같음|

완료 증거는 요구이며, 지금 어디까지 확인했는지는 각 문서에 적는다. `qa/**`와 `README.md`는 Codex가 쓴다(`qa/`는 아직 없다). 남의 파일은 고치지 않고 필요한 변경을 보고에 적는다. 코드를 고치면 `Saejae/`를 저장소 밖의 임시 작업 폴더에 복사하고, 4절의 시험 맵 `x`를 `maps/x.tscn`과 `maps/x_data.gd`로 넣어 확인한다.

## 3. 편집기 캐시 없이 부팅한다
- 엔진은 Godot 4.7.2다. `project.godot`에 렌더러 `gl_compatibility`, `physics/3d/physics_engine="Jolt Physics"`, 물리 60 Hz를 적는다. 화면 기준은 1280×720이다. 애드온은 없다.
- `class_name`, `uid://`, `@tool`을 쓰지 않는다. `const Ground := preload("res://src/geo/ground.gd")`처럼 경로로 부른다. 의존은 `map_root.gd`에서 아래로만 두고, 하위 파일은 `setup()`으로 참조를 받는다.
- 임포트가 필요한 파일은 `.godot/`가 없으면 `load()`에 실패한다. 제목·전환·HUD는 `src/ui_font.gd`에서 한글 글꼴 하나를 공유한다. 임포트된 리소스가 있으면 먼저 읽고, 임포트 전에는 `FontFile.load_dynamic_font("res://fonts/NanumGothic-Bold.ttf")`로 원본을 연다. 텍스처와 모델 파일은 쓰지 않는다.
- 오토로드는 `Journey`(`src/journey.gd`)와 `Veil`(`src/view/veil.gd`)이다. 코드에서는 `get_node(^"/root/Journey")`로 찾는다. 전역 이름으로 쓰면 `-s` 검사 스크립트가 그 파일을 preload할 때 컴파일에 실패할 수 있다.
- 입력은 `_physics_process`에서 `Input` 조회로 읽는다. 검사에 쓰는 `Input.action_press()`는 `_input()`을 부르지 않는다. 마우스 이동과, HUD가 버튼 이름을 고르려고 보는 기기 종류만 이벤트로 받는다.
- 장면 파일은 `main.tscn`과 맵 세 개뿐이다. 맵 장면에는 `script = map_root.gd`, `data_script = <map>_data.gd`인 Node3D 루트 하나만 둔다. 데이터는 `data_script.get_script_constant_map()["DATA"]`로 읽는다. 저장 검증과 지도는 장면을 열지 않고 `maps/<map>_data.gd`를 이름으로 찾으므로 두 파일의 이름을 지킨다.
- `godot --path Saejae`는 이어하기와 새로 시작이 있는 제목 화면을 연다. `godot --path Saejae res://maps/b.tscn`은 맵만 연다. 이때는 저장을 읽지 않고 빈 진행으로 시작하며, 출입구로 다른 맵에도 간다. 뒤에 `-- --entry=BC`를 붙이면 그 자리에서 시작한다. `--entry`는 처음 뜬 맵이 한 번 쓰고, 그 맵에 없는 id면 경고한 뒤 다음 후보를 쓴다. 다 열리면 `[map b] 지면 N ms, 전체 N ms, 시작 BC`를 찍는다.

## 4. 맵 데이터
- 맵마다 원점이 따로 있다. 단위는 m와 도다. x는 동쪽, z는 남쪽, y는 고도다. `yaw` 0은 북쪽(-z)이고 양수는 서쪽으로 돈다. 왼쪽과 오른쪽은 점을 적은 순서대로 걸을 때의 방향이다.
- id는 `a_`, `b_`, `c_`로 시작한다. 예외는 `start`, `AB`, `BC`, `BOSS`다. 저장과 아트가 id를 쓰므로 한번 넘긴 id는 바꾸지 않는다. id는 노드와 파일의 이름이 되므로 거기 못 쓰는 글자와 대소문자만 다른 id도 오류다. `why`는 `docs/map-<map>*.md` 근거 표의 결정 ID이며 ridges, floors, walls, arenas, beats에 반드시 쓴다.
- 최상위 키 16개와 행의 필드는 모두 쓴다. 비울 목록은 `[]`로 적는다. 생략할 수 있는 것은 props의 `yaw`(0)와 solids, links, props, routes의 `why`뿐이다. 아래 `x`는 구조를 확인하는 시험 맵이다. 실제 배치의 출발점으로 쓰지 않는다. `gate`와 `npc`의 필드는 props 표에 있다.

> **예제 x.** A·B·C와 무관한 데이터 형식 견본이다. 맵별 개수를 뺀 `check`와 `check_built`의 오류가 0건이어야 한다. `x_f3`의 간격은 손으로 계산해 맞춘 값이므로 맵을 열어 확인한다. 좌표를 고치면 두 검사를 다시 돌린다.


```gdscript
const DATA := {
	"map": "x", "title": "시험 맵", "default_entry": "start",  # title은 임시 표시명
	"bounds": Rect2(-105, -190, 200, 250),  # x, z, 너비, 깊이. 360,000 m² 이하. 바깥 20 m는 걸어서 닿지 않는다
	"base_y": 9.0, "kill_y": -30.0, "rough": 1.5,  # 능선이 없는 곳의 고도, 낙하 복귀 고도, 침식의 세기 0~3. 0은 적은 그대로이고 1.5부터 같다
	"ridges": [  # pts: [x, 능선 고도, z, 왼쪽 경사, 오른쪽 경사]
		{"id": "x_r1", "why": "X-1", "pts": [[-84, 92, 40, 48, 57], [-78, 118, -40, 50, 54], [-52, 132, -150, 46, 58]]},
		{"id": "x_r2", "why": "X-1", "pts": [[70, 84, 45, 56, 48], [58, 108, -30, 55, 47], [76, 126, -120, 58, 50]]},
		{"id": "x_r3", "why": "X-1", "pts": [[-40, 112, -140, 46, 56], [10, 118, -130, 50, 54], [56, 120, -142, 47, 57]]}],
	"floors": [  # pts: [x, y, z, 왼쪽 폭, 오른쪽 폭, 왼쪽 사면, 오른쪽 사면]. kind는 trail, stream, gully, shelf, pad. pad만 모양이 다르다. 나머지는 길바닥이 파인 깊이와 비탈 밑이 물러나는 폭이 다르고, stream은 지도에 물길로 그린다
		{"id": "x_f1", "kind": "trail", "why": "X-2", "pts": [[10, 4, 34, 3, 2.5, 57, 66], [-9, 8, -10, 2, 3.5, 20, 60], [3, 14, -52, 3, 4, 64, 70]]},
		{"id": "x_f2", "kind": "shelf", "why": "X-5", "pts": [[3, 66, -106, 3, 3, 60, 74], [-26, 70, -120, 2.5, 2.5, 63, 71], [-57, 60, -98, 2, 3, 70, 62], [-62, 45, -62, 2.5, 2, 58, 72], [-48, 30, -30, 2, 2.5, 66, 61], [-27, 17, -13, 3, 2, 60, 64]]},
		{"id": "x_f3", "kind": "stream", "why": "X-2", "pts": [[-20, 9, -30, 2.5, 2, 60, 64], [-17.5, 6.5, -11, 2, 2.5, 62, 58], [-12, 4.6, 14, 2, 2.5, 57, 60], [6, 4, 33, 2.5, 2, 56, 56]]},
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
	"arenas": [{"id": "x_a1", "why": "X-3", "floor": "x_p1", "center": Vector3(1, 14.8, -70), "clear": 14.0, "exits": ["x_f1", "x_w1"]}],  # 반경 clear 안에는 불, 표적, 안내(hint)만 둔다
	"props": [  # 공통: id, kind, pos, yaw(생략하면 0)
		{"id": "start", "kind": "start", "pos": Vector3(9, 4.5, 28), "yaw": 25}, {"id": "AB", "kind": "portal", "pos": Vector3(-42, 76, -143), "yaw": 35, "to": "b", "w": 6.0},
		{"id": "x_prayer", "kind": "prayer", "pos": Vector3(-16, 14.8, -76), "yaw": 90}, {"id": "x_plinth", "kind": "plinth", "pos": Vector3(-13.5, 14.5, -69), "yaw": 90},
		{"id": "x_stone1", "kind": "stone", "pos": Vector3(-60, 45, -61)}, {"id": "x_loot1", "kind": "loot", "pos": "x_w1_p3", "item": "sansam"}, {"id": "x_fire1", "kind": "fire", "pos": Vector3(1, 14.8, -70), "arena": "x_a1"},
		{"id": "x_dummy1", "kind": "dummy", "pos": Vector3(-1, 15.1, -76), "arena": "x_a1"}, {"id": "x_dummy2", "kind": "dummy", "pos": Vector3(4, 15.1, -75.5), "arena": "x_a1"},
		{"id": "x_artisan", "kind": "npc", "pos": Vector3(-16, 14.8, -65), "role": "artisan", "lines": ["장비를 지어 주는 곳이오."]},
		{"id": "x_fox1", "kind": "fox", "pos": Vector3(-20, 8.2, -24), "reveals": ["x_stone1", "x_artisan"]}, {"id": "x_lever1", "kind": "lever", "pos": Vector3(-28, 17.9, -15), "link": "x_l1"}, {"id": "x_hint1", "kind": "hint", "pos": Vector3(0, 15.7, -89), "r": 5.0, "text": "{look_up}로 벽 위를 살피고 솟은 바위를 골라 오르세요."}],
	"routes": [{"id": "x_main", "kind": "main", "via": ["start", "x_f1", "x_p1", "x_w1", "x_f2", "x_f4", "AB"]}, {"id": "x_return", "kind": "return", "via": ["AB", "x_f4", "x_f2", "x_l1", "x_f1", "start"]},
		{"id": "x_carry1", "kind": "carry", "via": ["x_stone1", "x_f2", "x_l1", "x_f1", "x_p1", "x_plinth"]}, {"id": "x_carry2", "kind": "carry", "via": ["x_stone1", "x_f2", "x_w1", "x_p1", "x_plinth"]},  # carry2는 같은 돌을 지닌 채 벽을 내려오는 다른 길
		{"id": "x_side1", "kind": "side", "via": ["x_f1", "x_f3", "x_fox1"]}],
	"beats": [{"id": "x_b1", "why": "X-4", "pos": Vector3(-9, 8, -10), "see": ["x_w1"], "hide": ["AB", "x_prayer"]}]}
```

### 지면은 산을 세운 뒤 길로 깎는다
- 산의 높이는 `base_y`와 모든 능선의 부드러운 최댓값(높이차 8 m 안에서 둥글리며, 높이가 같은 자리는 2 m 더 솟는다)이다. 능선 하나는 `능선 고도 - 수평 거리 * tan(그쪽 경사)`로 낮아진다. 능선과 길의 평면 위치는 점을 지나는 Catmull-Rom 곡선으로 잇고, pad와 벽의 선은 곧게 잇는다. 고도와 폭과 각도는 곡선의 길이에 비례해 보간한다. 여기에 `rough`만큼 물골, 바위 띠, 마루의 틈을 판다. 촘촘한 톱니 마루는 사면으로 내려가며 닳는다. 적은 점은 더 높은 면에 묻히지 않는 한 그 자리와 고도를 지키고, 식보다 높아지는 곳은 둥글린 마루의 양옆뿐이다. 모양과 한계는 [terrain.md](terrain.md)에 있다.
- floor 가장자리에서 `e` m 떨어진 땅은 `y ± e * tan(그쪽 사면)` 안에 있어야 한다. 산이 더 높으면 깎여 골짜기가 되고, 더 낮으면 그 각도의 낭떠러지가 된다. 높이가 다른 두 floor의 범위가 어긋나면 양쪽의 `e * tan(사면)` 비율로 잇는다. 스위치백 사이의 급사면이 이렇게 생긴다. 막힌 비탈의 밑은 군데군데 더 물러나고, 거기 쌓인 31° 너덜은 걸을 수 있다. 차이: 걷는 어깨로 적은 사면은 산 쪽으로 15~25 m까지만 그 각도이고 그 뒤로 55°로 선다. 길바닥에는 적은 고도보다 0~0.42 m 낮은 줄이 지난다.
- 점마다 사면은 32° 이하(걷는 어깨)나 52~80°(막힘)로 쓴다. 길 방향 경사는 30° 이하, 폭 합계는 3 m 이상이다. 이어지는 floor는 1 m 이상 겹치고 고도차는 0.5 m 이하다. 틈이 있으면 그 사이로 산이 솟는다. 높이가 0.5 m 넘게 다른 floor는 3 m 이상 띄운다. 이어진 자리에서 15 m 안의 갈림과, 벽 띠 곁의 6 m 넘는 단은 이 간격에서 뺀다.
- 골짜기의 모양은 사면각이 아니라 능선으로 만든다. 주능선에서 길 쪽으로 내려오는 지능선을 좌우로 엇갈려 길을 휘게 하고 앞을 가린다. 시선은 마루나 두 길 사이의 코로 가린다. 비탈 중턱으로 가리면 침식으로 열릴 수 있다.
- 격자는 1.5 m, 충돌은 48 m 구획별 `ConcavePolygonShape3D`다. 계산은 Packed 배열로 펼쳐 `WorkerThreadPool`로 나눈다. 맵 로딩 목표는 6 s 이하다 `[가설]`. 차이: 지금보다 앞선 판의 검수 기록은 5.7~9.9 s로 목표를 자주 넘었다([terrain.md](terrain.md) 4절, [rock.md](rock.md) ‘확인할 것’).

### 벽은 수직이고 돌출부는 벽에서 자란다
- `line`은 벽을 마주 보고 왼쪽에서 오른쪽으로 적는다. `u`는 첫 점부터 선을 따라간 길이, `y`는 절대 고도다. 높이 12~120 m, 선분 8 m 이상, 꺾임 40° 이하다. 마주 보는 벽은 14 m, 위아래로 잇는 벽은 10 m 이상 띄운다.
- `cone`은 꼬깔콘, `fan`은 부채꼴이다. `y`는 윗면 바깥 끝의 고도, `out`은 튀어나온 거리 1.5~3.5, `half`는 윗면의 반폭, `root`는 아래로 벽에 스며드는 길이다. `root`는 `out`의 2.5배 이상이고, `half`는 cone이 `out`의 1.2배 이하, fan이 1.5~4배다. 돌출부끼리 겹치지 않고 벽 양 끝에서 2 m 이상 떨어진다. 차이: 검사는 반폭이 벽선 안에 드는지만 본다. 겹침과 2 m는 작성자가 지킨다.
- 돌출부의 윗면은 벽 쪽으로 15~25° 올라간다. 밑면은 수직에서 30° 넘게 내밀지 않고 벽으로 이어진다. 평평한 밑면과 네모난 선반은 만들지 않는다. 코드의 윗면은 벽 쪽 17~21°, 양옆 4~25°인 낮은 고깔이고(합쳐 31°까지) 밑면은 24~27°다. 윗면 위 3.2 m는 벽을 고르게 해 캡슐이 들어간다.
- `rib`은 `y0`부터 `y1`까지 뻗는 세로 능각이고 `out`은 5 이하다. `groove`는 `out`이 -1.5~0인 세로 홈이며 발치 3 m와 꼭대기 2 m에는 두지 않는다. 둘의 `half`는 최소 반폭이고 1.6배까지 넓어진다. ROCK은 데이터의 자리를 지키고, 남는 벽을 벽 id로 정해지는 버팀벽, 골, 층, 절리로 채운다. 이렇게 채운 벽면은 55°보다 눕지 않아 쉴 자리가 되지 않는다. 차이: 처음 규격은 0.35 m 이하의 잔 요철만 더하는 것이었다. 벽이 톱으로 켠 기둥처럼 보여 반려된 뒤 아래 ROCK 접합부 항목의 한계까지 넓혔다.
- `slick`은 젖어서 붙을 수 없는 면이다. 이 다각형은 물체 `slick`(레이어 1)으로, 나머지 벽면은 `grip`(레이어 1과 2)으로 만든다. 젖은 면은 가장 깊은 곳이 0.9~1.6 m 파이지만, 붙지 못하는 범위는 다각형 그대로다.
- `ways`는 발치에서 시작하는 등반로다. 돌출부 id, 경유점 `Vector2(u, y)`, `"rim"`을 순서대로 적는다. 직선 구간은 `slick`을 지나지 않고, 쉬는 곳 사이는 22 m 이하다 `[가설]`. 보상이 없는 돌출부로 끝나는 길도 둔다. 검사용이라 벽의 모양과 플레이에는 쓰이지 않는다.
- 접합부에서 GROUND는 벽마다 사면 75°인 띠 모양 floor 두 개를 더한다. 발치 띠는 선 앞 `apron`부터 선 뒤 5 m까지 발치 고도이고, 꼭대기 띠는 선 뒤 5~11 m의 꼭대기 고도다. 모든 floor의 영향은 선 뒤 5 m 경계를 넘지 않는다. MAP은 `apron` 바깥에도 floor를 잇는다. 없으면 산이 벽 앞을 다시 덮는다. 벽 끝에서 7 m 안에는 발치보다 8 m 넘게 높은 floor를 두지 않는다. 벌어진 벽 끝이 그리로 나온다.
- 접합부에서 ROCK은 발치 2 m 아래부터 벽면을 세우고 양 끝을 바위 쪽으로 9 m 꺾어 막는다. 벽면은 발치 6.5 m까지 선 밖으로 `apron`의 0.12배(0.4~1.3 m), 그 위에서는 5.4 m까지 나오고, 선 안으로는 1.9 m까지 들어간다. 벽 끝은 선의 연장 쪽으로 6.5 m까지 벌어진다. 위쪽 2.4~12 m는 뒤로 눕고, 벼랑 끝은 선 안쪽 0.45 m에서 바깥 3 m 사이이며 꼭대기 고도보다 0.4~1 m 낮다. 덮개는 거기서 올라 선 뒤 2.15 m에서 꼭대기 고도에 닿고, 8 m까지 이어진 뒤 9 m에서 0.4 m 내려가 10 m까지 지면 속에 묻힌다. 지면 격자의 계단은 선 뒤 2.9~7.1 m에 생기므로 벽면과 덮개 안에 숨는다. 차이: 처음 규격은 접합부에서 선과 0.5 m 넘게 벌어지지 않고 뒤로 8 m를 평평하게 덮는 것이었다. 지금 한계의 근거와 검증 상태는 [rock.md](rock.md)에 있다.

### props의 종류
|kind|추가 필드|동작|`state()`|
|---|---|---|---|
|`start`, `portal`|portal은 `to`, `w`|portal의 `yaw`는 나가는 방향이다. 폭 `w`, 깊이 4 m에 들어서면 `to` 맵의 같은 id로 간다. 도착 자리는 6 m 안쪽이고 맵 안을 본다. 거기도 floor 위여야 한다|`on`|
|`gate`|`w`, `requires: ["climb", "fire"]`|C의 `BOSS`다. 조건을 채우고 들어설 때마다 `boss_reached`를 내고, 닿은 기록은 남기지 않는다. 못 채웠으면 남은 조건을 `notice`로 알린다. 보스 장면은 없다|`shut`, `open`|
|`prayer`, `plinth`|없음|prayer는 기도하면 저장한다. plinth는 든 돌을 쌓고 스테이지 전체 개수를 보인다|`on`. plinth는 `0`~`4`|
|`stone`, `loot`|loot는 `item: "gotgam"`, `"herb"`, `"sansam"` 중 하나|돌은 한 번에 하나만 든다. loot는 주웠다는 기록만 남긴다. 돌출부 id는 loot의 `pos`에만 쓴다|돌은 `rest`, `carried`, `stacked`. loot는 `there`, `taken`|
|`fox`, `npc`|fox는 `reveals`, npc는 `role`과 `lines: [String]`|맵마다 여우 하나가 서로 다른 두 id를 알려 준다. A는 돌과 장인(`artisan`), B는 돌 두 개, C는 돌과 필드 중간보스 자리(`midboss`)다. 안개는 그대로다. 중간보스 자리는 장비 재료를 얻을 곳을 안내하는 표식이다|`hidden`, `found`. npc는 `new`, `met`|
|`fire`, `dummy`|`arena`|불을 차면 플레이어 반대쪽으로 불씨가 7 m, 좌우 35° 튄다. 그 안에 있는 같은 `arena`의 표적이 3 s 멈춘다. 불은 8 s 뒤 다시 붙고, 그동안은 차지지 않는다 `[가설]`. 표적은 적이 아닌 중립 기둥이며 칼을 맞아도 변하지 않는다|`lit`, `out`. 표적은 `idle`, `stunned`|
|`lever`, `hint`|lever는 `link`, hint는 `r`, `text`|레버는 link를 영구히 연다. hint는 처음 들어설 때 한 번 뜬다. `{kick}` 같은 토큰은 HUD가 버튼 이름으로 바꾼다. 없는 입력 이름은 오류다. 한 줄에 넘치는 글은 문장마다 줄을 바꾸므로 문장 하나는 한 줄(1280×720에서 720 px)을 넘지 않게 쓴다|`shut`, `open`. hint는 `new`, `seen`|

### 검사가 막는 것
- `pos.y`와 바닥의 차이가 1 m를 넘으면 오류다. 1 m 이내면 실행할 때 바닥에 붙인다. 모르는 키, 중복 id, 없는 참조도 오류다. 구조로 표현할 수 없는 배치는 새 키를 만들지 말고 보고한다.
- `routes`의 앞뒤 요소는 실제로 닿아야 한다. floor가 겹치거나, 벽의 발치나 꼭대기 띠에 겹치거나, 8 m 이내로 뛰어내린다. `main`은 벽을 하나 이상 지나고, 벽 앞뒤의 요소가 발치와 꼭대기를 하나씩 잇는다. `return`은 벽을 지나지 않는다. 둘의 양 끝은 `start`, 출입구, 관문 가운데 서로 다른 둘이다. `beats`는 `pos`의 눈높이에서 `anchor()` 1 m 위로 레이를 쏜다. `see`는 대상 3 m 앞까지 트이고 `hide`는 막혀야 한다.
- `carry`는 돌에서 기단이나 출입구까지다. 돌마다 하나 이상 적고, 벽을 지나도 된다. 둘째부터는 골라 갈 수 있는 다른 길이라 없어도 된다. 더 적은 길도 앞뒤 요소가 실제로 닿아야 하고, 한 돌에 같은 `via`를 두 번 적으면 오류다. 걸어서만 옮기는 길은 요구하지 않는다. 이전처럼 `side`로 적은 운반로도 통과한다.
- `return`의 제한은 돌이 아니라 등반하지 않고 돌아가는 길을 맵마다 남기려는 것이라 그대로다. 플레이어가 꼭 그 길로 가야 한다는 뜻은 아니다. 벽을 타고 돌아가는 길은 `main`이나 `side`로 적는다.
- 공통 개수는 prayer, plinth, fox 각 1개, 45 m 이상 벽 1개 이상, arena 1개 이상이다. arena마다 fire 1개, dummy 2개 이상, `exits` 2개 이상, `clear` 14 m 이상이다. 14 m는 불씨 7 m, 회피 4 m, 여유 3 m의 합이다 `[가설]`. 45 m 벽은 기력 한 통으로 오르는 40 m를 넘어 돌출부를 골라야 한다. `ways`가 3개 이상이고 그중 2개 이상이 `rim`에 닿는다.
- 맵별 개수는 A가 start, house, AB, stone 1개, 장인 1명, hint 2개 이상, B가 AB, BC, stone 2개, npc 0개, C가 BC, BOSS, stone 1개, 중간보스 자리 1개다. A의 hint는 첫 벽 앞에서 `{look_up}`을, 불 옆에서 `{kick}`을 알린다. `default_entry`는 A가 start, B가 AB, C가 BC다. 두 맵에 같은 좌표열이 있거나, 점이 4개 이상인 좌표열을 옮기고 돌리고 뒤집은 복제가 있으면 오류다. `x`에는 맵별 개수를 적용하지 않는다.
- 산속 판정은 `main`이 지나는 floor 위에서 20 m마다 눈높이로 길 양옆의 하늘선 각도를 잰다. 표본의 80%에서 높은 쪽이 35°, 낮은 쪽이 20° 이상이다 `[가설]`. 세로 화각 65°로 수평을 보면 화면 위 끝이 32.5°다. `routes`에 쓰인 바닥에서 걸어서 닿는 면적 중 선언한 floor 밖은 35% 이하다 `[가설]`.

### 요구마다 확인하는 곳이 다르다
|요구|지금 확인하는 곳|
|---|---|
|구조, 고도, 간격, `routes`, 전투터의 `clear`|맵을 열 때 `check()`와 `check_built()`|
|세 맵의 출입구 짝, 돌 4개, 복제|`check_stage()`. 맵을 열 때는 돌지 않으므로 데이터를 고치면 따로 부른다|
|쉬는 곳 사이 22 m, 산속 80%, floor 밖 35%|`report()`가 값만 낸다. 맵을 열 때는 돌지 않고, 넘어도 막지 않는다|
|`beats`의 시선|`src`는 `pos`의 고도와 id의 종류만 본다. [지정 위치 검사](../tests/sight.gd)는 물리 광선으로 가림을 확인한다. 실제 카메라에서 보이는 크기와 경로 선택은 별도로 본다|
|돌출부끼리의 겹침, 벽 끝에서 2 m, hint의 위치|확인하는 코드가 없다|
|바깥 20 m|`check_built()`가 걸어서 이어지는 칸만 본다. 뛰기, 등반, 낙하로 닿는지는 입력으로 확인한다|

### 맵의 바깥
- 지면의 충돌은 `bounds`에서 끝나고 보이지 않는 벽은 세우지 않는다. 가장자리를 막힌 사면과 능선으로 닫아 바깥 20 m에 걸어서 닿지 않게 한다. 넘어가면 떨어져 `kill_y`에서 `safe`로 돌아온다.
- 그 밖으로 이어지는 산은 `dress()`가 `Sky`에 넣는 300 m 폭의 그림이다. 충돌과 그림자가 없고 `Sky.tscn`을 넣으면 함께 바뀐다([horizon.md](horizon.md)). `height()`는 `bounds` 밖에서도 같은 규칙으로 값을 내므로, 값이 있다고 바닥이 있는 것은 아니다.

## 5. 다른 담당이 부르는 함수와 신호
```gdscript
# src/schema.gd  결과는 "id.필드: 이유"의 목록이고 비면 통과다. report만 "id.항목: 측정값 (목표)"다
static func check(data: Dictionary) -> PackedStringArray  # 구조. 오류면 map_root가 종료 코드 2로 끝낸다
static func check_built(data: Dictionary, ground: RefCounted) -> PackedStringArray  # 고도, 간격, routes, 바깥 20 m. push_error 뒤 계속한다
static func check_stage(maps: Array) -> PackedStringArray  # 세 맵의 DATA. 출입구 짝, 돌 4개, 중복
static func report(data: Dictionary, ground: RefCounted) -> PackedStringArray  # [가설] 목표의 측정값
# src/geo/ground.gd, wall.gd, solids.gd  build는 넘겨받은 빈 조각에 물체를 직접 자식으로 붙인다
func setup(data: Dictionary) -> void; func build(piece: Node3D) -> void  # ground는 DATA 전체, wall은 walls의 한 행을 받는다. setup은 노드를 만들지 않는다
static func build(row: Dictionary, piece: Node3D) -> void  # solids.gd. solids와 links의 한 행
static func trace(pts: Array, step: float) -> Array[PackedFloat32Array]  # ground.gd. 능선과 길의 곡선. 행은 [x, y, z, 누적 길이, 나머지 열]
var origin: Vector2; var cell: float; var size: Vector2i; var heights: PackedFloat32Array  # ground.gd. heights[iz * size.x + ix]
func height(x: float, z: float) -> float; func floor_at(x: float, z: float) -> String  # ground.gd. 충돌 면의 높이. floor_at은 floor id, 벽 띠면 벽 id, 없으면 ""
func normal(x: float, z: float) -> Vector3  # ground.gd. height와 같은 삼각형의 법선. 배치 도구는 Land.normal을 써도 된다
func flood(state: PackedByteArray, open: PackedInt32Array, mark: int, shut: int, most: float) -> void  # ground.gd. 지형 검수와 배치 조회의 내부 계산. most는 경사각의 탄젠트. 시작 칸 목록 open을 비우며 state에 mark를 더한다
func point(u: float, y: float) -> Vector3; func stand(perch_id: String) -> Vector3  # wall.gd. 벽면 위의 점, cone과 fan에서 설 자리
# src/player/player.gd  CharacterBody3D, 그룹 "player", 원점은 발바닥. new, add_child, setup, place 순서로 부른다
signal climb_started(wall_id: String); signal topped(wall_id: String, gain: float); signal slipped(reason: String); signal landed(drop: float)  # reason은 "released"나 "stamina"
var camera: Camera3D; func setup(map: Node3D) -> void; func place(at: Transform3D) -> void; func carry_point() -> Transform3D  # place는 도착과 낙하 복귀에만 쓴다. carry_point는 벽에서는 허리, 그 밖에서는 손이다
# src/props/prop.gd  Area3D, 그룹 "prop". kind마다 이 파일을 잇는 파일 하나
signal state_changed(state: String); func state() -> String; func prompt() -> String; func interact() -> void  # 지금 쓸 수 없으면 prompt가 ""
func kick(from: Vector3) -> bool; func hit(from: Vector3) -> bool; func presence(inside: bool) -> void  # 받았으면 true. presence는 물리 틱마다 온다
var map: Node3D; var row: Dictionary; var id: String; var journey: Node; func setup(on_map: Node3D, data_row: Dictionary) -> void; func settle() -> void; func refresh() -> void
# src/map_root.gd  그룹 "map"
signal playable(); var data: Dictionary; var ground: RefCounted; var walls: Dictionary; var player: CharacterBody3D  # walls는 id → wall.gd
func piece(id: String) -> Node3D; func anchor(id: String) -> Vector3; func pins() -> Array; func props_of(kind: String) -> Array  # piece는 없으면 null
func swap_path(folder: String, id: String) -> String  # "art" 또는 "pieces". 없으면 빈 문자열. 경로를 찾아도 장면 유효성은 각 로더가 검사한다
func drop_carried() -> void; func drop_spot() -> Vector3; func where(row: Dictionary) -> Vector3; func on_floor(id: String, pos: Vector3) -> Vector3; func has_floor(pos: Vector3) -> bool
# src/journey.gd  /root/Journey
signal changed(key: String, id: String); signal notice(text: String); signal saved(prayer_id: String); signal boss_reached()
signal travel_started(from_map: String, to_map: String, portal_id: String); signal map_entered(map_id: String, entry_id: String)
var traveling: bool; func carried() -> String; func stacked() -> int; func marked(key: String, id: String) -> bool; func stone(id: String) -> Dictionary; func recorded_stones() -> PackedStringArray
func revealed(map_id: String) -> PackedInt32Array; func is_revealed(map_id: String, cell: int) -> bool; func has_save() -> bool; func resume() -> void
# 아래는 상태를 바꾸므로 JOURNEY 담당 파일(main, map_root, props)에서만 부른다. 상태를 바꾸는 함수 가운데 HUD가 부르는 것은 resume()뿐이다
func start_new() -> void; func travel(to_map: String, portal_id: String) -> void; func begin(map_id: String) -> PackedStringArray; func arrive(entry_id: String) -> void
func mark(key: String, id: String) -> bool; func lift(id: String) -> void; func set_down(map_id: String, pos: Vector3) -> void; func stack() -> void; func send_home(id: String) -> void
func reveal(map_id: String, cells: PackedInt32Array) -> void; func pray(prayer_id: String) -> void; func tell(text: String) -> void; func reach_boss() -> void
# src/view/blockout.gd, src/view/hud.gd
static func dress(map: Node3D) -> void; func setup(map: Node3D) -> void  # dress는 모든 조각에 Skin을, 맵에 Sky를 만든다
```
- `map_root.gd`는 구조 검사, 지면 계산, 높이 검사, 조각, prop, 물리 프레임 2회, prop을 바닥에 붙이기, 플레이어 배치, 물리 프레임 1회, `dress`, `Hud`, `playable`, `map_entered` 순서로 연다. 맵만 열어도 그동안 `traveling`이 true이고 플레이어는 입력을 무시한다. `Veil`은 시작할 때와 `travel_started`에 화면을 가리고, `map_entered` 뒤 0.6 s에 걸쳐 연다. 입력은 `map_entered`부터 받는다.
- `anchor()`는 prop의 지금 자리, 벽의 꼭대기 중앙, cone과 fan의 설 자리, floor의 가운데 점, arena의 `center`, 지물의 첫 `at`, 다리의 가운데를 준다. 능선, 경로, `rib`, `groove`, 없는 id는 오류다.
- `pins()`는 `{"id", "kind", "pos"}` 목록이다. 벽(발치 중앙), 출입구, 관문, 기도굴, 기단, 장인(`npc`), 중간보스 자리(`midboss`), 레버는 안개가 걷히면 뜬다. 돌은 여우가 알려 주거나 한 번 내려놓으면 뜬다. 필드 아이템은 안개가 걷혀도 표시하지 않는다. 여우가 알려 준 id는 안개 위에도 뜬다. 작은 지도에서는 화면 범위 안의 표시만 보인다. 챙긴 loot와 들거나 쌓은 돌은 빠진다. HUD는 돌출부 위치를 표시하지 않는다.
- HUD의 높이는 출발점(`start`)을 0으로 놓은 상대 높이다. `출발점 기준 +139 m`처럼 적으며 해발 고도가 아니다. 서로를 가리키는 같은 id의 출입구를 한자리로 보고 맵마다 따로인 y를 잇는다. 맵을 열 때 `maps/<map>_data.gd`의 `pos.y`로 셈하고 저장하지 않으므로, 출입구나 `start`의 y를 고치면 표시도 따라 바뀐다. 데이터와 `snapshot()`의 y는 그 맵만의 값 그대로다. 이웃 데이터가 없어 `start`까지 이어지지 않으면 `이 맵 기준`으로 그 y를 보인다.
- `changed`의 `key`는 `lesson`, `taken`, `found`, `met`, `opened`, `hinted`, `stones`, `fog`다. `id`는 `lesson`이면 `climb`이나 `fire`, `opened`면 다리, `fog`면 맵의 이름이고 나머지는 그 prop이다.
- 충돌 레이어는 1 `world`, 2 `climb`, 3 `player`, 4 `trigger`다. 지면과 지물은 1, 잡히는 벽은 1과 2, 플레이어는 3, prop은 4에 둔다. 소나무 수관은 비운다. 출입구, 관문, hint의 판정은 바닥 아래 2 m부터 위 6 m까지이고, `map_root`가 몸 가운데 한 점으로 물어 `presence()`로 알린다.

## 6. 진행 상태는 Journey만 바꾼다
```json
{"v": 1, "map": "b", "prayer": "b_prayer", "marks": {"lesson": ["climb", "fire"], "taken": [], "found": ["a_fox1"], "met": [], "opened": [], "hinted": []},
 "stones": {"a_stone1": {"at": "plinth"}, "b_stone1": {"at": "ground", "map": "b", "pos": [12.0, 48.5, -90.0]}}, "fog": {"a": [12, 13], "b": [], "c": []}}
```
- 같은 요청을 두 번 받아도 결과가 같다. `lesson`의 `climb`은 벽을 10 m 이상 올라 꼭대기에 서면, `fire`는 불씨로 표적을 멈추면 기록한다. 10 m는 그 벽에서 가장 낮았던 발 높이부터 재고, 돌출부에서 쉬어도 이어진다. 안개 칸은 `bounds` 모서리부터 10 m씩이고 번호는 `ix + iz * 256`이다. 0.25 s마다 반경 30 m를 밝힌다.
- 돌의 `at`은 `carried`, `ground`, `plinth`다. 기록에 없는 돌은 데이터의 `pos`에 있다. `carried`는 스테이지 전체에서 하나 이하이며 저장과 이어하기에서도 그 상태를 유지한다. `plinth`는 되돌리지 않는다. 쌓은 개수는 기록에서 세며 따로 저장하지 않는다.
- 돌을 지닌 채 벽을 오르내리고 출입구를 지날 수 있다. 떨어져 `safe`로 돌아와도 돌은 `carried` 그대로다. 맵은 돌의 출신이 아니라 이 기록을 보고 돌을 만든다. 놓을 때는 앞 0.9 m, 발밑, 뒤와 좌우 0.45 m 순으로 발보다 1.2 m 넘게 낮지 않은 바닥을 찾는다. 벽이 가로막으면 그 앞을 살핀다. 모두 실패하면 마지막 안전 지점의 바닥을 쓴다.
- 디스크에는 기도할 때만 쓴다. `user://s1.json.tmp`에 쓴 뒤 `user://s1.json`으로 이름을 바꾼다. 임시 파일만 남았으면 그것을 읽는다. 손에 든 돌은 저장본에도 `carried`로 적는다. 쓰지 못하면 이전 저장을 지키고 `notice`로 알린다. 맵만 열었을 때도 기도하면 이 파일을 덮어쓴다.
- 이어하기는 저장한 맵의 기도굴에서 시작한다. `v`, `map`과 `prayer`, 여섯 `marks`, 돌의 id와 자리, 안개 번호 중 하나라도 맞지 않으면 저장 전체를 없는 것으로 다룬다. 그 파일은 지우지 않지만 다음 기도가 덮어쓴다. `marks`와 `fog`의 모르는 id는 버리지 않는다. 기도굴이나 돌의 id를 바꾸면 이전 저장이 열리지 않는다. 판정표는 [save-compat.md](save-compat.md)에 있다.
- 저장하지 않는 것은 기도굴 밖의 위치, 기력, 칼, 불과 표적의 남은 시간, `safe`다. `resume()`과 새로 시작은 상태를 통째로 바꾸며 `changed`를 내지 않으므로, 듣는 쪽은 `map_entered`에서 다시 읽는다.
- 전환 중에 온 전환 요청은 무시한다. 대상 장면을 먼저 열어 보고, 실패하면 지금 맵에 남아 `notice`로 알린다. 그다음 `travel_started`, 0.35 s 대기, 장면 교체, 도착, `map_entered` 순서다. 도착한 출입구는 플레이어가 판정 밖으로 나간 뒤에 켜진다. 시작 지점은 `--entry`, 출입구, 저장한 기도굴, `default_entry` 순서로 고른다.

## 7. 조작과 움직임
|동작|패드 번호|키보드와 마우스|
|---|---|---|
|`move_left`, `move_right`, `move_forward`, `move_back`|왼쪽 스틱|A, D, W, S|
|`look_left`, `look_right`, `look_up`, `look_down`|오른쪽 스틱|방향키, 마우스 이동|
|`attack`, `jump`, `dodge`, `kick`|2, 3, 1, 0. 왼쪽 버튼부터 시계 방향|왼쪽 버튼, Space, Q, F|
|`run`, `interact`, `map`, `menu`|7(L3), 10(RB), 4, 6. 9(LB)는 본편 막기용으로 비운다|Shift, E, M, Esc|

- 아래 수치는 모두 `[가설]`이다. 캡슐은 반지름 0.35 m, 높이 1.8 m, 눈높이 1.6 m다. 걷기 4 m/s, 달리기 6 m/s다. 바닥 한계 40°, 점프 높이 1.2 m, 달려 뛰는 거리 4.2 m, 회피 0.35 s에 4 m다. `run`은 0.25 s 안에 떼면 스틱을 놓을 때까지, 길게 누르면 누르는 동안 달린다. `attack`, `jump`, `dodge`, `kick`, `interact`는 땅에 서 있을 때만 시작한다. `kill_y` 아래로 떨어지면 마지막 안전 지점 `safe`로 돌아간다. `safe`는 32° 이하이고 사방 0.7 m에 바닥이 있는 자리만 적는다.
- 등반은 스틱을 끝까지 밀어 위 1.6, 옆 1.4, 아래 2.2 m/s다. 기력 100은 그렇게 움직일 때 초당 4 줄고, 살살 밀면 간 거리만큼만 줄어든다. 한 통은 끝까지 밀면 25 s이고, 어떤 세기로 밀어도 위로 40 m, 옆으로 35 m, 아래로 55 m까지다. 멈추거나 막혀서 제자리면 그대로고, 설 수 있는 면에서 초당 40 찬다. 다 쓰면 떨어진다. 턱을 넘는 동안(`mantle`)에도 줄지만 그때는 떨어지지 않는다.
- 레이는 `world`로 쏘고 처음 맞은 물체가 `climb`에도 있을 때만 붙는다. 기울기 50~120°인 면을 향해 0.15 s 밀거나 공중에서 닿으면 붙는다. 미는 방향이 벽과 45° 안쪽이고 손발 넷이 모두 짚을 자리가 있어야 한다. 기력이 없으면 붙지 못한다. 손을 놓은 뒤 공중에서는 0.5 s 동안 다시 붙지 않는다.
- 벽에서는 접면을 따라 연속으로 움직이고 한 틱에 0.15 m 넘게 튀지 않는다. 잡히지 않는 쪽으로는 그 방향 성분만 멈춘다. `jump`는 벽에서 작동하지 않고 `dodge`는 손을 놓는다. 끝에 매달리거나 다음 발판으로 뛰는 동작은 없다. 위쪽 면이 40° 이하이고 캡슐이 들어가면 올라서며, 꼭대기와 돌출부에 같은 규칙을 쓴다. 그 면이 발에서 1.2 m 안으로 내려왔을 때 올라선다. 걷는 속도로 가장자리를 넘으면 벽을 보고 붙어 내려간다. 달리면 그대로 떨어진다. `topped`는 안쪽 8 m에 같은 벽이 없는 꼭대기에서만 나온다.
- `hand_l`, `hand_r`, `foot_l`, `foot_r` 네 접점은 매 틱 레이로 구하고 벽면과 5 cm 이내다. 멈추면 넷, 움직일 때는 둘 이상이 붙어 있다. `pose.gd`는 플레이어의 `Skin`이고 이 접점을 읽어 팔다리를 놓는다. 차이: 움직이다 막혀 서는 순간에는 최대 0.2 s 동안 넷이 안 될 수 있다([climb-camera.md](climb-camera.md)).
- 카메라는 세로 화각 65°, 지상 5.5 m, 등반 3.2 m다. 기본 시선은 땅 -8°, 벽 0°다. 끝까지 민 스틱은 초당 좌우 170°, 위아래 110°, 마우스는 1픽셀에 0.12° 돈다. 등반 기본 시야는 몸 위아래 약 2.3 m만 담고 저절로 위를 보지 않는다. 다음 돌출부는 직접 올려다봐야 찾는다. 직접 고른 시야는 벽에서 1.5 s 움직이는 동안 지키고 그 뒤 몸 높이로 천천히 돌아온다. 바깥을 본 채 붙거나 가장자리를 넘어 내려가면 몸 뒤로 돈다.
- 벽 아래와 매달린 자리에서 천정까지 올려다볼 수 있어야 한다. 차이: 처음 규격은 위로 75°였지만 코드는 57.5°에서 멈춘다. 화각의 절반 32.5°를 더하면 화면 위 끝이 이미 천정이다. 끝까지 올려다보면 회전축에서 8.5 m까지 물러나고, 뒤가 막힌 자리에서만 화각이 72°까지 넓어진다. 아래로는 65°까지다. 좁은 자리에서는 몸을 화면에 남기려고 실제 시선이 `cam_pitch`보다 낮을 수 있다. 값의 근거와 남은 위험은 [peek-check.md](peek-check.md)가 [climb-camera.md](climb-camera.md)보다 최신이다.
- `attack`은 칼을 뽑고 든 돌을 떨어뜨린다. 돌을 들거나 벽에 붙으면 칼을 넣는다. `attack`과 `interact`는 앞쪽 2.2 m, `kick`은 앞쪽 2 m 안의 prop에 가까운 순서로 보내고 처음 받은 하나에서 멈춘다. 앞쪽은 좌우 73°까지이고 발밑 0.5 m는 방향을 따지지 않는다. 발차기와 칼질은 0.36 s 동작이고 0.12 s에 닿는다. `interact`는 `prompt()`가 빈 prop을 건너뛰고 발밑의 돌을 먼저 든다. 받을 것이 없으면 든 돌을 내려놓는다. 피해, 콤보, 적 AI는 없다.
- 소원성취돌은 한 손에 드는 작은 돌이다. 땅과 공중에서는 손에 들고, 벽에 붙은 동안(`climb`, `mantle`)에는 허리에 찼다가 벽을 벗어나면 다시 손에 든다. 속도, 점프, 회피, 부착, 기력은 맨손과 같다. 손과 허리는 `carry_point()`가 주는 자리만 다르고 `Journey`의 기록은 모두 `carried`다. 돌은 `attack`으로 칼을 뽑거나 `interact`로 내려놓거나 쌓을 때만 몸을 떠난다. 두 입력 모두 벽에서는 시작되지 않으므로 오르는 도중에 잃지 않는다.

## 8. 검수 연결점과 미확인 사항
- `Journey`, 맵 루트, 플레이어에 읽기 전용 `snapshot() -> Dictionary`를 둔다. Journey는 6절의 형식에 `carried`, `stacked`, `traveling`을 더한다. 맵은 `map`, `entry`, `playable`, `pieces: {id: {kind, state, pos}}`, `pins`를 준다. `state`는 prop과 다리에만 있고 나머지는 빈 문자열이다.
- 플레이어는 `state`, `pos`, `vel`, `yaw`, `cam_yaw`, `cam_pitch`, `stamina`, `slope`, `wall`, `normal`, `contacts: [{limb, pos, normal, held}]`, `carrying`, `armed`, `focus`, `safe`를 준다. `state`는 `ground`, `air`, `climb`, `mantle`, `dodge`, `kick`, `swing`, `locked` 중 하나다. `locked`는 `traveling` 동안이다. 공중에서는 `normal`이 0이고, 벽 밖에서는 `contacts` 넷의 `held`가 모두 false다.
- 검사는 `Input`과 `--entry`로만 진행한다. `--entry`는 `start`, 출입구, 관문, 기도굴만 받는다. 순간이동, 무적, 속도 변경, 상태 쓰기용 검사 함수는 만들지 않는다.
- 본편은 `boss_reached`, `changed`, `snapshot()`에 연결한다. 보스전에서 돌아올 때는 `Journey.travel("c", "BOSS")`로 관문 6 m 안쪽에 세울 수 있다. 코드에서 읽은 경로이며 실행 기록은 없다.
- 플레이어를 본편 것으로 바꿀 때는 `map_root.gd`의 `Player`를 바꾼다. 본편 플레이어의 규격은 받지 못했다. 아래는 지금 코드가 전제하는 것이다.
  - **형식.** `Player.new()`로 만드는 `CharacterBody3D`이고 스크립트는 GDScript다. 장면(`PackedScene`)이면 `_place_player()`의 그 줄도 고친다. 맵은 `setup()`, `place()`, `carry_point()`, `global_position`, `topped`를 쓰고, HUD는 `snapshot()`, `topped`, `slipped`와 그 스크립트에 직접 적은 상수 `STAMINA`를 읽는다. 상수가 없으면 100으로 본다. `snapshot()`은 위의 키를 모두 준다. 그룹 `player`와 레이어 3에 두고, 카메라도 스스로 켠다.
  - **방향.** 루트의 원점은 발바닥이고 -Z가 몸의 앞이다. `place()`가 받는 자리와 `carry_point()`가 주는 자리도 -Z가 앞이다. yaw 0은 북쪽(-z)이고 양수는 서쪽으로 돈다. 모델의 앞이 +Z면 루트가 아니라 모델만 돌린다. 루트가 뒤집히면 돌이 등 뒤에 놓이고 지도의 화살표도 반대로 선다.
  - **입력.** `traveling` 동안 입력을 무시하고, `Journey.carried()`로 든 돌을 확인하고, `prop.gd` 머리말의 순서로 입력을 보낸다. `interact`는 발에서 0.5 m 안의 들 수 있는 돌이 가까운 순서보다 먼저다. 이 예외를 빠뜨리면 기도 자리에 겹쳐 놓인 돌을 그 위에서 들 수 없고 기도만 되풀이한다.
- 1스테이지에만 맞는 값은 `schema.gd`의 `DOORS`, `PER_MAP`, `NEIGHBORS`, `ENTRY`, `TAUGHT`와 돌 4개, `journey.gd`의 `FIRST_MAP`, `SAVE_PATH`, `TEMP_PATH`, `STAGE_STONES`와 `_blank()`의 맵 이름, `main.gd`의 제목, `hud.gd`와 `atlas.gd`의 산군전 문구다. 다른 스테이지로 늘릴 때 함께 바꾼다.
- 본편의 저장 형식과 아이템 id, 적의 크기와 공격 거리, 이 규격의 등반감은 확인하지 못했다. 이 문서는 2026-12-26의 코드를 읽고 맞춘 것이며 실행 결과가 아니다. 그날 [rock.md](rock.md), [peek-check.md](peek-check.md), [climb-camera.md](climb-camera.md), [save-compat.md](save-compat.md), [replacement.md](replacement.md)는 고친 코드를 아직 실행하지 않았다고 적고 있다. HUD의 상대 높이(5절)와 안내의 줄바꿈(4절)도 실행 전이다. 돌을 지닌 달리기와 등반(7절), 벽을 지나는 `carry`(4절)는 같은 날 바뀐 요구이며 실행해 확인한 기록이 아직 없다. 인수할 때 이 문서들의 확인 목록부터 돌린다.

## 9. 지난 결정
아래의 지난 결정은 효력이 없다. 이전 설계 기록과 검수 수치를 읽을 때만 참고한다. 바꾼 지시의 원문은 [brief.md](../brief.md#이전-지시-2026-12-26)에 있다.

|바꾼 날|지난 결정|지금|
|---|---|---|
|2026-12-26|돌을 들면 달리지 못하고(4 m/s) 벽에 붙지 못한다. 가장자리를 넘으면 그대로 떨어진다|맨손과 똑같이 움직인다(7절)|
|2026-12-26|`carry`는 돌마다 하나만 적고 벽을 지나지 않는다. 다른 운반로는 `side`로 적는다|돌마다 하나 이상이고 벽을 지나도 된다(4절)|
