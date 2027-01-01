extends Node
## 스테이지 진행의 유일한 주인. 오토로드 /root/Journey.
## 오래가는 상태는 여기서만 바뀐다. 다른 파일은 신호를 듣고 조회만 하며, 같은 요청을 두 번 받아도 결과가 같다.
## 맵, 플레이어, 표현의 노드를 찾지 않는다. 필요한 값은 인자로 받고, 맵을 열거나 저장을 읽고 쓸 때만 맵 데이터와 대조한다.
## 한 번에 한 스테이지의 진행만 든다. 저장 파일도 스테이지마다 따로 있고, 서로의 맵과 id는 받지 않는다.

## key는 MARKS의 이름, "stones", "fog" 중 하나다. id는 lesson이면 "climb", fog면 맵 이름이다.
signal changed(key: String, id: String)
signal notice(text: String)
signal saved(prayer_id: String)
signal boss_reached()
signal travel_started(from_map: String, to_map: String, portal_id: String)
signal map_entered(map_id: String, entry_id: String)

const MapData := preload("res://src/map_data.gd")
const VERSION := 1
const STAGES := {1: ["a", "b", "c"], 2: ["d", "e", "f"], 3: ["g", "h", "i"], 4: ["j", "k", "l"], 5: ["m", "n", "o"]}  # 스테이지마다 맵을 진행 순서로 적는다. 새로 시작하면 첫 맵이 열린다
const SAVE_PATH := "user://s%d.json"  # 번호는 스테이지다
const TEMP_PATH := "user://s%d.json.tmp"
const MAP_PATH := "res://maps/%s.tscn"
const MARKS := {"lesson": "", "taken": "loot", "found": "fox", "met": "npc", "hinted": "hint"}  # 기록의 이름 → 그 id로 맵에 놓인 prop의 kind. lesson은 물건 대신 배운 것을 적는다
# 예전 저장에 남은 기록은 같은 스테이지에서만 읽고 보존한다. 지금 쓰는 지물로 취급하지 않는다.
const OLD_HINTS := {1: ["a_hint4", "a_hint5", "a_hint6"], 2: ["d_hint1"], 3: ["g_hint2"], 4: ["j_hint2"], 5: ["m_hint1"]}
const VEIL_SECONDS := 0.35  # Veil이 화면을 다 가릴 때까지 기다리는 시간
const FOG_STRIDE := 256  # 안개 칸 번호는 ix + iz * 256
const STAGE_STONES := 4  # 기획서의 스테이지 최대치. 맵 데이터에 돌이 더 있어도 저장은 이보다 많이 받지 않는다

var traveling := false  # 전환과 맵 준비 중에는 true. 플레이어는 그동안 입력을 무시한다
var stage := 1  # 지금 스테이지. 밖에서는 읽기만 한다. 아래 진행과 어긋나지 않게 _adopt()에서만 함께 바꾼다

var _map := ""
var _prayer := ""
var _marks: Dictionary = {}  # MARKS의 이름 → {id: true}
var _stones: Dictionary = {}  # id → {"at"}, ground면 {"at", "map", "pos": Vector3}. 없으면 데이터의 자리에 있다
var _fog: Dictionary = {}  # 맵 이름 → {칸 번호: true}
var _asked := ""  # --entry. 처음 뜨는 맵이 한 번 쓴다
var _portal := ""  # 방금 지난 출입구. 다음에 뜨는 맵이 한 번 쓴다
var _unheard := PackedStringArray()  # 전환 중에 난 알림. 들을 HUD가 아직 없어 도착할 때까지 쥐고 있는다


## 맵 장면을 바로 열면 이 빈 상태로 시작한다. 디스크의 저장은 resume()만 읽으므로 검사가 남의 저장에 좌우되지 않는다.
## --stage는 제목 화면이 처음 보일 스테이지다. 적지 않으면 1이고, 잘못 적으면 까닭을 알리고 게임을 끝낸다.
func _init() -> void:
	var number := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--entry="):
			_asked = arg.trim_prefix("--entry=")
		elif arg.get_slice("=", 0) == "--stage":
			var asked := arg.trim_prefix("--stage").trim_prefix("=")
			number = asked.to_int() if asked.is_valid_int() else 0  # to_int()만 쓰면 "2x"도 2가 된다
			if not STAGES.has(number):
				push_error("journey: %s: --stage=에는 %s 가운데 하나를 적는다" % [arg, STAGES.keys()])
				(Engine.get_main_loop() as SceneTree).quit(2)  # 아직 트리 밖이라 get_tree()가 없다
				return
	_adopt(_blank(number))


