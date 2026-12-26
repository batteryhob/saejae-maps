extends Node3D
## 맵 한 장을 데이터에서 세운다. 맵 장면은 이 스크립트와 data_script만 갖는다.
##
## 트리는 Pieces/<id>(지면, 벽, 지물, 다리), Props/<id>, Player와 표현(조각의 Skin, Sky, Hud)이다.
## 조각은 그룹 "piece"와 meta id, kind로 찾는다. 표현은 조각을 읽기만 하므로 지워도 결과가 같다.
##
## 아트 교체는 표현 담당이 art/<map>/<id>.tscn으로 하고, 충돌 교체는 여기서 pieces/<map>/<id>.tscn으로 한다.
## 두 경우 모두 id, 진행 상태, 연결은 데이터와 Journey에 남아 있어 바뀌지 않는다. docs/replacement.md
##
## 데이터만으로 정해지는 지면, 벽, 충돌은 맵을 떠나도 남겨 두고 다시 열 때 쓴다. docs/load.md

signal playable()

const Schema := preload("res://src/schema.gd")
const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
const Solids := preload("res://src/geo/solids.gd")
const Player := preload("res://src/player/player.gd")
const PROPS := {
	"start": preload("res://src/props/start.gd"),
	"portal": preload("res://src/props/portal.gd"),
	"gate": preload("res://src/props/gate.gd"),
	"prayer": preload("res://src/props/prayer.gd"),
	"plinth": preload("res://src/props/plinth.gd"),
	"stone": preload("res://src/props/stone.gd"),
	"loot": preload("res://src/props/loot.gd"),
	"fox": preload("res://src/props/fox.gd"),
	"npc": preload("res://src/props/npc.gd"),
	"fire": preload("res://src/props/fire.gd"),
	"dummy": preload("res://src/props/dummy.gd"),
	"lever": preload("res://src/props/lever.gd"),
	"hint": preload("res://src/props/hint.gd"),
}
# 표현은 없어도 되는 파일이라 preload하지 않는다. 빠지거나 깨져도 맵은 그대로 열린다.
const BLOCKOUT_PATH := "res://src/view/blockout.gd"
const HUD_PATH := "res://src/view/hud.gd"

const KEPT := 3  # 셈해 둔 것을 남기는 맵의 수. 한 스테이지의 세 맵을 오가는 동안에는 버리지 않는다

const LAYER_WORLD := 1 << 0
const LAYER_CLIMB := 1 << 1
const LAYER_TRIGGER := 1 << 3
const FLOOR_LIMIT_DEG := 40.0  # 플레이어의 바닥 한계와 같다
const BODY_CENTER := Vector3(0.0, 0.9, 0.0)
const ENTRY_KINDS: Array[String] = ["start", "portal", "gate", "prayer"]  # gate는 본편이 보스전에서 돌아올 때 쓴다
const DOOR_KINDS: Array[String] = ["portal", "gate"]
const ARRIVAL_INSET := 6.0  # 출입구 판정(앞뒤 2 m) 밖에서 도착한다
const CLIMB_LESSON_GAIN := 10.0
const FOG_CELL := 10.0
const FOG_REACH := 30.0
const FOG_PERIOD := 0.25
const TOLD_REACH := 22.0  # 여우가 걷어 주는 둘레. C의 펼친 지도에서 표시 하나가 가리는 반지름 11 m의 두 배다 [가설]
const LANDMARKS: Array[String] = ["portal", "gate", "prayer", "plinth", "npc", "lever"]  # 벽처럼 안개가 걷히면 지도에 뜬다
const DROP_AHEAD := 0.9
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
	if data_script != null:
		data = data_script.get_script_constant_map().get("DATA", {})
	var wishes: PackedStringArray = _journey.begin(data.get("map", ""))
	# Veil이 가린 화면을 한 번 그린 뒤 오래 걸리는 계산을 시작한다
	await get_tree().process_frame
	await get_tree().process_frame

	if data.is_empty():
		push_error("map: data_script에 const DATA가 없다: %s" % scene_file_path)
	_lapped = Time.get_ticks_msec()
	_made = _recall()
	var fresh := _made == null
	if data.is_empty() or (fresh and _report(Schema.check(data))):
		get_tree().quit(2)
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
	_report(_made.faults)  # 다시 연 맵도 같은 오류를 알린다
	_remember()
	print("[map %s] 지면 %d ms, 전체 %d ms, 시작 %s" % [
			data["map"], _spent.get("지면", 0), Time.get_ticks_msec() - clock, _entry])
	if fresh:
		_spent["벽(스레드)"] = _made.walls_ms
		_spent["높이 검사(스레드)"] = _made.check_ms
	print("[load %s] %s, ms %s" % [data["map"], "새로 셈함" if fresh else "셈해 둔 것을 씀", _spent])
	_open = true
	playable.emit()
	_journey.arrive(_entry)
	_clear_told()  # 표시만 있고 둘레가 안개인 예전 저장을 채운다. 도착을 알릴 때까지는 복원한 상태가 저장과 같다


