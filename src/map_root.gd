extends Node3D
## 맵 한 장을 데이터에서 세운다. 하류 이탈을 막는 맵은 장면에 플레이어 전용 OutletBoundary도 둔다.
##
## 트리는 Pieces/<id>(지면, 벽, 지물, 다리), Props/<id>, Player와 표현(조각의 Skin, Sky, Hud)이다.
## 조각은 그룹 "piece"와 meta id, kind로 찾는다. 표현은 조각을 읽기만 하므로 지워도 결과가 같다.
##
## 아트 교체는 표현 담당이 art/<map>/<id>.tscn으로 하고, 충돌 교체는 여기서 pieces/<map>/<id>.tscn으로 한다.
## 두 경우 모두 id, 진행 상태, 연결은 데이터와 Journey에 남아 있어 바뀌지 않는다. docs/replacement.md
## 데이터에 없는 건물을 덧지을 자리는 id가 annex인 조각 하나다. pieces/<map>/annex.tscn이 없는 맵에는 서지 않는다.
## 있어야 할 장면이 빠졌거나 데이터, 장면, 바닥이 잘못됐으면 다른 모양으로 메우지 않고 stop()으로 게임을 끝낸다.
##
## 데이터만으로 정해지는 지면, 벽, 충돌은 맵을 떠나도 남겨 두고 다시 열 때 쓴다. docs/load.md

signal playable()

const MapData := preload("res://src/map_data.gd")
const Schema := preload("res://src/schema.gd")
const Ground := preload("res://src/geo/ground.gd")
const Baked := preload("res://src/geo/baked.gd")
const Wall := preload("res://src/geo/wall.gd")
const Solids := preload("res://src/geo/solids.gd")
const Player := preload("res://src/player/player.gd")
const Blockout := preload("res://src/view/blockout.gd")
const Hud := preload("res://src/view/hud.gd")
const Marker := preload("res://src/props/marker.gd")
const PROPS := {
	"start": Marker,
	"portal": preload("res://src/props/portal.gd"),
	"gate": preload("res://src/props/gate.gd"),
	"prayer": preload("res://src/props/prayer.gd"),
	"plinth": preload("res://src/props/plinth.gd"),
	"stone": preload("res://src/props/stone.gd"),
	"loot": preload("res://src/props/loot.gd"),
	"fox": preload("res://src/props/fox.gd"),
	"npc": preload("res://src/props/npc.gd"),
	"kickrock": Marker, "splash": Marker, "leaf": Marker, "snow": Marker,
	"hint": preload("res://src/props/hint.gd"),
}
# 교체 장면이 꼭 있어야 하는 자리. kind는 모든 맵, <맵>/<id>는 그 맵의 것이다. 적지 않은 자리는 비어 있어도 된다.
const NEEDED := {
	"pieces": ["cave", "a/a_l1", "k/k_l1", "k/k_l2", "c/c_posts", "f/f_gate", "i/i_gate", "l/l_gwan", "o/o_gate", "b/annex", "d/annex", "e/annex", "g/annex",
		"h/annex", "i/annex", "j/annex", "l/annex", "m/annex"],
	"art": ["ground", "prayer", "plinth", "stone", "leaf", "snow", "gate",
		"a/a_l1", "b/b_l1", "f/f_l1", "k/k_l1", "k/k_l2", "d/d_pine1"],
}

const KEPT := 3  # 셈해 둔 것을 남기는 맵의 수. 한 스테이지의 세 맵을 오가는 동안에는 버리지 않는다

const LAYER_WORLD := 1 << 0
const LAYER_CLIMB := 1 << 1
const LAYER_TRIGGER := 1 << 3
const FLOOR_LIMIT_DEG := 40.0  # 플레이어의 바닥 한계와 같다
const BODY_CENTER := Vector3(0.0, 0.9, 0.0)
const ENTRY_KINDS: Array[String] = ["start", "portal", "gate", "prayer"]  # gate는 본편이 보스전에서 돌아올 때 쓴다
const DOOR_KINDS: Array[String] = ["portal", "gate"]
const ARRIVAL_INSET := 6.0  # 출입구 판정(앞뒤 2 m) 밖에서 도착한다
const ARRIVAL_REACH := ARRIVAL_INSET * tan(deg_to_rad(30.0)) + 1.0  # 그 사이가 30° 비탈이어도 바닥을 찾는다
const CLIMB_LESSON_GAIN := 10.0
const FOG_CELL := 10.0
const FOG_REACH := 30.0
const FOG_PERIOD := 0.25
const LANDMARKS: Array[String] = ["portal", "gate", "prayer", "plinth", "npc"]  # 벽처럼 안개가 걷히면 지도에 뜬다
const DROP_AHEAD := 0.9
const DROP_NEAR := 0.45  # 벼랑 끝에 걸터서면 몸의 축이 0.23 m까지 허공에 나간다. 그때 뒤와 옆에서 바닥을 찾는 거리
const DROP_CLEARANCE := 0.3  # 돌의 반지름
const JUMP_HEIGHT := 1.2