# 조회 ---------------------------------------------------------------------

## 그 맵이 속한 스테이지. 목록에 없는 맵(계약서 4절의 시험 맵)은 0이고 지금 스테이지를 그대로 쓴다.
static func stage_of(map_id: String) -> int:
	for number: int in STAGES:
		if map_id in STAGES[number]:
			return number
	return 0


func carried() -> String:
	for id: String in _stones:
		if _stones[id]["at"] == "carried":
			return id
	return ""


## 쌓은 개수는 기록에서 센다. 따로 저장하면 둘이 어긋날 수 있다.
func stacked() -> int:
	var count := 0
	for id: String in _stones:
		if _stones[id]["at"] == "plinth":
			count += 1
	return count


func revealed(map_id: String) -> PackedInt32Array:
	var cells: Dictionary = _fog.get(map_id, {})
	return PackedInt32Array(cells.keys())


## 지금 스테이지의 저장만 본다.
func has_save() -> bool:
	return not _read_save(stage).is_empty()


## 6절의 저장 형식에 stage, carried, stacked, traveling을 더한 읽기 전용 사본
func snapshot() -> Dictionary:
	var out := _pack()
	out["stage"] = stage
	out["carried"] = carried()
	out["stacked"] = stacked()
	out["traveling"] = traveling
	return out


# 전환 ---------------------------------------------------------------------

## 지금 스테이지의 마지막 기도에서 이어 한다. 저장이 없거나 깨졌으면 아무것도 바꾸지 않는다.
func resume() -> void:
	if traveling:
		return
	var state := _read_save(stage)
	if state.is_empty():
		push_warning("journey: 이어할 저장이 없다")
		return
	_cross(state["map"], "", state)


# 여기부터는 JOURNEY 담당 파일(main, map_root, props)만 부른다 -------------------

## 제목 화면에서 스테이지를 고른다. 바꿨을 때만 true.
## 맵이 열린 뒤에는 받지 않는다. 하던 진행만 사라지고 맵은 그대로 남아 두 스테이지가 섞인다.
func choose_stage(number: int) -> bool:
	if traveling or _map != "" or number == stage or not STAGES.has(number):
		return false
	_adopt(_blank(number))
	return true


## 지금 스테이지를 새로 시작한다. 디스크의 저장은 다음 기도까지 그대로 둔다.
func start_new() -> void:
	if not traveling:
		_cross(STAGES[stage][0], "", _blank(stage))


func travel(to_map: String, portal_id: String) -> void:
	if not traveling:
		_cross(to_map, portal_id, {})


## 맵이 뜨기 시작했다. 시작 지점 후보를 우선순위대로 준다. 맵은 그중 자기에게 있는 첫 id를 쓴다.
## 맵 장면을 바로 열었으면 고른 스테이지보다 열린 맵을 따른다. 다른 스테이지의 진행은 들고 들어가지 않는다.
func begin(map_id: String) -> PackedStringArray:
	traveling = true  # 맵 장면만 바로 열었을 때도 준비가 끝날 때까지 입력을 막는다
	if _is_foreign(map_id, stage):
		_adopt(_blank(stage_of(map_id)))
	_map = map_id
	var wishes := PackedStringArray([_asked, _portal, _prayer])
	_asked = ""
	_portal = ""
	return wishes


## 맵이 준비됐다. 입력을 먼저 풀고 Veil을 연다. 준비하는 동안 난 알림은 이제 HUD가 듣는다.
func arrive(entry_id: String) -> void:
	traveling = false
	map_entered.emit(_map, entry_id)
	for text in _unheard:
		notice.emit(text)
	_unheard.clear()


## fresh가 비어 있지 않으면 화면이 가려진 뒤 그 상태로 갈아 끼운다.
func _cross(to_map: String, portal_id: String, fresh: Dictionary) -> void:
	var scene := _load_map(to_map)
	if scene == null:
		return
	traveling = true
	get_tree().paused = false  # 일시정지 메뉴에서도 이어하기를 부를 수 있다
	travel_started.emit(_map, to_map, portal_id)
	await get_tree().create_timer(VEIL_SECONDS).timeout
	if not fresh.is_empty():
		_adopt(fresh)
	_portal = portal_id
	var error := get_tree().change_scene_to_packed(scene)
	if error != OK:
		push_error("journey: %s 맵으로 바꾸지 못했다: %s" % [to_map, error_string(error)])
		get_tree().quit(2)