func _physics_process(delta: float) -> void:
	if not _open or _journey.traveling:
		return
	_touch_triggers()
	_fog_clock -= delta
	if _fog_clock <= 0.0:
		_fog_clock = FOG_PERIOD
		_journey.reveal(data["map"], _cells_around(player.global_position))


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


## 데이터 id가 가리키는 자리. 놓인 물건은 지금 있는 곳을 준다.
func anchor(id: String) -> Vector3:
	var prop := get_node_or_null("Props/%s" % id) as Node3D
	if prop != null:
		return prop.global_position
	var row: Dictionary = _rows.get(id, {})
	match _lists.get(id, ""):
		"props":
			return where(row)  # 다른 맵에 가 있는 돌의 원래 자리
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
			return (row["from"] + row["to"]) * 0.5
	push_error("map %s: anchor를 줄 수 없는 id: %s" % [data["map"], id])
	return Vector3.ZERO


## 지도에 찍을 자리. 지형지물은 안개가 걷히면 뜨고, 숨은 것은 여우가 알려 줘야 뜬다.
## 숨은 것까지 안개로 열면 30 m 안을 지나기만 해도 보상이 드러나 찾을 이유가 사라진다.
func pins() -> Array:
	var told := _told()
	var out: Array = []
	for row: Dictionary in _list("walls"):
		var foot := _wall_middle(row, 2)
		if told.has(row["id"]) or _is_clear(foot):
			out.append({"id": row["id"], "kind": "wall", "pos": foot})
	for prop: Area3D in _folder("Props").get_children():
		var kind: String = prop.get_meta("kind")
		var known := told.has(prop.id)
		if kind in LANDMARKS:
			known = known or _is_clear(prop.global_position)
		elif kind == "stone":  # 직접 내려놓은 자리는 플레이어가 안다. 들거나 쌓은 돌은 찍지 않는다
			known = prop.state() == "rest" and (known or not _journey.stone(prop.id).is_empty())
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


## 읽기 전용. pos는 놓인 물건이면 지금 자리, 지형이면 anchor다. state가 없는 조각은 빈 문자열이다.
func snapshot() -> Dictionary:
	var pieces := {}
	for node: Node3D in _folder("Pieces").get_children():
		var id: String = node.get_meta("id")
		var kind: String = node.get_meta("kind")
		pieces[id] = {
			"kind": kind,
			"state": ("open" if node.visible else "shut") if kind == "link" else "",
			"pos": node.global_position if kind == "ground" else anchor(id),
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


# 돌 내려놓기 ---------------------------------------------------------------

## 든 돌을 내려놓는다. 플레이어가 attack과, 받을 물건이 없는 interact에서 부른다. 빈손이면 아무 일도 없다.
func drop_carried() -> void:
	var id: String = _journey.carried()
	if id == "":
		return
	var spot: Variant = drop_spot()
	if spot == null:
		_journey.send_home(id)
	else:
		_journey.set_down(data["map"], spot)


## 몸 앞 0.9 m에서 아래로 찾은 자리(Vector3). 아래가 비었거나 kill_y까지 바닥이 없으면 null이다.
## 앞이 설 수 없는 비탈이거나 되찾으러 갈 수 없는 곳이면 발밑을 본다. 돌을 잃는 자리는 만들지 않는다.
func drop_spot() -> Variant:
	var chest := player.global_position + Vector3.UP
	var ahead: Vector3 = -player.carry_point().basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var reach := DROP_AHEAD
	var block := _ray(chest, chest + ahead * (DROP_AHEAD + DROP_CLEARANCE))
	if not block.is_empty():  # 앞이 벽이면 벽 속으로 넣지 않고 그 앞에 놓는다
		reach = maxf(chest.distance_to(block["position"]) - DROP_CLEARANCE, 0.0)
	for from: Vector3 in [chest + ahead * reach, chest]:
		var hit := _ray(from, Vector3(from.x, data["kill_y"], from.z))
		if hit.is_empty():
			return null
		if _is_floor(hit) and _can_return_to(hit):
			return hit["position"]
	return null


## 플레이어가 지금 선 높이에서 점프로 닿거나, 길이 이어진다고 선언한 자리인가
func _can_return_to(hit: Dictionary) -> bool:
	var pos: Vector3 = hit["position"]
	if player.global_position.y - pos.y <= JUMP_HEIGHT:
		return true
	if not piece("ground").is_ancestor_of(hit["collider"]):  # 벽 꼭대기, 돌출부, 다리
		return true
	return ground.floor_at(pos.x, pos.z) != ""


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
		push_error("map %s: %s의 위아래 1 m 안에 설 바닥이 없다: %s" % [data["map"], id, pos])
		return pos
	return hit["position"]


func has_floor(pos: Vector3) -> bool:
	return not _floor_near(pos, 1.0).is_empty()


func _floor_near(pos: Vector3, reach: float) -> Dictionary:
	var hit := _ray(pos + Vector3.UP * (reach + 0.05), pos + Vector3.DOWN * (reach + 0.05))
	return hit if _is_floor(hit) else {}


func _is_floor(hit: Dictionary) -> bool:
	return not hit.is_empty() and rad_to_deg(hit["normal"].angle_to(Vector3.UP)) <= FLOOR_LIMIT_DEG


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD)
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
	_made.ground.setup(data)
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