@export var data_script: Script

var data: Dictionary = {}
var ground: RefCounted  # ground와 walls는 다음 방문이 다시 쓴다. 읽기만 한다
var walls: Dictionary = {}  # 벽 id → wall.gd
var player: CharacterBody3D

var _rows: Dictionary = {}  # id → 데이터 행
var _lists: Dictionary = {}  # id → 그 행이 있는 목록. 돌출부는 "relief"이고 행은 돌출부가 붙은 벽이다
var _entry := ""
var _open := false
var _broken := false  # stop()을 불렀다. 맵을 열지 않는다
var _fog_clock := 0.0
var _made: Made
var _checking := -1  # 높이 검사를 맡긴 작업. 없거나 이미 거뒀으면 -1이다
var _spent := {}  # 단계 → 걸린 ms
var _lapped := 0  # 마지막으로 잰 시각

static var _kept: Array[Made] = []  # 최근에 연 맵부터

@onready var _journey: Node = get_node(^"/root/Journey")


## 데이터만으로 정해지는 것. 진행 상태, prop, 표현은 담지 않으므로 방문끼리 섞일 것이 없다.
class Made:
	var data: Dictionary
	var ground := Ground.new()
	var walls := {}
	var faults := PackedStringArray(["높이 검사를 끝내지 못했다"])  # 높이 검사의 결과. 검사가 끝나야 바뀐다
	var baked := false  # 지면을 새로 셈하지 않고 구워 둔 것을 읽었다
	var shells: Dictionary[String, PackedScene] = {}  # 조각 id → 빌더가 세운 충돌
	var walls_ms := 0  # 아래 둘은 작업자 스레드에서 걸린 시간
	var check_ms := 0

	func carve(rows: Array) -> void:
		var from := Time.get_ticks_msec()
		for row: Dictionary in rows:
			var wall := Wall.new()
			wall.setup(row)
			walls[row["id"]] = wall
		walls.make_read_only()
		walls_ms = Time.get_ticks_msec() - from

	func inspect(copy: Dictionary) -> void:
		var from := Time.get_ticks_msec()
		faults = Schema.check_built(copy, ground)
		check_ms = Time.get_ticks_msec() - from


func _ready() -> void:
	add_to_group("map")
	_journey.tree_exiting.connect(_forget)  # Journey는 게임이 꺼질 때 트리를 떠난다. 여는 도중에 꺼도 놓는다
	data = MapData.read(data_script)
	var wishes: PackedStringArray = _journey.begin(data.get("map", ""))
	# Veil이 가린 화면을 한 번 그린 뒤 오래 걸리는 계산을 시작한다
	await get_tree().process_frame
	await get_tree().process_frame

	_lapped = Time.get_ticks_msec()
	_made = _recall()
	var fresh := _made == null
	if data.is_empty():
		stop("data_script에 const DATA가 없다: %s" % scene_file_path)
	elif fresh:
		for fault in Schema.check(data):
			stop(fault)
	if _broken:
		return
	_lap("구조 검사")
	var clock := _lapped
	_index()
	if fresh:
		_calculate()
	ground = _made.ground
	walls = _made.walls

	_build_pieces()
	_lap("조각")
	_build_props()
	# 새 충돌이 물리 공간에 들어간 뒤에야 레이로 바닥을 찾을 수 있다
	await get_tree().physics_frame
	await get_tree().physics_frame
	for prop in _folder("Props").get_children():
		prop.settle()
	for door: Area3D in props_of("portal") + props_of("gate"):
		_arrival(door.id)  # 들어온 문이 아니어도 도착 자리에 바닥이 없으면 여기서 멈춘다
		if door.row.has("to") and MapData.of(door.row["to"]).is_empty():
			stop("%s 너머 %s 맵의 데이터를 열 수 없다" % [door.id, door.row["to"]])

	# 든 돌이 그리는 프레임마다 손의 자리를 물으므로, 프레임을 넘기기 전에 player부터 세운다
	_entry = _choose_entry(wishes)
	_place_player()
	# settle()이 옮긴 판정은 이 틱이 끝나야 물리 공간에 닿는다. 그 전에 열면 모두 태어난 원점에 겹친 채 잡힌다
	await get_tree().physics_frame
	_lap("배치")
	_dress()
	_lap("표현")
	_finish_check()
	_lap("검사 대기")
	for fault in _made.faults:
		stop(fault)
	if not _broken and not _is_dressed():
		stop("그림이나 화면 표시를 다 세우지 못했다")
	if _broken:
		return
	_remember()
	print("[map %s] 지면 %d ms, 전체 %d ms, 시작 %s" % [
			data["map"], _spent.get("지면", 0), Time.get_ticks_msec() - clock, _entry])
	if fresh:
		_spent["벽(스레드)"] = _made.walls_ms
		_spent["높이 검사(스레드)"] = _made.check_ms
	var how := "셈해 둔 것을 씀" if not fresh else "구운 지면을 씀" if _made.baked else "새로 셈함"
	print("[load %s] %s, ms %s" % [data["map"], how, _spent])
	_open = true
	playable.emit()
	if not _broken:  # 신호를 받아 마저 서던 그림이 stop()을 불렀을 수 있다
		_journey.arrive(_entry)