## 저장을 받을 때와 같은 기준으로 맵을 가린다. 다른 스테이지의 맵은 없는 맵과 같다.
## 열지 못하면 갈 곳이 없으므로 게임을 끝낸다.
func _load_map(map_id: String) -> PackedScene:
	var path := MAP_PATH % map_id
	var scene: PackedScene = null
	if not _map_data(map_id, stage).is_empty():
		scene = load(path) as PackedScene
	if scene == null:
		push_error("journey: 맵 장면을 열 수 없다: %s (%d스테이지)" % [path, stage])
		get_tree().quit(2)
	return scene


# 기록 ---------------------------------------------------------------------

func tell(text: String) -> void:
	if traveling:
		_unheard.append(text)
	else:
		notice.emit(text)


func reach_boss() -> void:
	boss_reached.emit()


func marked(key: String, id: String) -> bool:
	return _marks[key].has(id)


## 새로 적었을 때만 true
func mark(key: String, id: String) -> bool:
	if marked(key, id):
		return false
	_marks[key][id] = true
	changed.emit(key, id)
	return true


## 돌의 기록. 비어 있으면 데이터의 자리에 있다는 뜻이다. 사본이라 받은 쪽이 고쳐도 기록은 그대로다.
func stone(id: String) -> Dictionary:
	return _stones.get(id, {}).duplicate()


## 데이터 자리를 벗어난 적이 있는 돌의 id. 쌓은 돌도 들어 있다.
func recorded_stones() -> PackedStringArray:
	return PackedStringArray(_stones.keys())


## 손이 비었을 때만 든다. 스테이지 전체에서 하나만 들 수 있다.
func lift(id: String) -> void:
	if carried() == "" and _is_free(id):
		_put(id, {"at": "carried"})


func set_down(map_id: String, pos: Vector3) -> void:
	_put(carried(), {"at": "ground", "map": map_id, "pos": pos})


func stack() -> void:
	_put(carried(), {"at": "plinth"})


## 내려놓은 돌의 바닥이 달라졌으면 기록을 새 자리로 고친다. 놓여 있지 않은 돌에는 아무 일도 없다.
func settle_stone(id: String, pos: Vector3) -> void:
	var record := stone(id)
	if record.has("pos") and not pos.is_equal_approx(record["pos"]):
		record["pos"] = pos
		_put(id, record)


## 놓을 바닥이 없는 돌을 데이터의 자리로 돌려보낸다.
func send_home(id: String) -> void:
	if _is_free(id) and _stones.erase(id):
		tell("소원성취돌이 처음 있던 자리로 돌아갔다.")
		changed.emit("stones", id)


## id가 비었으면 든 돌이 없는 것이라 아무 일도 없다.
func _put(id: String, record: Dictionary) -> void:
	if id != "":
		_stones[id] = record
		changed.emit("stones", id)


## 쌓은 돌은 되돌리지 않는다.
func _is_free(id: String) -> bool:
	return stone(id).get("at", "") != "plinth"


func reveal(map_id: String, cells: PackedInt32Array) -> void:
	var known: Dictionary = _fog.get_or_add(map_id, {})
	var before := known.size()
	for cell in cells:
		known[cell] = true
	if known.size() > before:
		changed.emit("fog", map_id)


func is_revealed(map_id: String, cell: int) -> bool:
	return _fog.get(map_id, {}).has(cell)


# 저장 ---------------------------------------------------------------------

## 디스크에 쓰는 유일한 길. 든 돌은 든 채로 적으므로 이어 하면 기도굴 앞에서 다시 손에 있다.
## 쓰기에 실패하면 이전 저장과 _prayer가 그대로 남는다.
func pray(prayer_id: String) -> void:
	var out := _pack()
	out["prayer"] = prayer_id
	var error := _write(JSON.stringify(out, "", true, true), stage)
	if error != OK:
		push_error("journey: 저장하지 못했다: %s" % error_string(error))
		tell("기도가 닿지 않았다. 저장하지 못했다.")
		return
	_prayer = prayer_id
	saved.emit(prayer_id)