## 검사 결과를 알리고, 오류가 있으면 true를 준다.
func _report(errors: PackedStringArray) -> bool:
	for line in errors:
		push_error("map %s: %s" % [data.get("map", "?"), line])
	return not errors.is_empty()


## 데이터의 목록 하나. 다리나 지물이 없는 맵은 그 키를 비워 둘 수 있다.
func _list(title: String) -> Array:
	return data.get(title, [])


func _index() -> void:
	for title: String in ["floors", "walls", "solids", "links", "arenas", "props"]:
		for row: Dictionary in _list(title):
			_rows[row["id"]] = row
			_lists[row["id"]] = title
	for wall: Dictionary in _list("walls"):
		for bump: Dictionary in wall.get("relief", []):
			_rows[bump["id"]] = wall
			_lists[bump["id"]] = "relief"


func _build_pieces() -> void:
	_raise("ground", "ground", Callable(ground, &"build"))
	for row: Dictionary in _list("walls"):
		var wall: RefCounted = walls[row["id"]]
		_raise(row["id"], "wall", Callable(wall, &"build"))
	for row: Dictionary in _list("solids"):
		_raise(row["id"], row["kind"], func(node: Node3D) -> void: Solids.build(row, node))
	for row: Dictionary in _list("links"):
		_raise(row["id"], "link", func(node: Node3D) -> void: Solids.build(row, node))
		_show_link(row["id"])
	_journey.changed.connect(_on_journey_changed)


## 조각 하나를 세운다. 쓸 수 있는 교체 장면이 있으면 빌더를 부르지 않는다.
func _raise(id: String, kind: String, build: Callable) -> void:
	var node := _replacement(id, kind)
	if node == null:
		node = _unfold(id, build)
	_tag(node, id, kind)
	_folder("Pieces").add_child(node)


## 빌더가 세운 충돌만 든 조각. 처음 세운 것을 PackedScene으로 남기고 다음부터는 그것을 펼친다.
## 펼친 조각은 모양 자원을 함께 쓰므로 삼각면을 다시 만들지 않는다. id, 다리의 열림, Skin은 담은 뒤에 붙어 남지 않는다.
func _unfold(id: String, build: Callable) -> Node3D:
	if _made.shells.has(id):
		return _made.shells[id].instantiate() as Node3D
	var node := Node3D.new()
	build.call(node)
	for part: Node in node.find_children("*", "", true, false):
		part.owner = node  # 조각을 owner로 둔 노드만 담긴다
	var shell := PackedScene.new()
	var error := shell.pack(node)
	if error == OK:
		_made.shells[id] = shell
	else:
		push_warning("map %s: %s 조각을 남기지 못해 다시 열 때 새로 세운다: %s" % [data["map"], id, error_string(error)])
	return node