func _physics_process(delta: float) -> void:
	if not _open or _journey.traveling:
		return
	_touch_triggers()
	_fog_clock -= delta
	if _fog_clock <= 0.0:
		_fog_clock = FOG_PERIOD
		_journey.reveal(data["map"], _cells_around(player.global_position))


## 맵이 깨졌다. 다른 것으로 메우지 않고 까닭을 알린 뒤 게임을 끝낸다. 이 프레임이 마지막이라 _ready()의 다음 await는 돌아오지 않는다.
## 그림은 playable을 받은 자리에서, 다음 await 전에 부른다. 그래야 맵에 들어서기 전에 멈춘다.
func stop(fault: String) -> void:
	push_error("map %s: %s" % [data.get("map", "?"), fault])
	_broken = true
	_open = false
	get_tree().quit(2)


## 여는 도중에 맵이 사라져도 맡긴 검사를 거둔다.
func _exit_tree() -> void:
	_finish_check()


# 공개 조회 -----------------------------------------------------------------

## 조각이나 놓인 물건. 이 맵에 없거나 id가 비었으면 null이다.
func piece(id: String) -> Node3D:
	if id == "":
		return null
	if id == "player":
		return player
	for folder: String in ["Pieces", "Props"]:
		var node := get_node_or_null("%s/%s" % [folder, id])
		if node != null:
			return node as Node3D
	return null


## 다리의 시작점에서 끝점까지 수평 거리 비율로 구한 보행면의 중심선.
func link_point(row: Dictionary, u: float) -> Vector3:
	var pos: Vector3 = row.from.lerp(row.to, u)
	var bridge := piece(row.id)
	if bridge and bridge.has_method(&"deck_drop"):
		pos.y -= bridge.deck_drop(u)
	return pos


## 데이터 id가 가리키는 자리. 놓인 물건은 지금 있는 곳을 준다.
func anchor(id: String) -> Vector3:
	var prop := get_node_or_null("Props/%s" % id) as Node3D
	if prop != null:
		return prop.global_position
	var row: Dictionary = _rows.get(id, {})
	match _lists.get(id, ""):
		"props":
			return where(row)  # 적 후보 위치와 다른 맵에 가 있는 돌의 원래 자리
		"walls":
			return _wall_middle(row, 3)
		"relief":
			return walls[row["id"]].stand(id)
		"floors":
			return _floor_middle(row)
		"arenas":
			return row["center"]
		"solids":
			return Vector3(row["at"][0][0], row["at"][0][1], row["at"][0][2])
		"links":
			return link_point(row, 0.5)
	stop("anchor를 줄 수 없는 id: %s" % id)
	return Vector3.ZERO


## 지도에 찍을 자리. 벽과 지형지물은 안개가 걷히면 뜨고, 여우가 알려 준 곳은 안개 속에서도 뜬다.
## 안개는 플레이어의 발길로만 걷힌다. 여우를 찾아도 표시만 늘고 지형은 드러나지 않는다.
## 돌까지 안개로 열면 30 m 안을 지나기만 해도 보상이 드러나 찾을 이유가 사라진다.
func pins() -> Array:
	var told := _told()
	var out: Array = []
	for row: Dictionary in data["walls"]:
		var foot := _wall_middle(row, 2)
		if _is_clear(foot):
			out.append({"id": row["id"], "kind": "wall", "pos": foot})
	for prop: Area3D in _folder("Props").get_children():
		var kind: String = prop.get_meta("kind")
		var known := told.has(prop.id)
		if kind in LANDMARKS:
			known = known or _is_clear(prop.global_position)
		elif kind == "stone":  # 직접 내려놓은 자리는 플레이어가 안다. 들거나 쌓은 돌은 찍지 않는다
			known = prop.state() == "rest" and (known or not _journey.stone(prop.id).is_empty())
		if prop.row.get("role", "") == "midboss":  # 장인과 같은 npc지만 지도에서는 다른 표시를 쓴다
			kind = "midboss"
		if known and prop.visible:
			out.append({"id": prop.id, "kind": kind, "pos": prop.global_position})
	return out


## 찾은 여우가 알려 준 id. 지금도 찍을 것이 남아 있는지는 pins()가 가린다.
func _told() -> Dictionary:
	var ids := {}
	for fox: Area3D in props_of("fox"):
		if fox.state() == "found":
			for id: String in fox.row["reveals"]:
				ids[id] = true
	return ids


func props_of(kind: String) -> Array:
	return _folder("Props").get_children().filter(
		func(node: Node) -> bool: return node.get_meta("kind") == kind)


## 맵이 다 섰는가. 아직이면 playable을 기다린다. 멈춘 맵은 다시 거짓이다.
func is_playable() -> bool:
	return _open