## 임시 파일에 다 쓴 뒤 이름을 바꾼다. 쓰는 도중에 꺼지거나 디스크가 차도 이전 저장이 남는다.
## 그 스테이지의 저장으로 다시 읽을 수 없는 내용은 쓰지 않는다. 섞인 기록이 멀쩡한 저장을 덮지 못한다.
static func _write(text: String, number: int) -> Error:
	if _unpack(text, number).is_empty():
		return ERR_INVALID_DATA
	var temp := TEMP_PATH % number
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	# 버퍼에 남은 끝부분은 닫을 때 쓰인다. 그때의 실패는 get_error()에도 flush()에도 나오지 않으므로 다시 읽어 대조한다
	if FileAccess.get_file_as_string(temp) != text:
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(temp, SAVE_PATH % number)


## 이름을 바꿔 확정한 정식 파일만 읽는다.
static func _read_save(number: int) -> Dictionary:
	var path := SAVE_PATH % number
	if not FileAccess.file_exists(path):
		return {}
	var state := _unpack(FileAccess.get_file_as_string(path), number)
	if state.is_empty():
		push_warning("journey: 저장이 깨졌거나, 버전이 다르거나, 다른 스테이지의 것이거나, 맵이나 id가 지금 맵 데이터와 맞지 않아 없는 것으로 다룬다: %s" % path)
	return state


func _adopt(state: Dictionary) -> void:
	stage = state["stage"]
	_map = state["map"]
	_prayer = state["prayer"]
	_marks = state["marks"]
	_stones = state["stones"]
	_fog = state["fog"]


static func _blank(number: int) -> Dictionary:
	var marks := {}
	for key in MARKS:
		marks[key] = {}
	var fog := {}
	for map_id: String in STAGES[number]:
		fog[map_id] = {}
	return {"stage": number, "map": "", "prayer": "", "marks": marks, "stones": {}, "fog": fog}


## 스테이지 번호는 적지 않는다. 파일 이름과 맵이 이미 정하므로 따로 적으면 어긋날 수 있다.
func _pack() -> Dictionary:
	var marks := {}
	for key: String in _marks:
		marks[key] = _marks[key].keys()
	var stones := {}
	for id: String in _stones:
		stones[id] = _pack_stone(_stones[id])
	var fog := {}
	for map_id: String in _fog:
		fog[map_id] = _fog[map_id].keys()
	return {"v": VERSION, "map": _map, "prayer": _prayer, "marks": marks, "stones": stones, "fog": fog}


static func _pack_stone(record: Dictionary) -> Dictionary:
	var out := record.duplicate()
	if out.has("pos"):
		var pos: Vector3 = out["pos"]
		out["pos"] = [pos.x, pos.y, pos.z]
	return out


# 저장 파일은 밖에서 온 값이다. 아래에서 모두 확인해 안쪽 형식으로 바꾼다.
# 하나라도 어긋나면 빈 Dictionary를 주고, 그 뒤의 코드는 형식을 다시 의심하지 않는다.
# 맵, 기도굴, 돌, marks의 id는 모두 지금 맵 데이터에 있어야 한다. 없앤 id와 다른 스테이지의 id도 어긋난 것이다.
# 어긋난 것만 빼고 받으면 다음 기도가 그만큼 잃은 채로 덮어쓴다. 어디에 있든 저장 전체를 받지 않는다.