func _build_props() -> void:
	for row: Dictionary in _list("props"):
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
	var node := _replacement(row["id"], row["kind"]) as Area3D
	if node == null:
		node = Area3D.new()
	node.set_script(PROPS[row["kind"]])  # 교체 장면은 모양만 가져온다. 판정은 늘 kind의 스크립트다
	_tag(node, row["id"], row["kind"])
	node.add_to_group("prop")
	_folder("Props").add_child(node)
	node.setup(self, row)


## pieces/<map>/<id>.tscn. 다른 맵에서 온 돌은 id 앞글자의 맵에서 찾는다.
## 길이나 판정을 끊을 장면은 이유를 알리고 버린다. null이면 부른 쪽이 기본 조각을 세운다.
func _replacement(id: String, kind: String) -> Node3D:
	var home: String = data["map"]
	if not _rows.has(id) and id != "ground":
		home = id.get_slice("_", 0)
	var path := "res://pieces/%s/%s.tscn" % [home, id]
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	var root: Node = scene.instantiate() if scene != null else null
	var idle: Array[String] = []
	var flaw := _flaw(root, id, kind, idle)
	if not idle.is_empty():
		push_warning("map %s: %s 교체 장면에 꺼졌거나 비어서 닿지 않는 것이 있다(%s): %s" % [
				data["map"], id, ", ".join(PackedStringArray(idle)), path])
	if flaw == "":
		return root as Node3D
	push_error("map %s: %s 교체 장면을 쓰지 않는다. %s: %s" % [data["map"], id, flaw, path])
	if root != null:
		root.free()
	return null


## 교체 장면을 쓰지 않을 이유. 없으면 빈 문자열이다. 닿지 않는 모양과 물체는 구멍일 수 있어 idle에 적는다.
## 노드의 종류, 레이어, 빈 모양까지만 안다. 자리와 크기, 면의 구멍은 걸어 봐야 안다.
func _flaw(root: Node, id: String, kind: String, idle: Array[String]) -> String:
	if root == null:
		return "장면을 열 수 없다"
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
		if node.process_mode != Node.PROCESS_MODE_INHERIT:  # 꺼 둔 물체는 물리 공간에 없고, 따로 켠 물체는 닫힌 다리에 남는다
			return "process_mode가 Inherit이 아니다(%s)" % node.name
		var body := node as CollisionObject3D
		if kind == "link" and body != null and body.disable_mode != CollisionObject3D.DISABLE_MODE_REMOVE:  # 이것도 닫힌 다리에 남는다
			return "disable_mode가 Remove가 아니다(%s)" % node.name
		if str(node.get_meta("id", id)) != id:  # player는 맞은 물체에서 위로 가장 가까운 id를 읽는다
			return "다른 조각의 id가 남아 있다(%s)" % node.name

	if is_prop:
		var area := root as Area3D
		if area == null:
			return "루트가 Area3D가 아니다"
		# 모양이 없으면 prop이 기본 판정을 만든다. 있으면 만들지 않으므로 그 가운데 쓸 것이 있어야 한다
		if area.get_shape_owners().is_empty() or _has_shape(area, true, idle):
			return ""
		return "루트에 판정으로 쓸 모양이 없다"

	if not root is Node3D:
		return "루트가 Node3D가 아니다"
	if kind == "ground" and root is CollisionObject3D:  # _can_return_to()는 맞은 물체가 지면의 자손인지 본다
		return "지면은 물체를 루트가 아니라 그 아래에 둔다"
	return _layer_flaw(nodes, kind, not _rows.get(id, {}).get("slick", []).is_empty(), idle)


## 충돌을 만드는 노드인가. GridMap, SoftBody3D, CSGShape3D는 CollisionObject3D가 아니면서 충돌을 만들므로 속성으로 찾는다.
static func _collides(node: Node) -> bool:
	if node is CSGShape3D:  # 충돌을 끈 것은 그림일 뿐이다
		return (node as CSGShape3D).use_collision
	return "collision_layer" in node