## 읽기 전용. pos는 놓인 물건이면 지금 자리, 지형이면 anchor다. state가 없는 조각은 빈 문자열이다.
func snapshot() -> Dictionary:
	var pieces := {}
	for node: Node3D in _folder("Pieces").get_children():
		var id: String = node.get_meta("id")
		var kind: String = node.get_meta("kind")
		pieces[id] = {
			"kind": kind,
			"state": "",
			"pos": anchor(id) if _rows.has(id) else node.global_position,  # 지면과 annex는 데이터에 행이 없다
		}
	for prop: Area3D in _folder("Props").get_children():
		pieces[prop.id] = {"kind": prop.get_meta("kind"), "state": prop.state(), "pos": prop.global_position}
	return {
		"map": data.get("map", ""),
		"entry": _entry,
		"playable": _open,
		"pieces": pieces,
		"pins": pins() if _open else [],
	}


## id를 바꿀 장면 <folder>/<맵>/<id>.tscn. 충돌은 pieces, 그림은 art에서 찾고 없으면 빈 문자열이다.
func swap_path(folder: String, id: String) -> String:
	var path := "res://%s/%s.tscn" % [folder, _slot(id)]
	return path if ResourceLoader.exists(path) else ""


## 다른 맵에서 들고 온 돌은 id 앞글자의 맵에서 찾는다. 출입구처럼 밑줄이 없는 id는 이 맵의 것이다.
func _slot(id: String) -> String:
	return "%s/%s" % [id.get_slice("_", 0) if id.contains("_") else data["map"], id]


## 교체 장면으로 세울 자리인가. 비워 두면 안 되는 자리는 파일이 없어도 true라 open_swap()이 멈춘다.
func is_swapped(folder: String, id: String, kind: String) -> bool:
	return kind in NEEDED[folder] or _slot(id) in NEEDED[folder] or swap_path(folder, id) != ""


## 교체 장면을 연다. flaw는 쓰지 못할 까닭을 주고, 없으면 빈 문자열이다. 쓰지 못할 장면이면 멈추고 null을 준다. 그 자리는 비워 둔다.
func open_swap(folder: String, id: String, flaw: Callable) -> Node3D:
	var path := "res://%s/%s.tscn" % [folder, _slot(id)]
	var lost := _lost(path)
	var root: Node = load(path).instantiate() if lost == "" else null
	var why: String = flaw.call(root) if lost == "" else "없거나 깨진 파일이 있다(%s)" % lost
	if why == "":
		return root as Node3D
	stop("%s 교체 장면을 쓸 수 없다. %s: %s" % [id, why, path])
	if root != null:
		root.free()
	return null


## path와 그 장면이 쓰는 파일 가운데 없거나 깨진 첫 파일. 엔진은 빠진 파일을 로그에 적기만 하고 장면을 그대로 연다.
static func _lost(path: String) -> String:
	var made := load(path)
	if made == null or ((made is Script or made is PackedScene) and not made.can_instantiate()):
		return path
	if made is Script:
		return ""
	for part in ResourceLoader.get_dependencies(path):  # "경로"나 "uid::::경로"다
		var lost := _lost(part.get_slice("::", part.get_slice_count("::") - 1))
		if lost != "":
			return lost
	return ""


# 돌 내려놓기 ---------------------------------------------------------------

## 든 돌을 내려놓는다. interact를 받을 물건이 없을 때 플레이어가 부른다. 빈손이면 아무 일도 없다.
func drop_carried() -> void:
	if _journey.carried() != "":
		_journey.set_down(data["map"], drop_spot())


## 든 돌을 놓을 자리. 몸 앞, 발밑, 둘레 순으로 발에서 점프로 닿는 높이 안의 바닥을 찾는다.
## 돌출부나 벼랑 끝에서 내려놓아도 돌이 벽 아래로 떨어지지 않는다. 둘레가 다 비었으면 마지막으로 안전하게 선 자리다.
func drop_spot() -> Vector3:
	var chest := player.global_position + Vector3.UP
	var ahead: Vector3 = -player.carry_point().basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var beside := ahead.cross(Vector3.UP)
	for step: Vector3 in [ahead * DROP_AHEAD, Vector3.ZERO, ahead * -DROP_NEAR, beside * DROP_NEAR, beside * -DROP_NEAR]:
		var from := chest
		if step != Vector3.ZERO:
			var way := step.normalized()
			var reach := step.length()
			# 발은 경계 안에 있어도 손은 하류까지 뻗을 수 있다. 돌은 다시 주울 수 있는 쪽에 둔다.
			var block := _ray(chest, chest + way * (reach + DROP_CLEARANCE), player.collision_mask)
			if not block.is_empty():  # 막혔으면 벽 속으로 넣지 않고 그 앞에 놓는다
				reach = maxf(chest.distance_to(block["position"]) - DROP_CLEARANCE, 0.0)
			from += way * reach
		var hit := _ray(from, from + Vector3.DOWN * (1.0 + JUMP_HEIGHT))
		if _is_floor(hit):
			return hit["position"]
	var safe: Vector3 = player.snapshot()["safe"]
	return _floor_near(safe, 1.0).get("position", safe)  # 몸이 섰던 자리다. 발밑이 바위틈이면 붙일 면이 없다