## number는 스테이지다. 빼면 1스테이지의 저장으로 읽는다.
static func _unpack(text: String, number := 1) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var raw: Dictionary = json.data
	if not _is_index(raw.get("v")) or int(raw["v"]) != VERSION:
		return {}
	for key: String in ["map", "prayer"]:
		if not (raw.get(key) is String) or raw[key] == "":
			return {}
	for key: String in ["marks", "stones", "fog"]:
		if not (raw.get(key) is Dictionary):
			return {}
	if raw["marks"].size() != MARKS.size():  # MARKS 말고 다른 칸이 있으면 받지 않는다. 빠진 칸은 아래에서 거른다
		return {}
	if raw["stones"].size() > STAGE_STONES:
		return {}
	if not raw["fog"].has_all(STAGES[number]):  # 가 보지 않은 맵도 빈 칸으로 적는다
		return {}
	if not _is_placed(raw["map"], raw["prayer"], "prayer", number):
		return {}

	var state := _blank(number)
	state["map"] = raw["map"]
	state["prayer"] = raw["prayer"]
	for key: String in MARKS:
		var ids: Variant = raw["marks"].get(key)
		if not (ids is Array):
			return {}
		for id: Variant in ids:
			if not (id is String) or not _is_markable(key, id, number):
				return {}
			state["marks"][key][id] = true
	var held := 0
	for id: String in raw["stones"]:
		var record := _unpack_stone(raw["stones"][id], number)
		if record.is_empty() or not _is_placed(id.get_slice("_", 0), id, "stone", number):  # 출신 맵은 id 앞글자다
			return {}
		state["stones"][id] = record
		held += int(record["at"] == "carried")
	if held > 1:  # 한 번에 하나만 든다
		return {}
	for map_id: String in raw["fog"]:
		var cells: Variant = raw["fog"][map_id]
		if not (cells is Array) or (map_id not in STAGES[number] and _map_data(map_id, number).is_empty()):
			return {}
		var known := {}
		for cell: Variant in cells:
			if not _is_index(cell):
				return {}
			known[int(cell)] = true
		state["fog"][map_id] = known
	return state


## 든 돌과 쌓은 돌에는 자리가 없다. 든 돌은 이어 한 플레이어를 따라간다.
## 없는 맵에 놓인 돌은 어느 맵에서도 다시 나타나지 않으므로 깨진 저장으로 다룬다.
static func _unpack_stone(raw: Variant, number: int) -> Dictionary:
	if not (raw is Dictionary) or not (raw.get("at") is String):
		return {}
	if raw["at"] in ["carried", "plinth"]:
		return {"at": raw["at"]}
	var pos: Variant = raw.get("pos")
	if raw["at"] != "ground" or _map_data(raw.get("map"), number).is_empty() or not (pos is Array) or pos.size() != 3:
		return {}
	for value: Variant in pos:
		if not (value is float or value is int):
			return {}
	var spot := Vector3(pos[0], pos[1], pos[2])
	if not spot.is_finite():  # 1e60은 JSON에서는 유한하지만 Vector3에 담기면 무한대가 된다
		return {}
	return {"at": "ground", "map": raw["map"], "pos": spot}


## 현재 기록과 예전 저장의 알려진 항목만 받는다. 출신 맵은 id 앞글자다.
static func _is_markable(key: String, id: String, number: int) -> bool:
	if key == "lesson":
		return id == "climb" or (number == 1 and id == "fire")
	if key == "hinted" and id in OLD_HINTS[number]:
		return true
	return _is_placed(id.get_slice("_", 0), id, MARKS[key], number)


## 그 맵의 데이터에 그 종류로 놓인 id인가
static func _is_placed(map_id: String, id: String, kind: String, number: int) -> bool:
	for row: Dictionary in _map_data(map_id, number).get("props", []):
		if row.get("id") == id:
			return row.get("kind") == kind
	return false


## 그 이름의 맵이 쓰는 DATA. 장면이나 데이터가 없거나 다른 스테이지의 맵이면 비어 있다.
## 장면을 열면 map_root가 preload하는 파일까지 모두 컴파일된다. 장면은 있는지만 보고 데이터 스크립트만 읽는다.
## 이름이 그대로 경로에 들어가므로 "../main"처럼 maps/ 밖을 가리키는 값도 막는다.
static func _map_data(map_id: Variant, number: int) -> Dictionary:
	if not (map_id is String) or not map_id.is_valid_filename() or _is_foreign(map_id, number):
		return {}
	if not ResourceLoader.exists(MAP_PATH % map_id):
		return {}
	var data := MapData.of(map_id)
	return data if data.get("map") == map_id else {}  # map_root는 돌을 데이터의 맵 이름으로 찾는다


## 다른 스테이지의 맵인가. 목록에 없는 시험 맵은 어느 스테이지나 쓴다.
static func _is_foreign(map_id: String, number: int) -> bool:
	return stage_of(map_id) not in [0, number]


## JSON의 정수는 float으로 들어온다. 칸 번호와 버전에 쓴다.
static func _is_index(value: Variant) -> bool:
	return (value is float or value is int) and value >= 0 and value < FOG_STRIDE * FOG_STRIDE and int(value) == value