## 딛고 잡을 물체의 레이어가 어긋난 이유. 벽의 잡히는 면만 world와 climb을 함께 켜고, 젖은 면(wet)과 나머지는 world만 켠다.
## climb은 world로 맞은 면에만 통하는 표시다. world 없이 켠 물체는 몸도 손도 닿지 않으므로, 제대로 된 물체가 함께 있거나 모양이 비었어도 버린다.
static func _layer_flaw(nodes: Array, kind: String, wet: bool, idle: Array[String]) -> String:
	var grip := ""  # world와 climb을 켠 물체
	var plain := false  # world만 켠 물체가 있는가
	for node: Node in nodes:
		var body := node as StaticBody3D
		if body == null:
			continue
		if (body.collision_layer & (LAYER_WORLD | LAYER_CLIMB)) == LAYER_CLIMB:
			return "world 레이어 없이 climb 레이어를 켠 StaticBody3D가 있다(%s)" % body.name
		if not _has_shape(body, false, idle):
			continue
		if (body.collision_layer & LAYER_WORLD) == 0:
			if kind != "pine":  # 수관은 보이기만 하는 부피라 레이어를 비운다
				idle.append(str(body.name))
		elif (body.collision_layer & LAYER_CLIMB) != 0:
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


## 쓸 모양이 하나라도 있는가. 꺼졌거나 빈 것은 idle에 적는다.
## 들어섬은 몸 가운데의 한 점으로 물으므로 판정(zone)은 속이 찬 모양만 받는다.
static func _has_shape(body: CollisionObject3D, zone: bool, idle: Array[String]) -> bool:
	var found := false
	for slot in body.get_shape_owners():
		var whole := false
		if not body.is_shape_owner_disabled(slot):
			for i in body.shape_owner_get_shape_count(slot):
				whole = whole or _is_whole(body.shape_owner_get_shape(slot, i), zone)
		found = found or whole
		if not whole:
			idle.append("%s/%s" % [body.name, body.shape_owner_get_owner(slot).name])
	if body.get_shape_owners().is_empty():
		idle.append(str(body.name))
	return found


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


## 닫힌 다리는 보이지도 밟히지도 않는다. process_mode를 끄면 StaticBody3D가 물리 공간에서 빠진다.
## Skin은 조각의 자식이라 visible을 따라간다. 표현이 따로 켜고 끌 일은 없다.
func _show_link(id: String) -> void:
	var node := piece(id)
	var open: bool = _rows[id].get("open", true) or _journey.marked("opened", id)
	node.visible = open
	node.process_mode = Node.PROCESS_MODE_INHERIT if open else Node.PROCESS_MODE_DISABLED


func _on_journey_changed(key: String, id: String) -> void:
	if key == "opened" and _lists.get(id, "") == "links":
		_show_link(id)
	elif key == "found":  # 안개 주기를 기다리지 않는다. 곧바로 지도를 펴면 놀이가 멈춰 그 주기가 오지 않는다
		_clear_told()


# 시작과 표현 ---------------------------------------------------------------

func _choose_entry(wishes: PackedStringArray) -> String:
	for wish in wishes:
		if wish == "":
			continue
		if _lists.get(wish, "") == "props" and _rows[wish]["kind"] in ENTRY_KINDS:
			return wish
		push_warning("map %s: 시작 지점 %s가 이 맵에 없어 다음 후보를 쓴다" % [data["map"], wish])
	return data["default_entry"]


func _place_player() -> void:
	player = Player.new()
	_tag(player, "player", "player")
	player.name = "Player"
	add_child(player)
	# setup()은 트리에 붙은 뒤, place()보다 먼저 부른다. 셋 사이에 물리 틱은 없다.
	# 입력은 player만 읽고 prop의 interact, kick, hit과 drop_carried()로 보낸다. 여기서는 읽지 않는다.
	# 돌을 들었는지는 Journey.carried()가 정한다. player는 carry_point()로 손의 자리만 알려 준다.
	# Journey.traveling이 true인 동안 player는 입력을 무시한다. arrive()가 푼다.
	player.setup(self)
	player.place(_arrival(_entry))
	player.topped.connect(_on_topped)


## 출입구로 왔으면 판정 밖 6 m 안쪽에서 맵 안을 보고, 아니면 그 자리에서 yaw를 본다.
func _arrival(id: String) -> Transform3D:
	var pos := anchor(id)
	var facing := Basis(Vector3.UP, deg_to_rad(_rows[id].get("yaw", 0.0)))
	if _rows[id]["kind"] in DOOR_KINDS:
		facing = facing.rotated(Vector3.UP, PI)
		var inside := pos + facing * Vector3.FORWARD * ARRIVAL_INSET
		var hit := _floor_near(inside, ARRIVAL_INSET * tan(deg_to_rad(30.0)) + 1.0)
		if hit.is_empty() or ground.floor_at(inside.x, inside.z) == "":
			push_error("map %s: %s의 도착 자리가 길 밖이다: %s" % [data["map"], id, inside])
		if not hit.is_empty():
			pos = hit["position"]
	return Transform3D(facing, pos)