# prop이 쓰는 자리 계산 -------------------------------------------------------

## 데이터의 pos. 돌출부 id면 그 위의 설 자리다.
func where(row: Dictionary) -> Vector3:
	var pos: Variant = row["pos"]
	if pos is String:
		return walls[_rows[pos]["id"]].stand(pos)
	return pos


## 데이터의 고도는 바닥과 1 m까지 어긋날 수 있다. 실제 충돌 면에 붙인다.
func on_floor(id: String, pos: Vector3) -> Vector3:
	var hit := _floor_near(pos, 1.0)
	if hit.is_empty():
		stop("%s의 위아래 1 m 안에 설 바닥이 없다: %s" % [id, pos])
		return pos
	return hit["position"]


func has_floor(pos: Vector3) -> bool:
	return not _floor_near(pos, 1.0).is_empty()


## 내려놓은 돌이 다시 놓일 바닥. 기록의 위아래 1 m를 넘으면 없는 것이다. _floor_near가 더 보는 5 cm는 주지 않는다.
func stone_floor(pos: Vector3) -> Dictionary:
	var hit := _ray(pos + Vector3.UP, pos + Vector3.DOWN)
	return hit if _is_floor(hit) else {}


func _floor_near(pos: Vector3, reach: float) -> Dictionary:
	var hit := _ray(pos + Vector3.UP * (reach + 0.05), pos + Vector3.DOWN * (reach + 0.05))
	return hit if _is_floor(hit) else {}


func _is_floor(hit: Dictionary) -> bool:
	return not hit.is_empty() and rad_to_deg(hit["normal"].angle_to(Vector3.UP)) <= FLOOR_LIMIT_DEG


func _ray(from: Vector3, to: Vector3, mask: int = LAYER_WORLD) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return get_world_3d().direct_space_state.intersect_ray(query)


# 셈하고 남기기 -------------------------------------------------------------

## 같은 데이터로 셈해 둔 것. 없으면 null이다.
func _recall() -> Made:
	for made: Made in _kept:
		if made.data == data:
			return made
	return null


## 지면과 벽을 셈하고 높이 검사를 맡긴다. 맡긴 검사는 _finish_check()가 거둔다.
## 벽을 지면보다 먼저 맡긴다. 지면의 작업이 남은 스레드를 채우고, 벽이 끝나면 그 스레드도 이어받는다.
## 벽과 검사는 차례로 돌며 사본을 읽는다. 데이터의 배열 하나를 두 스레드가 함께 읽는 때가 없다.
func _calculate() -> void:
	var copy := data.duplicate(true)
	_made = Made.new()
	_made.data = data
	var carving := WorkerThreadPool.add_task(Callable(_made, &"carve").bind(copy["walls"]), true, "walls")
	var solved := Baked.of(data)
	_made.ground.setup(data, solved)
	_made.baked = not solved.is_empty()
	_lap("지면")
	WorkerThreadPool.wait_for_task_completion(carving)
	_lap("벽 대기")
	_checking = WorkerThreadPool.add_task(Callable(_made, &"inspect").bind(copy), true, "check_built")


## 맡긴 검사가 끝나기를 기다린다. 작업 하나는 한 번만 거둘 수 있다.
func _finish_check() -> void:
	if _checking != -1:
		WorkerThreadPool.wait_for_task_completion(_checking)
		_checking = -1


## 다 연 맵만 남긴다. 가장 오래전에 연 것부터 버려 KEPT장을 넘지 않는다.
func _remember() -> void:
	_kept.erase(_made)
	_kept.push_front(_made)
	if _kept.size() > KEPT:
		_kept.resize(KEPT)


## 충돌 모양을 물리 서버가 닫히기 전에 놓는다.
func _forget() -> void:
	_kept.clear()


## 앞에서 잰 뒤로 주 스레드가 보낸 시간을 적는다.
func _lap(title: String) -> void:
	var now := Time.get_ticks_msec()
	_spent[title] = now - _lapped
	_lapped = now


# 세우기 -------------------------------------------------------------------

func _index() -> void:
	for title: String in ["floors", "walls", "solids", "links", "arenas", "props"]:
		for row: Dictionary in data[title]:
			_rows[row["id"]] = row
			_lists[row["id"]] = title
	for wall: Dictionary in data["walls"]:
		for bump: Dictionary in wall["relief"]:
			_rows[bump["id"]] = wall
			_lists[bump["id"]] = "relief"


func _build_pieces() -> void:
	_raise("ground", "ground", Callable(ground, &"build"))
	for row: Dictionary in data["walls"]:
		var wall: RefCounted = walls[row["id"]]
		_raise(row["id"], "wall", Callable(wall, &"build"))
	for row: Dictionary in data["solids"]:
		_raise(row["id"], row["kind"], func(node: Node3D) -> void: Solids.build(row, node))
	for row: Dictionary in data["links"]:
		_raise(row["id"], "link", func(node: Node3D) -> void: Solids.build(row, node))
	_raise("annex", "annex")


## 조각 하나를 세운다. 교체 장면으로 세울 자리면 빌더를 부르지 않는다. 빌더가 없는 조각은 장면이 있을 때만 선다.
func _raise(id: String, kind: String, build := Callable()) -> void:
	var node: Node3D
	if is_swapped("pieces", id, kind):
		node = open_swap("pieces", id, _flaw.bind(id, kind))
	elif build.is_valid():
		node = _unfold(id, build)
	if node != null:
		_tag(node, id, kind)
		_folder("Pieces").add_child(node)


## 빌더가 세운 충돌만 든 조각. 처음 세운 것을 PackedScene으로 남기고 다음부터는 그것을 펼친다.
## 펼친 조각은 모양 자원을 함께 쓰므로 삼각면을 다시 만들지 않는다. id와 Skin은 담은 뒤에 붙어 남지 않는다.
func _unfold(id: String, build: Callable) -> Node3D:
	if _made.shells.has(id):
		return _made.shells[id].instantiate() as Node3D
	var node := Node3D.new()
	build.call(node)
	for part: Node in node.find_children("*", "", true, false):
		part.owner = node  # 조각을 owner로 둔 노드만 담긴다
	var shell := PackedScene.new()
	var error := shell.pack(node)
	if error != OK:
		stop("%s 조각을 담지 못했다: %s" % [id, error_string(error)])
	_made.shells[id] = shell
	return node


func _build_props() -> void:
	for row: Dictionary in data["props"]:
		if row["kind"] == "gate":
			preload("res://src/geo/pass_limit.gd").install(self, data.map, row)
		if row["kind"] == "dummy":  # 적 후보는 맵 데이터와 anchor에만 남긴다
			continue
		if row["kind"] != "stone" or _is_here(row["id"]):
			_spawn(row)
	# 돌은 출신이 아니라 기록을 보고 만든다. 다른 맵에서 들고 온 돌과 쌓은 돌이 여기서 생긴다
	for id: String in _journey.recorded_stones():
		if piece(id) == null and _is_here(id):
			_spawn({"id": id, "kind": "stone"})


## 기록이 없는 돌은 데이터의 맵에, 든 돌과 쌓은 돌은 어느 맵에나, 내려놓은 돌은 그 맵에만 있다.
func _is_here(stone_id: String) -> bool:
	return _journey.stone(stone_id).get("map", data["map"]) == data["map"]


func _spawn(row: Dictionary) -> void:
	var id: String = row["id"]
	var kind: String = row["kind"]
	var node: Area3D
	if is_swapped("pieces", id, kind):
		node = open_swap("pieces", id, _flaw.bind(id, kind)) as Area3D
	else:
		node = Area3D.new()
	if node == null:
		return
	node.set_script(PROPS[kind])  # 교체 장면은 모양만 가져온다. 판정은 늘 kind의 스크립트다
	_tag(node, id, kind)
	_folder("Props").add_child(node)
	node.setup(self, row)


## 충돌 장면을 쓰지 못할 까닭. 없으면 빈 문자열이다.
## 노드의 종류, 레이어, 빈 모양까지만 안다. 자리와 크기, 면의 구멍은 걸어 봐야 안다.
func _flaw(root: Node, id: String, kind: String) -> String:
	var is_prop := PROPS.has(kind)
	var nodes: Array = root.find_children("*", "", true, false)
	nodes.append(root)
	for node: Node in nodes:  # 하나라도 있으면 안 되는 것. 있어야 하는 것은 그 아래에서 본다
		if node is Camera3D:
			return "카메라가 들어 있다(%s)" % node.name
		if node is Viewport:  # 안의 물체는 맵과 다른 물리 공간에 들어가 몸도 광선도 닿지 않을 수 있다
			return "SubViewport가 들어 있다(%s)" % node.name
		# 충돌은 물건이면 루트, 지형이면 StaticBody3D만 만든다. 나머지를 지나치면 알림 없이 몸을 밀거나 벽으로 잡힌다
		if _collides(node) and (node != root if is_prop else node.get_class() != "StaticBody3D"):
			return "%s 충돌이 있다(%s: %s)" % [
					"루트 말고도" if is_prop else "StaticBody3D가 아닌", node.name, node.get_class()]
		if node.process_mode != Node.PROCESS_MODE_INHERIT:  # 꺼 둔 물체는 물리 공간에 없다
			return "process_mode가 Inherit이 아니다(%s)" % node.name
		if str(node.get_meta("id", id)) != id:  # player는 맞은 물체에서 위로 가장 가까운 id를 읽는다
			return "다른 조각의 id가 남아 있다(%s)" % node.name

	if is_prop:
		var area := root as Area3D
		if area == null:
			return "루트가 Area3D가 아니다"
		return "" if area.get_shape_owners().is_empty() else _hole(area, true)  # 모양이 없으면 prop이 기본 판정을 만든다

	if not root is Node3D:
		return "루트가 Node3D가 아니다"
	if kind == "ground" and root is CollisionObject3D:  # 구획별 물체를 묶는 빈 루트다. docs/replacement.md
		return "지면은 물체를 루트가 아니라 그 아래에 둔다"
	return _layer_flaw(nodes, kind, kind == "wall" and not _rows[id]["slick"].is_empty())