## 표현을 입힌다. 판정은 이미 끝난 뒤라 여기서 무엇이 실패해도 플레이 결과는 같다.
func _dress() -> void:
	var blockout := _view(BLOCKOUT_PATH)
	if blockout != null:
		blockout.dress(self)
	var hud_script := _view(HUD_PATH)
	if hud_script != null:
		var hud: Node = hud_script.new()
		hud.name = "Hud"
		add_child(hud)
		hud.setup(self)


func _view(path: String) -> GDScript:
	var script: GDScript = null
	if ResourceLoader.exists(path):
		script = load(path) as GDScript
	if script == null or not script.can_instantiate():
		push_warning("map: 표현 없이 연다. 쓸 수 없는 파일: %s" % path)
		return null
	return script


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


## 여우가 알려 준 자리가 안개 속이면 그 둘레를 걷는다. 여우를 찾은 순간과 맵에 도착한 뒤에 부른다.
## pins()에 있는 것만 따르므로 이미 챙기거나 쌓은 것의 빈자리는 걷지 않는다. 걷힌 자리도 건너뛰어 다시 열어도 그대로다.
func _clear_told() -> void:
	var told := _told()
	var shown := {}
	var goals: Array[Vector3] = []
	for pin: Dictionary in pins():
		shown[pin["id"]] = true
		if told.has(pin["id"]) and not _is_clear(pin["pos"]):
			goals.append(pin["pos"])
	if goals.is_empty():
		return
	var unseen := _unseen_cells(shown)
	for goal in goals:
		_journey.reveal(data["map"], _patch(goal, unseen))


## 아직 지도에 없는 벽과 지형지물의 칸. 함께 걷으면 여우가 알려 주지 않은 등반로와 표시까지 드러난다.
## 지도에서는 걷힌 칸의 가장자리가 옆 칸까지 번지므로, 벽은 중심이 한 칸 거리 안에 드는 칸을 모두 남겨 둔다.
func _unseen_cells(shown: Dictionary) -> Dictionary:
	var cells := {}
	for row: Dictionary in _list("walls"):
		if shown.has(row["id"]):
			continue
		var line: Array = row["line"]
		for i in range(1, line.size()):
			var from := Vector3(line[i - 1][0], 0.0, line[i - 1][1])
			var to := Vector3(line[i][0], 0.0, line[i][1])
			for step in ceili(from.distance_to(to)) + 1:  # 벽을 따라 1 m마다 짚는다
				for cell in _cells_around(from.move_toward(to, step), FOG_CELL):
					cells[cell] = true
	for prop: Area3D in _folder("Props").get_children():
		if prop.get_meta("kind") in LANDMARKS and not shown.has(prop.id):
			cells[_cell_at(prop.global_position)] = true
	return cells


## pos의 칸에서 TOLD_REACH 안의 이웃 칸으로 번진다. unseen에서 멈추므로 못 본 벽 너머로 넘어가지 않는다.
func _patch(pos: Vector3, unseen: Dictionary) -> PackedInt32Array:
	var near := _cells_around(pos, TOLD_REACH)
	var cells := PackedInt32Array([_cell_at(pos)])
	var at := 0
	while at < cells.size():
		for step: int in [1, -1, _journey.FOG_STRIDE, -_journey.FOG_STRIDE]:
			var next: int = cells[at] + step
			if near.has(next) and not unseen.has(next) and not cells.has(next):
				cells.append(next)
		at += 1
	return cells


## 10 m 칸 가운데 중심이 radius 안에 드는 칸. 번호는 ix + iz * 256이다.
func _cells_around(pos: Vector3, radius := FOG_REACH) -> PackedInt32Array:
	var bounds: Rect2 = data["bounds"]
	var here := (Vector2(pos.x, pos.z) - bounds.position) / FOG_CELL
	var reach := radius / FOG_CELL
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
	return _journey.is_revealed(data["map"], _cell_at(pos))


func _cell_at(pos: Vector3) -> int:
	var bounds: Rect2 = data["bounds"]
	var here := (Vector2(pos.x, pos.z) - bounds.position) / FOG_CELL
	return _cell(floori(here.x), floori(here.y))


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