## 충돌을 만드는 노드인가. GridMap, SoftBody3D, CSGShape3D는 CollisionObject3D가 아니면서 충돌을 만들므로 속성으로 찾는다.
static func _collides(node: Node) -> bool:
	if node is CSGShape3D:  # 충돌을 끈 것은 그림일 뿐이다
		return (node as CSGShape3D).use_collision
	return "collision_layer" in node


## 딛고 잡을 물체의 레이어나 모양이 어긋난 이유. 벽의 잡히는 면만 world와 climb을 함께 켜고, 젖은 면(wet)과 나머지는 world만 켠다.
## climb은 world로 맞은 면에만 통하는 표시다. world 없이 켠 물체는 몸도 손도 닿지 않는다.
static func _layer_flaw(nodes: Array, kind: String, wet: bool) -> String:
	var grip := ""  # world와 climb을 켠 물체
	var plain := false  # world만 켠 물체가 있는가
	for node: Node in nodes:
		var body := node as StaticBody3D
		if body == null:
			continue
		var hole := _hole(body, false)
		if hole != "":
			return hole
		var climbs := (body.collision_layer & LAYER_CLIMB) != 0
		if (body.collision_layer & LAYER_WORLD) == 0:
			if climbs or kind != "pine":  # 수관은 보이기만 하는 부피라 레이어를 비운다
				return "world 레이어를 끈 StaticBody3D가 있다(%s)" % body.name
		elif climbs:
			grip = str(body.name)
		else:
			plain = true
	if kind != "wall" and grip != "":
		return "벽이 아닌데 climb 레이어가 켜져 있다(%s)" % grip
	if kind == "wall" and grip == "":
		return "world와 climb 레이어를 함께 켠 StaticBody3D가 없다"
	if not plain and (kind != "wall" or wet):
		return "%sworld 레이어만 켠 StaticBody3D가 없다" % ("젖은 면에 쓸, " if wet else "")
	return ""


## 꺼졌거나 비어서 몸도 광선도 지나치는 모양을 알린다. 없으면 빈 문자열이다.
## 들어섬은 몸 가운데의 한 점으로 물으므로 판정(zone)은 속이 찬 모양만 받는다.
static func _hole(body: CollisionObject3D, zone: bool) -> String:
	if body.get_shape_owners().is_empty():
		return "모양이 없는 물체가 있다(%s)" % body.name
	for slot in body.get_shape_owners():
		var whole := not body.is_shape_owner_disabled(slot) and body.shape_owner_get_shape_count(slot) > 0
		for i in body.shape_owner_get_shape_count(slot):
			whole = whole and _is_whole(body.shape_owner_get_shape(slot, i), zone)
		if not whole:
			return "꺼졌거나 비어서 닿지 않는 모양이 있다(%s/%s)" % [body.name, body.shape_owner_get_owner(slot).name]
	return ""


static func _is_whole(shape: Shape3D, zone: bool) -> bool:
	if shape is ConvexPolygonShape3D:
		return (shape as ConvexPolygonShape3D).points.size() > 3
	if shape is ConcavePolygonShape3D:
		return not zone and not (shape as ConcavePolygonShape3D).get_faces().is_empty()
	return not zone or shape.get_class() in ["BoxShape3D", "SphereShape3D", "CapsuleShape3D", "CylinderShape3D"]


func _tag(node: Node, id: String, kind: String) -> void:
	node.name = id
	node.set_meta("id", id)
	node.set_meta("kind", kind)
	node.add_to_group("piece")


func _folder(title: String) -> Node:
	var node := get_node_or_null(title)
	if node == null:
		node = Node3D.new()
		node.name = title
		add_child(node)
	return node


# 시작과 표현 ---------------------------------------------------------------

func _choose_entry(wishes: PackedStringArray) -> String:
	for wish in wishes:
		if wish == "":
			continue
		if _lists.get(wish, "") == "props" and _rows[wish]["kind"] in ENTRY_KINDS:
			return wish
		stop("시작 지점 %s가 이 맵에 없다" % wish)
	return data["default_entry"]


func _place_player() -> void:
	player = Player.new()
	_tag(player, "player", "player")
	player.name = "Player"
	add_child(player)
	# setup()은 트리에 붙은 뒤, place()보다 먼저 부른다. 셋 사이에 물리 틱은 없다.
	# 입력은 player만 읽고 prop의 interact()와 drop_carried()로 보낸다. 여기서는 읽지 않는다.
	# 돌을 들었는지는 Journey.carried()가 정한다. player는 carry_point()로 손의 자리만 알려 준다.
	# Journey.traveling이 true인 동안 player는 입력을 무시한다. arrive()가 푼다.
	player.setup(self)
	player.place(_arrival(_entry))
	player.topped.connect(_on_topped)


## 출입구로 왔으면 판정 밖 6 m 안쪽에서 맵 안을 보고, 아니면 그 자리에서 yaw를 본다.
## 도착 자리에 길바닥이 없으면 멈춘다. 그대로 열면 떨어졌다 돌아올 때마다 문을 지나 두 맵을 끝없이 오간다.
func _arrival(id: String) -> Transform3D:
	var pos := anchor(id)
	var facing := Basis(Vector3.UP, deg_to_rad(_rows[id].get("yaw", 0.0)))
	if _rows[id]["kind"] in DOOR_KINDS:
		facing = facing.rotated(Vector3.UP, PI)
		pos += facing * Vector3.FORWARD * ARRIVAL_INSET
		var hit := _floor_near(pos, ARRIVAL_REACH)
		if hit.is_empty() or ground.floor_at(pos.x, pos.z) == "":
			stop("%s의 도착 자리에 설 길바닥이 없다: %s" % [id, pos])
		else:
			pos = hit["position"]
	return Transform3D(facing, pos)


## 표현을 입힌다. 판정은 이미 끝난 뒤라 여기서 무엇을 그려도 플레이 결과는 같다.
func _dress() -> void:
	Blockout.dress(self)
	var hud := Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(self)


## 조각마다 그림이 있고 하늘과 HUD가 섰는가. 표현의 스크립트가 깨지면 엔진은 그 함수만 그치고 나머지를 이어 간다.
func _is_dressed() -> bool:
	var pieces := _folder("Pieces").get_children() + _folder("Props").get_children() + [player]
	return has_node(^"Sky") and has_node(^"Hud") and pieces.all(func(node: Node) -> bool: return node.has_node(^"Skin"))


# 재생 중 ------------------------------------------------------------------

func _on_topped(_wall_id: String, gain: float) -> void:
	if gain >= CLIMB_LESSON_GAIN:
		_journey.mark("lesson", "climb")


## 몸 가운데를 품은 판정을 한 번에 물어 각 prop에 알린다. 겹침 신호와 달리 순간 이동 직후에도 늦지 않다.
func _touch_triggers() -> void:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = player.global_position + BODY_CENTER
	query.collision_mask = LAYER_TRIGGER
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var touched := {}
	for hit in get_world_3d().direct_space_state.intersect_point(query):
		touched[hit["collider"]] = true
	for prop in _folder("Props").get_children():
		prop.presence(touched.has(prop))


## 10 m 칸 가운데 중심이 FOG_REACH 안에 드는 칸. 번호는 ix + iz * 256이다.
func _cells_around(pos: Vector3) -> PackedInt32Array:
	var bounds: Rect2 = data["bounds"]
	var here := (Vector2(pos.x, pos.z) - bounds.position) / FOG_CELL
	var reach := FOG_REACH / FOG_CELL
	var last := Vector2i((bounds.size / FOG_CELL).ceil()) - Vector2i.ONE
	var low := Vector2i((here - Vector2(reach, reach)).floor()).clamp(Vector2i.ZERO, last)
	var high := Vector2i((here + Vector2(reach, reach)).floor()).clamp(Vector2i.ZERO, last)
	var cells := PackedInt32Array()
	for iz in range(low.y, high.y + 1):
		for ix in range(low.x, high.x + 1):
			if here.distance_to(Vector2(ix + 0.5, iz + 0.5)) <= reach:
				cells.append(_cell(ix, iz))
	return cells


func _is_clear(pos: Vector3) -> bool:
	var bounds: Rect2 = data["bounds"]
	var here := (Vector2(pos.x, pos.z) - bounds.position) / FOG_CELL
	return _journey.is_revealed(data["map"], _cell(floori(here.x), floori(here.y)))


func _cell(ix: int, iz: int) -> int:
	return ix + iz * _journey.FOG_STRIDE


## 벽 선을 따라 절반 간 자리. column 2는 발치, 3은 꼭대기의 고도다.
static func _wall_middle(row: Dictionary, column: int) -> Vector3:
	var line: Array = row["line"]
	var spans := PackedFloat32Array()
	var left := 0.0
	for i in range(1, line.size()):
		spans.append(Vector2(line[i - 1][0], line[i - 1][1]).distance_to(Vector2(line[i][0], line[i][1])))
		left += spans[-1] * 0.5
	for i in spans.size():
		if left <= spans[i] or i == spans.size() - 1:
			var a: Array = line[i]
			var b: Array = line[i + 1]
			var t := clampf(left / spans[i], 0.0, 1.0)
			return Vector3(lerpf(a[0], b[0], t), lerpf(a[column], b[column], t), lerpf(a[1], b[1], t))
		left -= spans[i]
	return Vector3.ZERO


static func _floor_middle(row: Dictionary) -> Vector3:
	if row["kind"] != "pad":
		var pts: Array = row["pts"]
		var mid: Array = pts[pts.size() >> 1]
		return Vector3(mid[0], mid[1], mid[2])
	var center := Vector2.ZERO
	for corner: Array in row["poly"]:
		center += Vector2(corner[0], corner[1])
	center /= row["poly"].size()
	return Vector3(center.x, row["y"], center.y)
