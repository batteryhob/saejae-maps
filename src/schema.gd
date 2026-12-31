extends RefCounted
## 맵 데이터 검사. 결과는 "id.필드: 이유"의 목록이고 비면 통과다.
##
## check        데이터만 보고 막는 구조 오류
## check_built  계산한 지면과 대조해 막는 오류
## check_stage  한 스테이지를 이루는 세 맵의 오류. 맵마다 check를 다시 돌리고 맵 사이를 대조한다
## report       계약서에 [가설]로 적힌 목표의 측정값. 합격을 판정하지 않으며 부팅을 막지 않는다

const PassLimit := preload("res://src/geo/pass_limit.gd")
const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
const EPS := 0.01  # 데이터에 적은 소수의 반올림 여유

# 필드 형식. place는 Vector3이거나 돌출부 id다.
const MAP := {"map": "text", "title": "text", "default_entry": "text", "bounds": "rect", "base_y": "number",
	"kill_y": "number", "rough": "number", "ridges": "list", "floors": "list", "walls": "list", "solids": "list",
	"links": "list", "arenas": "list", "props": "list", "routes": "list", "beats": "list"}
const MAP_MAY := {"bank": "number"}  # 적지 않은 맵은 물길에 둑을 세우지 않는다
const RIDGE := {"id": "text", "why": "text", "pts": "list"}
const TRAIL := {"id": "text", "kind": "text", "why": "text", "pts": "list"}
const PAD := {"id": "text", "kind": "text", "why": "text", "y": "number", "tilt": "vec2", "poly": "list"}
const WALL := {"id": "text", "why": "text", "apron": "number", "line": "list", "relief": "list", "slick": "list",
	"ways": "list"}
const PERCH := {"id": "text", "kind": "text", "u": "number", "y": "number", "out": "number", "half": "number",
	"root": "number"}
const SEAM := {"id": "text", "kind": "text", "u": "number", "y0": "number", "y1": "number", "out": "number",
	"half": "number"}
const SLICK := {"id": "text", "poly": "list"}
const SOLID := {"id": "text", "kind": "text", "size": "vec3", "at": "list"}
const LINK := {"id": "text", "from": "vec3", "to": "vec3", "w": "number"}
const ARENA := {"id": "text", "why": "text", "floor": "text", "center": "vec3", "clear": "number", "exits": "list"}
const ROUTE := {"id": "text", "kind": "text", "via": "list"}
const BEAT := {"id": "text", "why": "text", "pos": "vec3", "see": "list", "hide": "list"}
const PROP := {"id": "text", "kind": "text", "pos": "vec3"}
const PROP_MORE := {"start": {}, "portal": {"to": "text", "w": "number"}, "gate": {"w": "number", "requires": "list"},
	"prayer": {}, "plinth": {}, "stone": {}, "loot": {"pos": "place", "item": "text"}, "fox": {"reveals": "list"},
	"npc": {"role": "text", "lines": "list"}, "kickrock": {"arena": "text"},
	"splash": {"arena": "text"}, "leaf": {"arena": "text"}, "snow": {"arena": "text"},
	"dummy": {"arena": "text"}, "hint": {"r": "number", "text": "text"}}
const KOREAN := {"text": "빈 칸이 아닌 문자열", "number": "유한한 수", "list": "배열",
	"rect": "Rect2", "vec2": "유한한 Vector2", "vec3": "유한한 Vector3", "place": "유한한 Vector3나 돌출부 id"}

const ACTIONS := ["move_left", "move_right", "move_forward", "move_back", "look_left", "look_right", "look_up",
	"look_down", "jump", "dodge", "run", "interact", "map", "menu"]
const SOLIDS := ["boulder", "pine", "house", "cave"]
const TOLD := ["stone", "npc"]  # 여우가 알려 주는 종류. PER_MAP대로면 맵마다 둘을 합쳐 2개이고 여우는 그 2개를 다 알린다
# 스테이지마다 다른 규칙. 맵은 제 글자가 든 행 하나만 따르고, 어느 행에도 없는 시험 맵은 첫 행을 따른다
#   doors     접두사가 없는 id와 그 종류. 이 종류는 이 id만 쓴다
#   scenery   마당마다 하나 두는 계절 지물. 1스테이지는 따로 두지 않는다
#   requires  관문의 조건. 맵의 것을 정렬해 견주므로 알파벳순으로 적는다. 비었으면 처음부터 열린 관문이다
#   quest     관문이 찾는 loot의 id와 item. 이 item은 이 id에만 둔다
const STAGES := [
	{"maps": ["a", "b", "c"], "doors": {"start": "start", "AB": "portal", "BC": "portal", "BOSS": "gate"},
		"scenery": "", "requires": ["climb"], "quest": {}},
	{"maps": ["d", "e", "f"], "doors": {"start": "start", "DE": "portal", "EF": "portal", "BOSS": "gate"},
		"scenery": "kickrock", "requires": ["skirt"], "quest": {"f_skirt": "skirt"}},
	{"maps": ["g", "h", "i"], "doors": {"start": "start", "GH": "portal", "HI": "portal", "BOSS": "gate"},
		"scenery": "splash", "requires": ["trace_g", "trace_h", "trace_i"],
		"quest": {"g_trace": "trace_g", "h_trace": "trace_h", "i_trace": "trace_i"}},
	{"maps": ["j", "k", "l"], "doors": {"start": "start", "JK": "portal", "KL": "portal", "BOSS": "gate"},
		"scenery": "leaf", "requires": ["help", "story"], "quest": {"j_story": "story", "l_help": "help"}},
	{"maps": ["m", "n", "o"], "doors": {"start": "start", "MN": "portal", "NO": "portal", "BOSS": "gate"},
		"scenery": "snow", "requires": [], "quest": {}}]
const PER_MAP := {  # 맵마다 정해진 개수. 종류마다 [최소, 최대]
	"a": {"start": [1, 1], "house": [1, 1], "portal": [1, 1], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1],
		"hint": [2, 99]},
	"b": {"start": [0, 0], "portal": [2, 2], "gate": [0, 0], "stone": [2, 2], "npc": [0, 0]},
	"c": {"start": [0, 0], "portal": [1, 1], "gate": [1, 1], "stone": [1, 1], "npc": [1, 1]},
	"d": {"start": [1, 1], "portal": [1, 1], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"e": {"start": [0, 0], "portal": [2, 2], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"f": {"start": [0, 0], "portal": [1, 1], "gate": [1, 1], "stone": [2, 2], "npc": [0, 0]},
	"g": {"start": [1, 1], "portal": [1, 1], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"h": {"start": [0, 0], "portal": [2, 2], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"i": {"start": [0, 0], "portal": [1, 1], "gate": [1, 1], "stone": [2, 2], "npc": [0, 0]},
	"j": {"start": [1, 1], "portal": [1, 1], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"k": {"start": [0, 0], "portal": [2, 2], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"l": {"start": [0, 0], "portal": [1, 1], "gate": [1, 1], "stone": [2, 2], "npc": [0, 0]},
	"m": {"start": [1, 1], "portal": [1, 1], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"n": {"start": [0, 0], "portal": [2, 2], "gate": [0, 0], "stone": [1, 1], "npc": [1, 1]},
	"o": {"start": [0, 0], "portal": [1, 1], "gate": [1, 1], "stone": [2, 2], "npc": [0, 0]}}
const ROLES := {"a": "artisan", "c": "midboss", "d": "midboss", "e": "artisan", "g": "artisan", "h": "midboss",
	"j": "artisan", "k": "midboss", "m": "artisan", "n": "midboss"}  # 맵마다 정해진 npc의 role. midboss는 필드 중간보스의 자리만 알리는 중립 표식이다
const NEIGHBORS := {"a": {"AB": "b"}, "b": {"AB": "a", "BC": "c"}, "c": {"BC": "b"},
	"d": {"DE": "e"}, "e": {"DE": "d", "EF": "f"}, "f": {"EF": "e"},
	"g": {"GH": "h"}, "h": {"GH": "g", "HI": "i"}, "i": {"HI": "h"},
	"j": {"JK": "k"}, "k": {"JK": "j", "KL": "l"}, "l": {"KL": "k"},
	"m": {"MN": "n"}, "n": {"MN": "m", "NO": "o"}, "o": {"NO": "n"}}
const ENTRY := {"a": "start", "b": "AB", "c": "BC", "d": "start", "e": "DE", "f": "EF", "g": "start", "h": "GH", "i": "HI",
	"j": "start", "k": "JK", "l": "KL", "m": "start", "n": "MN", "o": "NO"}  # 맵마다 정해진 default_entry
const TAUGHT := {"a": {"look_up": 99}}  # 맵의 hint가 반드시 알리는 입력과 그 hint의 최대 개수


## 검사 한 번의 기록. 형식이 맞는 행만 rows에 남아 뒤의 검사가 안심하고 읽는다.
class Book:
	var map: String
	var stage: Dictionary = STAGES[0]  # 이 맵이 따르는 STAGES의 행
	var out: Array[String] = []
	var rows: Dictionary = {}  # 목록 이름 -> 행 배열
	var kinds: Dictionary = {}  # id -> 종류. prop과 solid는 제 kind, 나머지는 floor, wall, link처럼 적는다
	var by_id: Dictionary = {}  # id -> 행
	var files: Dictionary = {}  # 소문자로 바꾼 id -> id
	var parts: Dictionary = {}  # 벽 id -> {"relief": 행 배열, "slick": 행 배열}
	var lines: Dictionary = {}  # 형태가 맞는 벽만. 벽 id -> line
	var floors: Dictionary = {}  # 형태가 맞는 floor만. id -> 펼친 행 배열이나 pad의 다각형

	func fail(where: String, why: String) -> void:
		out.append("%s: %s" % [where, why])

	func add(id: String, kind: String, row: Dictionary) -> void:
		if by_id.has(id):
			fail(id + ".id", "같은 id가 두 번 나온다")
			return
		by_id[id] = row
		kinds[id] = kind
		# id는 노드 이름이자 art/와 pieces/의 파일 이름이다. 노드 이름에 못 쓰는 글자는 엔진이 말없이 바꿔 id로 찾을 수 없게 된다
		if id != id.validate_node_name() or not id.is_valid_filename():
			fail(id + ".id", "노드나 파일의 이름에 쓸 수 없는 글자가 있다")
		var file: String = id.to_lower()  # 윈도우와 macOS는 파일 이름의 대소문자를 가리지 않는다
		if files.has(file):
			fail(id + ".id", "%s와 대소문자만 달라 아트 파일이 겹친다" % files[file])
		files[file] = id
		var doors: Dictionary = stage["doors"]
		if doors.has(id):
			if doors[id] != kind:
				fail(id + ".id", "%s 전용 id다" % doors[id])
		elif kind in doors.values():
			fail(id + ".id", "%s의 id는 %s 가운데 하나여야 한다" % [kind, ", ".join(PackedStringArray(doors.keys()))])
		elif not id.begins_with(map + "_"):
			fail(id + ".id", "%s_로 시작해야 한다" % map)
		elif id == map + "_":
			fail(id + ".id", "%s_ 뒤에 이름이 있어야 한다" % map)

	func count(kind: String) -> int:
		return kinds.values().count(kind)


## floor 하나, 또는 벽의 발치 띠나 꼭대기 띠를 위에서 본 모양.
## ground.gd의 풀이를 부르지 않고 데이터에서 다시 재므로 지면 계산의 검산이 된다.
class Plot:
	var id: String
	var box: Rect2
	var cores := PackedVector2Array()  # 가장자리에서 0.5 m 넘게 들어온 표본
	var rows: Array[PackedFloat32Array] = []  # 길
	var poly := PackedVector2Array()  # pad
	var mid := Vector2.ZERO
	var y: float = 0.0
	var tilt := Vector2.ZERO
	var line: Array = []  # 벽 띠
	var top: bool = false
	var near: float = 0.0  # 벽선 뒤로 잰 띠의 앞뒤 경계
	var far: float = 0.0


## 지면 격자의 칸마다 붙인 표시.
class Field:
	const DECLARED := 1  # floor나 벽 띠의 안
	const ROCK := 2  # 벽 속
	const SEED := 4  # 경로에 쓰인 자리
	const REACHED := 8  # SEED에서 걸어서 이어진다
	const STEEP := 0.8391  # tan 40도. 계약서 7절의 바닥 한계 [가설]
	var ground: Ground
	var wide: int
	var deep: int
	var state := PackedByteArray()

	func _init(source: Ground) -> void:
		ground = source
		wide = ground.size.x - 1
		deep = ground.size.y - 1
		state.resize(wide * deep)
		state.fill(0)

	func mark(p: Vector2, flags: int) -> void:
		var at := ((p - ground.origin) / ground.cell).floor()
		if at.x >= 0.0 and at.y >= 0.0 and at.x < wide and at.y < deep:
			state[int(at.y) * wide + int(at.x)] |= flags

	func middle(i: int) -> Vector2:
		return ground.origin + Vector2(i % wide + 0.5, floori(float(i) / wide) + 0.5) * ground.cell

	func flood() -> void:
		var open := PackedInt32Array()
		for i: int in state.size():
			if (state[i] & SEED) != 0:
				open.append(i)
		ground.flood(state, open, REACHED, ROCK, STEEP)


static func check(data: Dictionary) -> PackedStringArray:
	var book := _read(data)
	if book.rows.is_empty():
		return PackedStringArray(book.out)
	_check_frame(book, data)
	for row: Dictionary in book.rows["ridges"]:
		_check_ridge(book, row)
	for row: Dictionary in book.rows["floors"]:
		_check_floor(book, row, data)
	for row: Dictionary in book.rows["walls"]:
		_check_wall(book, row)
	_check_wall_gaps(book)
	_check_pieces(book)
	for row: Dictionary in book.rows["arenas"]:
		_check_arena(book, row)
	for row: Dictionary in book.rows["props"]:
		_check_prop(book, row)
	_check_routes(book)
	# map_root의 anchor()가 자리를 주는 종류. 능선이나 경로를 적으면 원점을 재고도 시선 검사가 통과할 수 있다
	var targets: Array = ["floor", "wall", "cone", "fan", "link", "arena"] + SOLIDS + PROP_MORE.keys()
	for row: Dictionary in book.rows["beats"]:
		_check_refs(book, row["id"] + ".see", row["see"], targets)
		_check_refs(book, row["id"] + ".hide", row["hide"], targets)
	_check_counts(book)
	return PackedStringArray(book.out)


## 형식과 id를 읽는다. 바깥 틀이 틀리면 rows를 비워 돌려준다.
static func _read(data: Dictionary) -> Book:
	var book := Book.new()
	if not _fields(book, "data", data, MAP, MAP_MAY):
		return book
	book.map = data["map"]
	for stage: Dictionary in STAGES:
		if book.map in stage["maps"]:
			book.stage = stage
	var plain := {"ridges": RIDGE, "walls": WALL, "solids": SOLID, "links": LINK, "arenas": ARENA,
		"routes": ROUTE, "beats": BEAT}
	for list: String in ["ridges", "floors", "walls", "solids", "links", "arenas", "props", "routes", "beats"]:
		var good: Array[Dictionary] = []
		for n: int in (data[list] as Array).size():
			var row: Variant = data[list][n]
			var need: Dictionary = plain.get(list, {})
			var given: String = str(row.get("kind", "")) if row is Dictionary else ""
			if list == "floors":
				need = PAD if given == "pad" else TRAIL
			elif list == "props":
				need = PROP.merged(PROP_MORE.get(given, {}), true)
			var may := {"yaw": "number", "why": "text"} if list == "props" else {"why": "text"}
			if not _fields(book, "%s[%d]" % [list, n], row, need, may):
				continue
			good.append(row)
			var kind: String = given if list == "props" or list == "solids" else list.trim_suffix("s")
			book.add(row["id"], kind, row)
			if list == "walls":
				_read_wall(book, row)
		book.rows[list] = good
	return book


## 벽 안의 돌출부와 젖은 면. 형식이 틀린 행은 여기서 알리고 뒤에서는 건너뛴다.
static func _read_wall(book: Book, wall: Dictionary) -> void:
	var relief: Array[Dictionary] = []
	var slick: Array[Dictionary] = []
	for n: int in (wall["relief"] as Array).size():
		var row: Variant = wall["relief"][n]
		var given: String = str(row.get("kind", "")) if row is Dictionary else ""
		if _fields(book, "%s.relief[%d]" % [wall["id"], n], row, PERCH if given in ["cone", "fan"] else SEAM):
			book.add(row["id"], given, row)
			relief.append(row)
	for n: int in (wall["slick"] as Array).size():
		var row: Variant = wall["slick"][n]
		if _fields(book, "%s.slick[%d]" % [wall["id"], n], row, SLICK):
			book.add(row["id"], "slick", row)
			slick.append(row)
	book.parts[wall["id"]] = {"relief": relief, "slick": slick}


static func _fields(book: Book, label: String, value: Variant, need: Dictionary, may: Dictionary = {}) -> bool:
	if not value is Dictionary:
		book.fail(label, "사전이어야 한다")
		return false
	var row: Dictionary = value
	var name: String = str(row["id"]) if row.has("id") else label
	var types := need.merged(may)
	var ok: bool = true
	for key: Variant in row:
		if not types.has(key):
			book.fail("%s.%s" % [name, key], "모르는 키다")
	for key: String in need:
		if not row.has(key):
			book.fail("%s.%s" % [name, key], "없다. 비울 목록은 []로 적는다" if need[key] == "list" else "없다")
			ok = false
	for key: String in types:
		if row.has(key) and not _typed(row[key], types[key]):
			book.fail("%s.%s" % [name, key], "%s이어야 한다" % KOREAN[types[key]])
			ok = false
	return ok


static func _typed(value: Variant, type: String) -> bool:
	match type:
		"text":
			return value is String and (value as String).strip_edges() != ""
		"number":
			return (value is float or value is int) and is_finite(float(value))
		"list":
			return value is Array
		"rect":
			return value is Rect2 and (value as Rect2).is_finite()
		"vec2":
			return value is Vector2 and (value as Vector2).is_finite()
		"vec3":
			return value is Vector3 and (value as Vector3).is_finite()
		"place":
			return _typed(value, "vec3") or _typed(value, "text")
	return false


## 수로만 채운 표인가. 폭이 다르거나 행이 모자라면 알리고 false.
static func _table(book: Book, where: String, rows: Array, wide: int, least: int) -> bool:
	if rows.size() < least:
		book.fail(where, "%d개 이상이어야 한다" % least)
		return false
	for n: int in rows.size():
		var fits: bool = rows[n] is Array and (rows[n] as Array).size() == wide
		if fits:
			for value: Variant in rows[n]:
				fits = fits and _typed(value, "number")
		if not fits:
			book.fail("%s[%d]" % [where, n], "유한한 수 %d개여야 한다" % wide)
			return false
	return true


static func _check_frame(book: Book, data: Dictionary) -> void:
	var bounds: Rect2 = data["bounds"]
	if book.map.length() != 1 or book.map < "a" or book.map > "z":
		book.fail("data.map", "소문자 한 글자여야 한다")
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or bounds.get_area() > 360000.0:
		book.fail(book.map + ".bounds", "너비와 깊이가 양수이고 넓이가 360,000 m² 이하여야 한다")
	if data["rough"] < 0.0 or data["rough"] > 3.0:
		book.fail(book.map + ".rough", "0~3이어야 한다")
	if data.get("bank", 0.3) < 0.1 or data.get("bank", 0.3) > 0.6:
		book.fail(book.map + ".bank", "0.1~0.6 m여야 한다")
	var entry: String = data["default_entry"]
	if not book.kinds.get(entry, "") in ["start", "portal", "prayer"]:
		book.fail(book.map + ".default_entry", "start, 출입구, 기도굴 가운데 하나의 id여야 한다")
	elif entry != ENTRY.get(book.map, entry):
		book.fail(book.map + ".default_entry", "%s여야 한다" % ENTRY[book.map])


static func _check_ridge(book: Book, row: Dictionary) -> void:
	var where: String = row["id"] + ".pts"
	if not _table(book, where, row["pts"], 5, 2) or not _spaced(book, where, row["pts"], 2):
		return
	for n: int in (row["pts"] as Array).size():
		var p: Array = row["pts"][n]
		if minf(p[3], p[4]) <= 0.0 or maxf(p[3], p[4]) >= 85.0:
			book.fail("%s[%d]" % [where, n], "능선 경사는 0도보다 크고 85도보다 작아야 한다")


## 이어진 두 점이 겹치면 방향을 정할 수 없다. z는 행에서 z가 있는 칸이다.
static func _spaced(book: Book, where: String, rows: Array, z: int) -> bool:
	for n: int in range(1, rows.size()):
		if Vector2(rows[n][0], rows[n][z]).distance_to(Vector2(rows[n - 1][0], rows[n - 1][z])) < 1.0:
			book.fail("%s[%d]" % [where, n], "앞 점과 1 m 이상 떨어져야 한다")
			return false
	return true


static func _check_floor(book: Book, row: Dictionary, data: Dictionary) -> void:
	var id: String = row["id"]
	var bounds: Rect2 = data["bounds"]
	if row["kind"] == "pad":
		_check_pad(book, row, data)
		return
	if not row["kind"] in ["trail", "stream", "gully", "shelf"]:
		book.fail(id + ".kind", "trail, stream, gully, shelf, pad 가운데 하나여야 한다")
	if not _table(book, id + ".pts", row["pts"], 7, 2) or not _spaced(book, id + ".pts", row["pts"], 2):
		return
	for n: int in (row["pts"] as Array).size():
		var p: Array = row["pts"][n]
		var where: String = "%s.pts[%d]" % [id, n]
		if minf(p[3], p[4]) <= 0.0 or p[3] + p[4] < 3.0 - EPS:
			book.fail(where, "양쪽 폭이 0보다 크고 합계가 3 m 이상이어야 한다")
		_check_side(book, where, p[5])
		_check_side(book, where, p[6])
		if not bounds.grow(-maxf(p[3], p[4])).has_point(Vector2(p[0], p[2])):
			book.fail(where, "폭까지 bounds 안에 있어야 한다")
		if p[1] < data["kill_y"] + 1.0:
			book.fail(where, "kill_y보다 1 m 이상 높아야 한다")
	var steep: float = 0.0
	var at := Vector2.ZERO
	var rows := Ground.trace(row["pts"], Ground.FLOOR_STEP)
	for n: int in range(1, rows.size()):
		var grade: float = rad_to_deg(atan2(absf(rows[n][1] - rows[n - 1][1]), rows[n][3] - rows[n - 1][3]))
		if grade > steep:
			steep = grade
			at = Vector2(rows[n][0], rows[n][2])
	if steep > 30.1:
		book.fail(id + ".pts", "x %.0f, z %.0f에서 길 방향 경사가 %.1f도다. 30도 이하여야 한다" % [at.x, at.y, steep])
	book.floors[id] = rows


static func _check_side(book: Book, where: String, angle: float) -> void:
	if angle <= 0.0 or angle > 80.0 or (angle > 32.0 and angle < 52.0):
		book.fail(where, "사면 %.1f도. 걷는 어깨는 32도 이하, 막힌 사면은 52~80도여야 한다" % angle)


static func _check_pad(book: Book, row: Dictionary, data: Dictionary) -> void:
	var id: String = row["id"]
	if not _table(book, id + ".poly", row["poly"], 3, 3) or not _spaced(book, id + ".poly", row["poly"], 1):
		return
	var poly := PackedVector2Array()
	for n: int in (row["poly"] as Array).size():
		var p: Array = row["poly"][n]
		var where: String = "%s.poly[%d]" % [id, n]
		poly.append(Vector2(p[0], p[1]))
		_check_side(book, where, p[2])
		if not (data["bounds"] as Rect2).has_point(poly[n]):
			book.fail(where, "bounds 안에 있어야 한다")
	if poly[0].distance_to(poly[-1]) < 1.0:
		book.fail(id + ".poly", "첫 점을 끝에 되풀이하지 않는다")
		return
	if Geometry2D.triangulate_polygon(poly).is_empty():
		book.fail(id + ".poly", "변이 서로 엇갈리지 않는 다각형이어야 한다")
		return
	if (row["tilt"] as Vector2).length() > tan(deg_to_rad(30.1)):
		book.fail(id + ".tilt", "경사가 30도 이하여야 한다")
	if row["y"] < data["kill_y"] + 1.0:
		book.fail(id + ".y", "kill_y보다 1 m 이상 높아야 한다")
	book.floors[id] = poly


static func _check_wall(book: Book, row: Dictionary) -> void:
	var id: String = row["id"]
	if row["apron"] < 3.0 or row["apron"] > 12.0:
		book.fail(id + ".apron", "3~12 m여야 한다")
	if not _table(book, id + ".line", row["line"], 4, 2) or not _spaced(book, id + ".line", row["line"], 1):
		return
	var line: Array = row["line"]
	for n: int in line.size():
		var tall: float = line[n][3] - line[n][2]
		if tall < 12.0 or tall > 120.0:
			book.fail("%s.line[%d]" % [id, n], "벽 높이가 %.1f m다. 12~120 m여야 한다" % tall)
	var posts: Array = Wall.posts(line)  # 선분과 꺾임은 바위의 것이다. 발치만 적은 점은 선분을 나누지 않는다
	var before := Vector2.ZERO
	for n: int in posts.size() - 1:
		var where: String = "%s.line[%d]" % [id, line.find(posts[n])]
		var ab := Vector2(posts[n + 1][0] - posts[n][0], posts[n + 1][1] - posts[n][1])
		if ab.length() < 8.0 - EPS:
			book.fail(where, "다음 점까지 %.1f m다. 8 m 이상이어야 한다" % ab.length())
		if n > 0 and absf(rad_to_deg(before.angle_to(ab))) > 40.1:
			book.fail(where, "%.0f도 꺾인다. 40도 이하여야 한다" % absf(rad_to_deg(before.angle_to(ab))))
		before = ab
	book.lines[id] = line
	for part: Dictionary in book.parts[id]["relief"]:
		_check_relief(book, part, line)
	for part: Dictionary in book.parts[id]["slick"]:
		if _outline(part["poly"]).is_empty():
			book.fail(part["id"] + ".poly", "변이 서로 엇갈리지 않는 Vector2 3개 이상이어야 한다")
	_check_ways(book, row)


static func _check_relief(book: Book, row: Dictionary, line: Array) -> void:
	var id: String = row["id"]
	var kind: String = row["kind"]
	var out: float = row["out"]
	var half: float = row["half"]
	var long: float = _length(line)
	if half <= 0.0 or row["u"] - half < -EPS or row["u"] + half > long + EPS:
		book.fail(id + ".u", "반폭까지 벽선 0~%.1f m 안에 들어야 한다" % long)
	var foot: float = _wall_y(line, row["u"], 2)
	var top: float = _wall_y(line, row["u"], 3)
	if kind == "cone" or kind == "fan":
		if row["y"] <= foot or row["y"] >= top:
			book.fail(id + ".y", "발치 %.1f와 꼭대기 %.1f 사이여야 한다" % [foot, top])
		if out < 1.5 - EPS or out > 3.5 + EPS:
			book.fail(id + ".out", "1.5~3.5 m여야 한다")
		if row["root"] < out * 2.5 - EPS:
			book.fail(id + ".root", "out의 2.5배인 %.2f m 이상이어야 한다" % (out * 2.5))
		if kind == "cone" and half > out * 1.2 + EPS:
			book.fail(id + ".half", "cone은 out의 1.2배인 %.2f m 이하여야 한다" % (out * 1.2))
		if kind == "fan" and (half < out * 1.5 - EPS or half > out * 4.0 + EPS):
			book.fail(id + ".half", "fan은 out의 1.5~4배여야 한다")
		return
	if row["y0"] >= row["y1"]:
		book.fail(id + ".y0", "y1보다 낮아야 한다")
	if kind == "rib":
		if out <= 0.0 or out > 5.0 + EPS:
			book.fail(id + ".out", "0보다 크고 5 m 이하여야 한다")
		if row["y0"] < foot - 2.0 - EPS or row["y1"] > top + EPS:
			book.fail(id + ".y0", "발치 아래 2 m부터 꼭대기 사이여야 한다")
	elif kind == "groove":
		if out < -1.5 - EPS or out > 0.0:
			book.fail(id + ".out", "-1.5~0 m여야 한다")
		if row["y0"] < foot + 3.0 - EPS or row["y1"] > top - 2.0 + EPS:
			book.fail(id + ".y0", "발치 위 3 m와 꼭대기 아래 2 m 사이여야 한다")
	else:
		book.fail(id + ".kind", "cone, fan, rib, groove 가운데 하나여야 한다")


static func _check_ways(book: Book, wall: Dictionary) -> void:
	var id: String = wall["id"]
	var line: Array = wall["line"]
	var rims: int = 0
	for n: int in (wall["ways"] as Array).size():
		var where: String = "%s.ways[%d]" % [id, n]
		var way := _way(book, wall, wall["ways"][n])
		if way["wrong"] != "":
			book.fail(where, way["wrong"])
			continue
		var spots: PackedVector2Array = way["spots"]
		rims += int(way["rim"])
		for k: int in spots.size():
			var u: float = spots[k].x
			if u < -EPS or u > _length(line) + EPS or spots[k].y < _wall_y(line, u, 2) - EPS \
					or spots[k].y > _wall_y(line, u, 3) + EPS:
				book.fail(where, "(%.1f, %.1f)이 벽면 밖이다" % [u, spots[k].y])
		for part: Dictionary in book.parts[id]["slick"]:
			var poly := _outline(part["poly"])
			for k: int in range(1, spots.size()):
				if not poly.is_empty() and _wet(spots[k - 1], spots[k], poly) > 0.2:
					book.fail(where, "(%.1f, %.1f)로 가는 구간이 젖은 면 %s을 지난다" % [spots[k].x, spots[k].y, part["id"]])
	if _tallest(line) >= 45.0 and ((wall["ways"] as Array).size() < 3 or rims < 2):
		book.fail(id + ".ways", "45 m 이상인 벽은 등반로가 3개 이상이고 그중 2개 이상이 rim에 닿아야 한다")


## 등반로를 벽면 좌표 (u, y)의 꺾은선으로 편다. 첫 점은 발치다. rests는 서서 쉬는 점의 번호.
static func _way(book: Book, wall: Dictionary, value: Variant) -> Dictionary:
	if not value is Array or (value as Array).is_empty():
		return {"wrong": "비어 있지 않은 배열이어야 한다"}
	var way: Array = value
	var spots := PackedVector2Array()
	var rests := PackedInt32Array([0])
	var rim: bool = false
	for k: int in way.size():
		var step: Variant = way[k]
		var at := Vector2.INF
		if _typed(step, "vec2"):
			at = step
		elif step is String and step == "rim" and k > 0 and k + 1 == way.size():
			rim = true
			at = Vector2(spots[-1].x, _wall_y(wall["line"], spots[-1].x, 3))
		else:
			for part: Dictionary in book.parts[wall["id"]]["relief"]:
				if step is String and part["id"] == step and part["kind"] in ["cone", "fan"]:
					at = Vector2(part["u"], part["y"])
		if not at.is_finite():
			return {"wrong": "%s은 이 벽의 cone이나 fan, Vector2, 마지막에 오는 \"rim\"이 아니다" % [step]}
		if spots.is_empty():
			spots.append(Vector2(at.x, _wall_y(wall["line"], at.x, 2)))
		spots.append(at)
		if step is String:
			rests.append(spots.size() - 1)
	return {"wrong": "", "spots": spots, "rests": rests, "rim": rim}


## 선분 가운데 다각형 안에 든 길이.
static func _wet(a: Vector2, b: Vector2, poly: PackedVector2Array) -> float:
	var sum: float = 0.0
	for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), poly):
		for n: int in range(1, piece.size()):
			sum += piece[n - 1].distance_to(piece[n])
	return sum


static func _tallest(line: Array) -> float:
	var tall: float = 0.0
	for p: Array in line:
		tall = maxf(tall, p[3] - p[2])
	return tall


## 벽선에서 본 p. [뒤로 물러난 거리, 양 끝을 벗어난 거리, 벽선 위 x, z, 바위 쪽 방향 x, z, u]
static func _side(line: Array, p: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var best: float = INF
	var run: float = 0.0
	for n: int in range(1, line.size()):
		var a := Vector2(line[n - 1][0], line[n - 1][1])
		var ab := Vector2(line[n][0], line[n][1]) - a
		var long: float = ab.length()
		var along: float = (p - a).dot(ab) / long
		var q := a + ab * clampf(along / long, 0.0, 1.0)
		run += long
		if p.distance_to(q) >= best:
			continue
		best = p.distance_to(q)
		var back := Vector2(ab.y, -ab.x) / long
		var behind: float = (p - a).dot(back)
		var over: float = 0.0
		if n == 1 and along < 0.0:
			over = -along
		elif n == line.size() - 1 and along > long:
			over = along - long
		else:
			behind = best if behind > 0.0 else -best
		out = PackedFloat32Array([behind, over, q.x, q.y, back.x, back.y, run - long + a.distance_to(q)])
	return out


## 서로 마주 보는 벽과 앞뒤로 겹쳐 오르는 벽만 잰다. 모퉁이에서 만나는 벽은 간격 규칙의 대상이 아니다.
static func _check_wall_gaps(book: Book) -> void:
	for a: String in book.lines:
		for b: String in book.lines:
			if a == b:
				continue
			var facing: float = INF
			var stacked: float = INF
			var line: Array = book.lines[a]
			for n: int in ceili(_length(line) / 2.0) + 1:
				var u: float = minf(n * 2.0, _length(line))
				var s := _side(book.lines[b], _on_line(line, u))
				if s[0] > 0.0 or s[1] > 0.0:
					continue
				var t := _side(line, Vector2(s[2], s[3]))
				var same: float = Vector2(s[4], s[5]).dot(Vector2(t[4], t[5]))
				if same < -0.5 and t[0] <= 0.0:
					facing = minf(facing, -s[0])
				elif same > 0.5 and t[0] > 0.0:
					stacked = minf(stacked, -s[0])
			if facing < 14.0 - EPS and a < b:
				book.fail(a + ".line", "마주 보는 %s와 %.1f m 떨어져 있다. 14 m 이상이어야 한다" % [b, facing])
			if stacked < 10.0 - EPS:
				book.fail(a + ".line", "뒤에 솟은 %s와 %.1f m 떨어져 있다. 10 m 이상이어야 한다" % [b, stacked])


static func _check_pieces(book: Book) -> void:
	for row: Dictionary in book.rows["solids"]:
		var size: Vector3 = row["size"]
		if not row["kind"] in SOLIDS:
			book.fail(row["id"] + ".kind", "boulder, pine, house, cave 가운데 하나여야 한다")
		if minf(size.x, minf(size.y, size.z)) <= 0.0:
			book.fail(row["id"] + ".size", "세 값이 모두 0보다 커야 한다")
		_table(book, row["id"] + ".at", row["at"], 4, 1)
	for row: Dictionary in book.rows["links"]:
		var id: String = row["id"]
		var span: Vector3 = row["to"] - row["from"]
		var flat: float = Vector2(span.x, span.z).length()
		if rad_to_deg(atan2(absf(span.y), flat)) > 32.1 or flat < 1.0:
			book.fail(id + ".to", "수평으로 1 m 이상, 경사 32도 이하여야 한다")
		if row["w"] <= 0.7:
			book.fail(id + ".w", "캡슐 지름 0.7 m보다 넓어야 한다")


static func _check_arena(book: Book, row: Dictionary) -> void:
	var id: String = row["id"]
	var center: Vector3 = row["center"]
	var clear: float = row["clear"]
	var exits: Dictionary = {}
	for exit: Variant in row["exits"]:
		exits[exit] = true
	_check_refs(book, id + ".floor", [row["floor"]], ["floor"])
	_check_refs(book, id + ".exits", row["exits"], ["floor", "wall", "link"])
	if exits.size() < 2:
		book.fail(id + ".exits", "서로 다른 출구가 2개 이상이어야 한다")
	if clear < 14.0 - EPS:
		book.fail(id + ".clear", "14 m 이상이어야 한다")
	var scenery: String = book.stage["scenery"]
	var sites := 0
	var props := 0
	for prop: Dictionary in book.rows["props"]:
		if prop["pos"] is String:
			continue
		var kind: String = prop["kind"]
		var near: bool = _flat(prop["pos"]).distance_to(_flat(center)) <= clear
		if kind in [scenery, "dummy"]:
			if prop["arena"] == id:
				sites += int(kind == "dummy")
				props += int(kind == scenery)
				if not near:
					book.fail(prop["id"] + ".pos", "%s의 clear 안에 있어야 한다" % id)
		elif near and kind != "hint":
			book.fail(prop["id"] + ".pos", "%s의 clear 안에는 계절 지물과 적 후보 위치만 둔다" % id)
	if sites < 2:
		book.fail(id + ".props", "적 후보 위치가 %d개다. 2개 이상이어야 한다" % sites)
	if scenery != "" and props != 1:
		book.fail(id + ".props", "계절 지물 %s이 %d개다. 1개여야 한다" % [scenery, props])
	for solid: Dictionary in book.rows["solids"]:
		var size: Vector3 = solid["size"]
		if not _table(Book.new(), "", solid["at"], 4, 1):
			continue  # 형식 오류는 _check_pieces가 알린다
		for at: Array in solid["at"]:
			if Vector2(at[0], at[2]).distance_to(_flat(center)) - minf(size.x, size.z) * 0.5 < clear:
				book.fail(solid["id"] + ".at", "%s의 clear 안에 장애물을 둘 수 없다" % id)


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func _check_prop(book: Book, row: Dictionary) -> void:
	var id: String = row["id"]
	var kind: String = row["kind"]
	if not PROP_MORE.has(kind):
		book.fail(id + ".kind", "모르는 종류다")
		return
	if row.has("w") and row["w"] <= 0.7:
		book.fail(id + ".w", "캡슐 지름 0.7 m보다 넓어야 한다")
	match kind:
		"portal":
			var to: String = (NEIGHBORS.get(book.map, {}) as Dictionary).get(id, row["to"])
			if row["to"] != to or not row["to"] in book.stage["maps"] or row["to"] == book.map:
				book.fail(id + ".to", "%s로 이어질 수 없다" % row["to"])
		"gate":
			var requires: Array = (row["requires"] as Array).duplicate()
			requires.sort()
			if requires != book.stage["requires"]:
				book.fail(id + ".requires", "%s여야 한다" % [book.stage["requires"]])
		"loot":
			var quest: String = (book.stage["quest"] as Dictionary).get(id, "")
			if quest != "" and row["item"] != quest:
				book.fail(id + ".item", "%s여야 한다" % quest)
			elif quest == "" and not row["item"] in ["gotgam", "herb", "sansam"]:
				book.fail(id + ".item", "gotgam, herb, sansam 가운데 하나여야 한다")
			if row["pos"] is String:
				_check_refs(book, id + ".pos", [row["pos"]], ["cone", "fan"])
		"fox":
			var told: Dictionary = {}
			for ref: Variant in row["reveals"]:
				told[ref] = true
			if told.size() != 2 or (row["reveals"] as Array).size() != 2:
				book.fail(id + ".reveals", "서로 다른 id를 정확히 2개 적어야 한다")
			_check_refs(book, id + ".reveals", row["reveals"], TOLD)
		"npc":
			var roles: Array = [ROLES[book.map]] if ROLES.has(book.map) else ["artisan", "midboss"]
			if not row["role"] in roles:
				book.fail(id + ".role", "%s만 적는다" % ", ".join(PackedStringArray(roles)))
			if (row["lines"] as Array).is_empty():
				book.fail(id + ".lines", "들려줄 말이 1줄 이상이어야 한다")
			for text: Variant in row["lines"]:
				if _typed(text, "text"):
					_check_tokens(book, id + ".lines", text)
				else:
					book.fail(id + ".lines", "빈 칸이 아닌 문자열만 적는다")
		"kickrock", "splash", "leaf", "snow", "dummy":
			if kind != "dummy" and kind != book.stage["scenery"]:
				book.fail(id + ".kind", "이 스테이지에 없는 계절 지물이다")
			_check_refs(book, id + ".arena", [row["arena"]], ["arena"])
		"hint":
			if row["r"] <= 0.0:
				book.fail(id + ".r", "0보다 커야 한다")
			_check_tokens(book, id + ".text", row["text"])


## HUD는 글 속의 {look_up} 같은 토큰을 버튼 이름으로 바꾼다. 없는 입력이나 짝이 없는 중괄호는 그대로 화면에 남는다.
static func _check_tokens(book: Book, where: String, text: String) -> void:
	var rest := text
	for action: String in ACTIONS:
		rest = rest.replace("{%s}" % action, " ")
	if rest.contains("{") or rest.contains("}"):
		book.fail(where, "입력 이름이 아니거나 짝이 없는 중괄호가 있다: '%s'" % rest)


## refs가 모두 있는 id이고 allowed에 든 종류인가.
static func _check_refs(book: Book, where: String, refs: Array, allowed: Array) -> void:
	for ref: Variant in refs:
		if not ref is String or not book.by_id.has(ref):
			book.fail(where, "%s라는 id가 없다" % [ref])
		elif not book.kinds[ref] in allowed:
			book.fail(where, "%s의 종류는 %s다. %s만 적는다" % [ref, book.kinds[ref], ", ".join(PackedStringArray(allowed))])


## carry는 돌마다 하나 이상이고 벽을 지나도 된다. 둘째부터는 골라 갈 수 있는 다른 길이다.
## return은 돌과 상관없이 등반하지 않고 돌아가는 길이라 벽을 지나지 않는다.
static func _check_routes(book: Book) -> void:
	var tally := {"main": 0, "return": 0, "carry": 0, "side": 0}
	var ends: Array = (book.stage["doors"] as Dictionary).values()  # main과 return의 양 끝에 올 종류
	var carried: Dictionary = {}  # 돌 id -> 그 돌에서 시작하는 carry의 via 배열
	for row: Dictionary in book.rows["routes"]:
		var where: String = row["id"] + ".via"
		var kind: String = row["kind"]
		var via: Array = row["via"]
		if not tally.has(kind):
			book.fail(row["id"] + ".kind", "main, return, carry, side 가운데 하나여야 한다")
			continue
		tally[kind] += 1
		_check_refs(book, where, via, ["floor", "wall", "link"] + PROP_MORE.keys())
		if via.size() < 2:
			book.fail(where, "2개 이상이어야 한다")
			continue
		var first: String = book.kinds.get(via[0], "")
		var last: String = book.kinds.get(via[-1], "")
		var walls: int = 0
		for ref: Variant in via:
			walls += int(book.kinds.get(ref, "") == "wall")
		if kind == "main" and walls == 0:
			book.fail(where, "벽을 하나 이상 지나야 한다")
		if kind == "return" and walls > 0:
			book.fail(where, "벽을 지나지 않아야 한다")
		if kind == "carry":
			var ways: Array = carried.get_or_add(via[0], [])
			if first != "stone" or not last in ["plinth", "portal"]:
				book.fail(where, "돌에서 시작해 기단이나 출입구에서 끝나야 한다")
			if ways.has(via):
				book.fail(where, "이 돌의 다른 carry와 같은 길이다")
			ways.append(via)
		elif kind != "side" and (via[0] == via[-1] or not first in ends or not last in ends):
			book.fail(where, "서로 다른 start, 출입구, 관문을 이어야 한다")
	for kind: String in ["main", "return"]:
		if tally[kind] == 0:
			book.fail(book.map + ".routes", "%s 경로가 없다" % kind)
	for row: Dictionary in book.rows["props"]:
		if row["kind"] == "stone" and not carried.has(row["id"]):
			book.fail(row["id"] + ".pos", "이 돌에서 시작하는 carry 경로가 하나 이상 있어야 한다")


static func _check_counts(book: Book) -> void:
	var need := {"prayer": [1, 1], "plinth": [1, 1], "fox": [1, 1], "arena": [1, 99]}
	need.merge(PER_MAP.get(book.map, {}))
	for kind: String in need:
		var n: int = book.count(kind)
		var least: int = need[kind][0]
		var most: int = need[kind][1]
		if n < least or n > most:
			book.fail("%s.%s" % [book.map, kind], "%d개다. %d개%s" % [
				n, least, " 이상이어야 한다" if most == 99 else "여야 한다"])
	for door: String in NEIGHBORS.get(book.map, {}):
		if not book.by_id.has(door):
			book.fail("%s.%s" % [book.map, door], "출입구가 없다")
	for id: String in book.stage["quest"]:
		if id.begins_with(book.map + "_") and book.kinds.get(id, "") != "loot":
			book.fail("%s.%s" % [book.map, id], "관문이 찾는 loot가 없다")
	var taught: Dictionary = TAUGHT.get(book.map, {})
	for action: String in taught:
		var said: int = 0
		for row: Dictionary in book.rows["props"]:
			said += int(row["kind"] == "hint" and (row["text"] as String).contains("{%s}" % action))
		if said == 0:
			book.fail(book.map + ".hint", "{%s}을 알리는 hint가 없다" % action)
		elif said > taught[action]:
			book.fail(book.map + ".hint", "{%s}을 알리는 hint가 %d개다. %d개여야 한다" % [action, said, taught[action]])
	var tall: int = 0
	for id: String in book.lines:
		tall += int(_tallest(book.lines[id]) >= 45.0)
	if tall == 0:
		book.fail(book.map + ".walls", "45 m 이상인 벽이 1개 이상이어야 한다")


static func check_built(data: Dictionary, ground: RefCounted) -> PackedStringArray:
	var book := _survey(data)
	if book.rows.is_empty():
		return PackedStringArray(["data: check를 먼저 통과해야 한다"])
	var plots := _plots(book)
	_check_truth(book, plots, ground)
	_check_spacing(book, plots)
	_check_places(book, ground)
	_check_clear(book, ground)
	_check_joints(book, plots)
	_check_margin(book, data, plots, ground)
	return PackedStringArray(book.out)


## check를 통과한 데이터를 다시 펼친다. 구조 오류는 check가 알리므로 여기서는 버린다.
static func _survey(data: Dictionary) -> Book:
	var book := _read(data)
	for row: Dictionary in book.rows.get("floors", []):
		_check_floor(book, row, data)
	for row: Dictionary in book.rows.get("walls", []):
		_check_wall(book, row)
	book.out.clear()
	return book


## floor id -> [Plot], 벽 id -> [발치 띠, 꼭대기 띠]
static func _plots(book: Book) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in book.rows["floors"]:
		if not book.floors.has(row["id"]):
			continue
		var plot := Plot.new()
		plot.id = row["id"]
		if row["kind"] == "pad":
			plot.poly = book.floors[plot.id]
			plot.y = row["y"]
			plot.tilt = row["tilt"]
			plot.box = Rect2(plot.poly[0], Vector2.ZERO)
			for p: Vector2 in plot.poly:
				plot.mid += p / plot.poly.size()
				plot.box = plot.box.expand(p)
		else:
			plot.rows = book.floors[plot.id]
			plot.box = Rect2(plot.rows[0][0], plot.rows[0][2], 0.0, 0.0)
			for p: PackedFloat32Array in plot.rows:
				var wide: float = maxf(p[4], p[5])
				plot.box = plot.box.merge(Rect2(p[0] - wide, p[2] - wide, wide * 2.0, wide * 2.0))
		plot.cores = _cores(plot)
		out[plot.id] = [plot]
	for id: String in book.lines:
		var pair: Array[Plot] = []
		for top: bool in [false, true]:
			var plot := Plot.new()
			var apron: float = book.by_id[id]["apron"]
			plot.id = id
			plot.line = book.lines[id]
			plot.top = top
			plot.near = Ground.BACK if top else -apron
			plot.far = Ground.TOP_END if top else Ground.BACK
			plot.box = Rect2(plot.line[0][0], plot.line[0][1], 0.0, 0.0)
			for p: Array in plot.line:
				plot.box = plot.box.expand(Vector2(p[0], p[1]))
			plot.box = plot.box.grow(maxf(apron, Ground.TOP_END))
			plot.cores = _cores(plot)
			pair.append(plot)
		out[id] = pair
	return out


## 가장자리까지의 거리(안쪽은 음수)와 그 자리의 고도.
static func _probe(plot: Plot, p: Vector2) -> Vector2:
	if not plot.line.is_empty():
		var s := _side(plot.line, p)
		var gap: float = maxf(plot.near - s[0], s[0] - plot.far)
		var edge: float = Vector2(s[1], maxf(gap, 0.0)).length()
		if s[1] <= 0.0 and gap <= 0.0:
			edge = maxf(gap, -minf(s[6], _length(plot.line) - s[6]))
		return Vector2(edge, _wall_y(plot.line, s[6], 3 if plot.top else 2))
	var best := Vector2(INF, 0.0)
	if not plot.poly.is_empty():
		var q := p
		for n: int in plot.poly.size():
			var near := Geometry2D.get_closest_point_to_segment(p, plot.poly[n - 1], plot.poly[n])
			if near.distance_to(p) < best.x:
				best.x = near.distance_to(p)
				q = near
		if Geometry2D.is_point_in_polygon(p, plot.poly):
			best.x = -best.x
			q = p
		return Vector2(best.x, plot.y + plot.tilt.dot(q - plot.mid))
	for n: int in range(1, plot.rows.size()):
		var a := plot.rows[n - 1]
		var b := plot.rows[n]
		var from := Vector2(a[0], a[2])
		var ab := Vector2(b[0], b[2]) - from
		var t: float = clampf((p - from).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var v := p - from - ab * t
		var column: int = 4 if v.cross(ab) > 0.0 else 5
		var edge: float = v.length() - lerpf(a[column], b[column], t)
		if edge < best.x:
			best = Vector2(edge, lerpf(a[1], b[1], t))
	return best


## 겹침과 고도를 잴 표본. 길은 가운데 선, pad는 2 m 격자, 벽 띠는 격자의 계단에서 벗어난 세 줄이다.
static func _cores(plot: Plot) -> PackedVector2Array:
	var out := PackedVector2Array()
	for row: PackedFloat32Array in plot.rows:
		out.append(Vector2(row[0], row[2]))
	if not plot.poly.is_empty():
		for i: int in floori(plot.box.size.x / 2.0) + 1:
			for j: int in floori(plot.box.size.y / 2.0) + 1:
				var p := plot.box.position + Vector2(i, j) * 2.0
				if _probe(plot, p).x <= -0.5:
					out.append(p)
	if not plot.line.is_empty():
		var long: float = _length(plot.line)
		var from: float = 7.5 if plot.top else plot.near + 0.5
		var to: float = 10.5 if plot.top else 2.5
		for n: int in floori((long - 1.0) / 2.0) + 1:
			var u: float = 0.5 + n * 2.0
			var at := _on_line(plot.line, u)
			var s := _side(plot.line, at)
			for behind: float in [from, (from + to) * 0.5, to]:
				out.append(at + Vector2(s[4], s[5]) * behind)
	return out


## 가장자리를 따라 찍은 표본. y는 선언한 고도다.
static func _rims(plot: Plot) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not plot.line.is_empty():
		for p: Vector2 in plot.cores:
			out.append(Vector3(p.x, _probe(plot, p).y, p.y))
	for n: int in plot.poly.size():
		var from := plot.poly[n - 1]
		var count: int = ceili(from.distance_to(plot.poly[n]) / 2.5)
		for k: int in count:
			var p := from.lerp(plot.poly[n], float(k) / count)
			out.append(Vector3(p.x, plot.y + plot.tilt.dot(p - plot.mid), p.y))
	for n: int in plot.rows.size():
		var row := plot.rows[n]
		var a := plot.rows[maxi(n - 1, 0)]
		var b := plot.rows[mini(n + 1, plot.rows.size() - 1)]
		var left := Vector3(b[2] - a[2], 0.0, a[0] - b[0]).normalized()
		out.append(Vector3(row[0], row[1], row[2]) + left * row[4])
		out.append(Vector3(row[0], row[1], row[2]) - left * row[5])
	return out


## floor 안쪽의 실제 지면이 선언한 고도인가. 다른 층과 겹치거나 벽 뒤 경계를 넘은 구간이 여기서 드러난다.
## 가장자리에서 1.4 m 안쪽은 격자 칸 전체가 floor에 들어 사면이 섞이지 않는다.
static func _check_truth(book: Book, plots: Dictionary, ground: Ground) -> void:
	for id: String in plots:
		for plot: Plot in plots[id]:
			var worst: float = 0.0
			var at := Vector2.ZERO
			for p: Vector2 in plot.cores:
				var hit := _probe(plot, p)
				if hit.x > -1.4 or (plot.line.is_empty() and _in_step(book, p)):
					continue
				var gap: float = absf(ground.height(p.x, p.y) - hit.y)
				if gap > worst:
					worst = gap
					at = p
			if worst > 1.0:
				book.fail(id + (".line" if book.kinds[id] == "wall" else ".pts"),
					"x %.0f, z %.0f의 지면이 선언한 고도와 %.1f m 다르다. 다른 floor나 벽 띠와 겹친다" % [at.x, at.y, worst])


## 벽 속에 숨는 격자의 계단 위인가.
static func _in_step(book: Book, p: Vector2) -> bool:
	for id: String in book.lines:
		var s := _side(book.lines[id], p)
		if s[1] <= 2.2 and s[0] > 2.8 and s[0] < 7.2:
			return true
	return false


## 겹치는 floor는 고도차 0.5 m 안에서 이어지고, 높이가 다른 floor는 3 m 이상 떨어져 있는가.
## 갈림길은 높이가 천천히 벌어지므로 이어진 자리에서 15 m까지는 묻지 않는다.
static func _check_spacing(book: Book, plots: Dictionary) -> void:
	for a: String in book.floors:
		var one: Plot = plots[a][0]
		for b: String in book.floors:
			var two: Plot = plots[b][0]
			if a == b or not one.box.grow(3.0).intersects(two.box):
				continue
			var joints := PackedVector2Array()
			var clashes: Array[Vector4] = []
			for rim: Vector3 in _rims(one):
				var p := _flat(rim)
				if not two.box.grow(3.0).has_point(p):
					continue
				var hit := _probe(two, p)
				var step: float = absf(hit.y - rim.y)
				if hit.x >= 3.0 - EPS or (step > 6.0 and _near_wall(book, p)):
					continue
				if step > 0.5 + EPS:
					clashes.append(Vector4(p.x, p.y, maxf(hit.x, 0.0), step))
				elif hit.x <= 0.0:
					joints.append(p)
			for clash: Vector4 in clashes:
				var joined: bool = false
				for p: Vector2 in joints:
					joined = joined or p.distance_to(Vector2(clash.x, clash.y)) <= 15.0
				if not joined:
					book.fail(a + ".pts", "x %.0f, z %.0f에서 고도가 %.1f m 다른 %s와 %.1f m 떨어져 있다. 3 m 이상이어야 한다" % [
						clash.x, clash.y, clash.w, b, clash.z])
					break


static func _near_wall(book: Book, p: Vector2) -> bool:
	for id: String in book.lines:
		var s := _side(book.lines[id], p)
		if s[1] <= 3.0 and s[0] >= -book.by_id[id]["apron"] and s[0] <= Ground.TOP_END:
			return true
	return false


static func _check_places(book: Book, ground: Ground) -> void:
	for list: String in ["props", "beats"]:
		for row: Dictionary in book.rows[list]:
			if row["pos"] is Vector3:
				_check_rest(book, ground, row["id"] + ".pos", row["pos"])
	for row: Dictionary in book.rows["solids"]:
		for n: int in (row["at"] as Array).size():
			var p: Array = row["at"][n]
			var where: String = "%s.at[%d]" % [row["id"], n]
			_check_rest(book, ground, where, Vector3(p[0], p[1], p[2]))
			if row["kind"] in ["house", "cave"] and ground.floor_at(p[0], p[2]) == "":
				book.fail(where, "굴과 집은 floor 위에 놓아야 한다")
	for row: Dictionary in book.rows["arenas"]:
		_check_rest(book, ground, row["id"] + ".center", row["center"])
	for row: Dictionary in book.rows["links"]:
		for key: String in ["from", "to"]:
			_check_rest(book, ground, "%s.%s" % [row["id"], key], row[key], false)


## 다리 끝은 다른 바닥에 놓여야 하므로 decks를 끄고 잰다.
static func _check_rest(book: Book, ground: Ground, where: String, p: Vector3, decks: bool = true) -> void:
	var y: float = _rest_y(book, ground, p, decks)
	if absf(y - p.y) > 1.0:
		book.fail(where, "y %.1f인데 설 수 있는 바닥은 %.1f다. 1 m 안으로 맞춘다" % [p.y, y])


## p에서 설 수 있는 면 가운데 p와 가장 가까운 고도. 땅, 벽 꼭대기의 덮개, 돌출부, 다리를 본다.
static func _rest_y(book: Book, ground: Ground, p: Vector3, decks: bool) -> float:
	var at := _flat(p)
	var ys := PackedFloat32Array([ground.height(p.x, p.z)])
	for id: String in book.lines:
		var line: Array = book.lines[id]
		var s := _side(line, at)
		if s[1] > 0.0:
			continue
		if s[0] >= 0.0 and s[0] <= 8.0:
			ys[0] = _wall_y(line, s[6], 3)  # 덮개 아래의 땅에는 설 수 없다
		for part: Dictionary in book.parts[id]["relief"]:
			if s[0] < 0.0 and part["kind"] in ["cone", "fan"] and -s[0] <= part["out"] + 0.5 \
					and absf(s[6] - part["u"]) <= part["half"] + 0.5:
				ys.append(part["y"])
	for link: Dictionary in book.rows["links"]:
		var a: Vector3 = link["from"]
		var b: Vector3 = link["to"]
		var q := Geometry2D.get_closest_point_to_segment(at, _flat(a), _flat(b))
		if decks and q.distance_to(at) <= link["w"] * 0.5:
			ys.append(lerpf(a.y, b.y, q.distance_to(_flat(a)) / _flat(a).distance_to(_flat(b))))
	var best: float = ys[0]
	for y: float in ys:
		if absf(y - p.y) < absf(best - p.y):
			best = y
	return best


## 마당의 clear 원이 선언한 바닥 위에 온전히 놓이는가.
static func _check_clear(book: Book, ground: Ground) -> void:
	for row: Dictionary in book.rows["arenas"]:
		var center: Vector3 = row["center"]
		for n: int in 48:
			var ring: float = (row["clear"] - 0.5) * (1.0 if n < 32 else 0.5)  # 다각형 모서리의 반올림 여유 0.5 m
			var p := _flat(center) + Vector2.from_angle(TAU * n / 32.0) * ring
			if ground.floor_at(p.x, p.y) == "":
				book.fail(row["id"] + ".clear", "x %.0f, z %.0f이 어느 floor에도 들지 않는다" % [p.x, p.y])
				break


## 경로의 앞뒤 요소가 실제로 맞닿는가. main은 벽의 한 층으로 들어와 다른 층으로 나가야 한다.
static func _check_joints(book: Book, plots: Dictionary) -> void:
	for row: Dictionary in book.rows["routes"]:
		var via: Array = row["via"]
		for n: int in range(1, via.size()):
			var met: bool = false
			for plot: Plot in plots.get(via[n - 1], []):
				met = met or _meets(book, plots, plot, via[n], true)
			for plot: Plot in plots.get(via[n], []):
				met = met or _meets(book, plots, plot, via[n - 1], false)
			if not met and not plots.has(via[n - 1]) and not plots.has(via[n]):
				met = _share(book, plots, via[n - 1], via[n])
			if not met:
				book.fail(row["id"] + ".via", "%s에서 %s로 이어지지 않는다. 1 m 이상 겹치고 고도차 0.5 m 이하거나, 8 m 이내로 뛰어내려야 한다" % [
					via[n - 1], via[n]])
		if row["kind"] != "main":
			continue
		for n: int in range(1, via.size() - 1):
			if book.kinds.get(via[n], "") != "wall" or not plots.has(via[n]):
				continue
			var foot: Plot = plots[via[n]][0]
			var top: Plot = plots[via[n]][1]
			var up: bool = _enters(book, plots, via[n - 1], foot) and _meets(book, plots, top, via[n + 1], true)
			var down: bool = _enters(book, plots, via[n - 1], top) and _meets(book, plots, foot, via[n + 1], true)
			if not up and not down:
				book.fail(row["id"] + ".via", "%s의 발치와 꼭대기를 앞뒤 요소가 하나씩 이어야 한다" % via[n])


## id의 요소에서 벽의 이 띠로 걸어 들어가거나 뛰어내릴 수 있는가.
static func _enters(book: Book, plots: Dictionary, id: String, tier: Plot) -> bool:
	if _meets(book, plots, tier, id, false):
		return true
	for plot: Plot in plots.get(id, []):
		if _drops(plot, tier):
			return true
	return false


## plot이 id의 요소와 맞닿는가. drop이면 plot에서 8 m 이내로 뛰어내리는 것도 친다.
static func _meets(book: Book, plots: Dictionary, plot: Plot, id: String, drop: bool) -> bool:
	for other: Plot in plots.get(id, []):
		if _overlap(plot, other) <= 0.5 + EPS or (drop and _drops(plot, other)):
			return true
	for mark: Vector3 in _marks(book, id):
		var hit := _probe(plot, _flat(mark))
		var slack: float = 6.0 if plot.top else 1.0  # 꼭대기 덮개는 띠보다 5 m 앞에서 시작한다
		if hit.x <= slack and absf(hit.y - mark.y) <= 1.0:
			return true
	var perch: Variant = (book.by_id.get(id, {}) as Dictionary).get("pos", null)
	if perch is String and not plot.line.is_empty():
		for part: Dictionary in book.parts[plot.id]["relief"]:
			if part["id"] == perch:
				return true
	return false


## 자리 하나로 나타나는 요소의 위치. 다리는 양 끝이다.
static func _marks(book: Book, id: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var row: Dictionary = book.by_id.get(id, {})
	for key: String in ["pos", "from", "to"]:
		if row.has(key) and row[key] is Vector3:
			out.append(row[key])
	return out


## floor가 아닌 두 요소가 바로 곁에 있거나 같은 floor 위에 있는가.
static func _share(book: Book, plots: Dictionary, a: String, b: String) -> bool:
	for one: Vector3 in _marks(book, a):
		for two: Vector3 in _marks(book, b):
			if one.distance_to(two) <= 3.0:
				return true
	for id: String in book.floors:
		if _meets(book, plots, plots[id][0], a, false) and _meets(book, plots, plots[id][0], b, false):
			return true
	return false


## 1 m 넘게 겹친 곳에서 가장 작은 고도차. 겹치지 않으면 INF.
static func _overlap(a: Plot, b: Plot) -> float:
	var best: float = INF
	if not a.box.intersects(b.box):
		return best
	for pair: Array in [[a, b], [b, a]]:
		for p: Vector2 in (pair[0] as Plot).cores:
			if not (pair[1] as Plot).box.has_point(p):
				continue
			var hit := _probe(pair[1], p)
			if hit.x <= -0.5:
				best = minf(best, absf(hit.y - _probe(pair[0], p).y))
	return best


## a의 가장자리에서 바로 아래의 b로 0.5~8 m 내려설 수 있는가. 비탈을 감안해 수평 6 m까지 본다.
static func _drops(a: Plot, b: Plot) -> bool:
	var around := b.box.grow(6.0)
	if not a.box.intersects(around):
		return false
	for rim: Vector3 in _rims(a):
		if not around.has_point(_flat(rim)):
			continue
		var hit := _probe(b, _flat(rim))
		if hit.x <= 6.0 and rim.y - hit.y > 0.5 and rim.y - hit.y <= 8.0:
			return true
	return false


## 경로에 쓰인 floor에서 걸어서 이어지는 칸을 모두 표시한다.
static func _reach(book: Book, plots: Dictionary, ground: Ground) -> Field:
	var field := Field.new(ground)
	var used: Dictionary = {}
	for row: Dictionary in book.rows["routes"]:
		for id: String in row["via"]:
			used[id] = true
	for id: String in plots:
		for plot: Plot in plots[id]:
			_stamp(field, plot, Field.DECLARED | (Field.SEED if used.has(id) else 0))
	# 실제로 설치하는 경계 상자 안에 중심이 들어간 칸만 막는다. 양끝을 돌아 나가면 그대로 검출한다.
	if PassLimit.FRONT.has(book.map):
		for prop: Dictionary in book.rows["props"]:
			if prop.kind != "gate":
				continue
			var seat := PassLimit.seat(book.map, prop)
			var corner := Vector2(seat.origin.x, seat.origin.z)
			var span := ceili(PassLimit.SIZE.length() * 0.5 / ground.cell)
			var inv := seat.affine_inverse()
			var half := PassLimit.SIZE * 0.5
			for i in range(-span, span + 1):
				for j in range(-span, span + 1):
					var cell := ((corner - ground.origin) / ground.cell).floor() + Vector2(i, j)
					if cell.x < 0 or cell.y < 0 or cell.x >= field.wide or cell.y >= field.deep:
						continue
					var p := field.middle(int(cell.y) * field.wide + int(cell.x))
					var local := (inv * Vector3(p.x, ground.height(p.x, p.y), p.y)).abs()
					if local.x <= half.x and local.z <= half.z and local.y <= half.y:
						field.mark(p, Field.ROCK)
	field.flood()
	return field


static func _stamp(field: Field, plot: Plot, flags: int) -> void:
	for n: int in range(1, plot.rows.size()):
		var a := plot.rows[n - 1]
		var b := plot.rows[n]
		var left := Vector2(b[2] - a[2], a[0] - b[0]).normalized()
		for k: int in 4:
			var t: float = k / 4.0
			var mid := Vector2(lerpf(a[0], b[0], t), lerpf(a[2], b[2], t))
			var across: float = -lerpf(a[5], b[5], t)
			while across <= lerpf(a[4], b[4], t):
				field.mark(mid + left * across, flags)
				across += 0.75
	if not plot.poly.is_empty():
		for i: int in ceili(plot.box.size.x):
			for j: int in ceili(plot.box.size.y):
				var p := plot.box.position + Vector2(i + 0.5, j + 0.5)
				if Geometry2D.is_point_in_polygon(p, plot.poly):
					field.mark(p, flags)
	if not plot.line.is_empty():
		for n: int in floori(_length(plot.line) / 0.75) + 1:
			var at := _on_line(plot.line, n * 0.75)
			var s := _side(plot.line, at)
			var behind: float = plot.near
			while behind <= plot.far:
				var inside: bool = not plot.top and behind > 0.0  # 격자는 발치 고도지만 바위 속이다
				field.mark(at + Vector2(s[4], s[5]) * behind, Field.ROCK if inside else flags)
				behind += 0.75


static func _check_margin(book: Book, data: Dictionary, plots: Dictionary, ground: Ground) -> void:
	var field := _reach(book, plots, ground)
	var inner := (data["bounds"] as Rect2).grow(-20.0)
	for i: int in field.state.size():
		if (field.state[i] & Field.REACHED) != 0 and not inner.has_point(field.middle(i)):
			var p := field.middle(i)
			book.fail(book.map + ".bounds", "x %.0f, z %.0f까지 걸어서 닿는다. 바깥 20 m는 닿지 않아야 한다" % [p.x, p.y])
			return


static func check_stage(maps: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var books: Dictionary = {}
	var stage: Dictionary = {}  # 처음 읽힌 맵의 스테이지. 다른 스테이지의 맵이 섞이면 그 맵이 오류다
	for n: int in maps.size():
		var book := _read(maps[n]) if maps[n] is Dictionary else Book.new()
		if book.rows.is_empty():
			out.append("stage.maps[%d]: check를 먼저 통과한 맵 데이터여야 한다" % n)
			continue
		if stage.is_empty():
			stage = book.stage
		if books.has(book.map) or not book.map in stage["maps"]:
			out.append("stage.%s: %s가 한 번씩만 있어야 한다" % [book.map, ", ".join(PackedStringArray(stage["maps"]))])
			continue
		books[book.map] = book
		out.append_array(check(maps[n]))
	if stage.is_empty():
		stage = STAGES[0]
	var stones: int = 0
	var owners: Dictionary = {}
	var figures: Dictionary = {}
	for map: String in stage["maps"]:
		if not books.has(map):
			out.append("stage.%s: 맵이 없다" % map)
			continue
		var book: Book = books[map]
		stones += book.count("stone")
		for id: String in book.by_id:
			if owners.has(id) and (stage["doors"] as Dictionary).get(id, "") != "portal":
				out.append("%s.id: %s와 %s에 모두 있다" % [id, owners[id], map])
			owners[id] = map
		for door: String in NEIGHBORS[map]:
			var other: String = NEIGHBORS[map][door]
			var here: Dictionary = book.by_id.get(door, {})
			var there: Dictionary = books[other].by_id.get(door, {}) if books.has(other) else {}
			if here.get("to", "") != other or there.get("to", "") != map:
				out.append("%s.to: %s와 %s의 출입구가 서로를 가리키지 않는다" % [door, map, other])
		for id: String in book.by_id:
			var row: Dictionary = book.by_id[id]
			for key: String in ["pts", "poly", "line"]:
				if not row.has(key) or book.kinds[id] == "slick":
					continue
				for figure: String in _figures(row[key], 2 if key == "pts" else 1):
					var twin: String = figures.get(figure, "")
					if twin != "" and owners[twin] != map:
						out.append("%s.%s: %s와 같은 좌표열이거나 옮기고 돌린 복제다" % [id, key, twin])
						break
					figures[figure] = id
	if stones != 4:
		out.append("stage.stone: %d개다. 세 맵을 합쳐 4개여야 한다" % stones)
	return out


## 좌표열의 지문. 점이 4개 이상이면 옮기거나 돌리거나 뒤집어도 같은 변 길이와 꺾임도 함께 남긴다.
static func _figures(rows: Array, z: int) -> PackedStringArray:
	var spots := PackedStringArray()
	var turns := PackedStringArray()
	var last := Vector2.ZERO
	var before := Vector2.ZERO
	for n: int in rows.size():
		if not rows[n] is Array or (rows[n] as Array).size() <= z \
				or not _typed(rows[n][0], "number") or not _typed(rows[n][z], "number"):
			return PackedStringArray()  # 형식 오류는 check가 알린다
		var p := Vector2(rows[n][0], rows[n][z])
		spots.append("%.1f,%.1f" % [p.x, p.y])
		var ab := p - last
		if n > 1:  # 앞 점의 꺾임. 다음 점을 검사하기 전에 읽지 않는다
			turns.append("%.0f" % rad_to_deg(absf(before.angle_to(ab))))
		if n > 0:
			turns.append("%.1f" % ab.length())
		last = p
		before = ab
	var out := PackedStringArray(["at " + " ".join(spots)])
	if rows.size() > 3:
		out.append("by " + " ".join(turns))
	return out


## [가설] 목표의 측정값. 한 줄이 "id.항목: 측정값 (목표)"다. 선언한 데이터와 계산한 지면만 재며 플레이 기록이 아니다.
static func report(data: Dictionary, ground: RefCounted) -> PackedStringArray:
	var out := PackedStringArray()
	var book := _survey(data)
	if book.rows.is_empty():
		return out
	var plots := _plots(book)
	var field := _reach(book, plots, ground)
	var reached: int = 0
	var wild: int = 0
	for flags: int in field.state:
		reached += int((flags & Field.REACHED) != 0)
		wild += int((flags & Field.REACHED) != 0 and (flags & Field.DECLARED) == 0)
	out.append("%s.걷는 면적: %.0f m²이고 floor 밖이 %.1f%%다 (목표 35%% 이하)" % [
		book.map, reached * Ground.CELL * Ground.CELL, 100.0 * wild / maxi(reached, 1)])
	for row: Dictionary in book.rows["walls"]:
		for n: int in (row["ways"] as Array).size():
			var way := _way(book, row, row["ways"][n])
			var spots: PackedVector2Array = way.get("spots", PackedVector2Array())
			var gap: float = 0.0
			var run: float = 0.0
			for k: int in range(1, spots.size()):
				run += spots[k - 1].distance_to(spots[k])
				gap = maxf(gap, run)
				if k in way["rests"]:
					run = 0.0
			out.append("%s.ways[%d]: 쉬는 곳 사이가 최대 %.1f m다 (목표 22 m 이하)" % [row["id"], n, gap])
	for row: Dictionary in book.rows["routes"]:
		if row["kind"] == "main":
			out.append_array(_report_valley(book, plots, ground, row, data["bounds"]))
	return out


## main을 20 m마다 끊어 눈높이에서 길 양옆의 하늘선을 잰다.
static func _report_valley(book: Book, plots: Dictionary, ground: Ground, route: Dictionary,
		bounds: Rect2) -> PackedStringArray:
	var count: int = 0
	var good: int = 0
	var walked: float = 0.0
	var open := PackedStringArray()
	for line: PackedVector3Array in _path(book, plots, route["via"]):
		var run: float = 0.0
		var next: float = 0.0
		for n: int in range(1, line.size()):
			var a := _flat(line[n - 1])
			var ab := _flat(line[n]) - a
			while next <= run + ab.length() and ab.length() > 0.01:
				var p := a + ab * ((next - run) / ab.length())
				var left := Vector2(ab.y, -ab.x).normalized()
				var one: float = _skyline(ground, bounds, p, left)
				var two: float = _skyline(ground, bounds, p, -left)
				count += 1
				if maxf(one, two) >= 35.0 and minf(one, two) >= 20.0:
					good += 1
				else:
					open.append("(%.0f, %.0f) %.0f/%.0f" % [p.x, p.y, maxf(one, two), minf(one, two)])
				next += 20.0
			run += ab.length()
		walked += run
	return PackedStringArray([
		"%s.산속: 표본 %d곳 중 %.0f%%가 높은 쪽 35도, 낮은 쪽 20도 이상이다 (목표 80%%). 미달 %s" % [
			route["id"], count, 100.0 * good / maxi(count, 1), ", ".join(open) if not open.is_empty() else "없음"],
		"%s.길이: 벽을 뺀 선의 수평 길이가 %.0f m다" % [route["id"], walked]])


## 경로가 지나는 선. 벽에서 끊고 그 뒤를 새로 시작한다. pad는 앞뒤 요소 사이를 곧게 지난다.
static func _path(book: Book, plots: Dictionary, via: Array) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var line := PackedVector3Array()
	for n: int in via.size():
		if book.lines.has(via[n]):
			out.append(line)
			line = PackedVector3Array()
			continue
		if not book.floors.has(via[n]):
			if book.kinds.get(via[n], "") != "link":
				line.append_array(PackedVector3Array(_marks(book, via[n])))
			continue
		var rows: Array[PackedFloat32Array] = (plots[via[n]][0] as Plot).rows
		if rows.is_empty():
			continue
		var from: int = _nearest_row(book, plots, rows, via[n - 1]) if n > 0 else 0
		var to: int = _nearest_row(book, plots, rows, via[n + 1]) if n + 1 < via.size() else rows.size() - 1
		for k: int in absi(to - from) + 1:
			var row := rows[from + k * signi(to - from)]
			line.append(Vector3(row[0], row[1], row[2]))
	out.append(line)
	return out


static func _nearest_row(book: Book, plots: Dictionary, rows: Array[PackedFloat32Array], id: String) -> int:
	var best: float = INF
	var found: int = 0
	for n: int in rows.size():
		var p := Vector2(rows[n][0], rows[n][2])
		var far: float = INF
		for plot: Plot in plots.get(id, []):
			far = minf(far, _probe(plot, p).x)
		for mark: Vector3 in _marks(book, id):
			far = minf(far, p.distance_to(_flat(mark)))
		if far < best:
			best = far
			found = n
	return found


static func _skyline(ground: Ground, bounds: Rect2, p: Vector2, way: Vector2) -> float:
	var eye: float = ground.height(p.x, p.y) + 1.6
	var best: float = -90.0
	var far: float = 3.0
	while bounds.has_point(p + way * far):
		best = maxf(best, rad_to_deg(atan2(ground.height(p.x + way.x * far, p.y + way.y * far) - eye, far)))
		far += maxf(1.5, far * 0.04)
	return best


## Vector2 목록이 단순 다각형이면 그대로, 아니면 빈 배열.
static func _outline(points: Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for p: Variant in points:
		if not _typed(p, "vec2"):
			return PackedVector2Array()
		poly.append(p)
	return poly if poly.size() > 2 and not Geometry2D.triangulate_polygon(poly).is_empty() else PackedVector2Array()


static func _length(line: Array) -> float:
	var sum: float = 0.0
	for n: int in range(1, line.size()):
		sum += Vector2(line[n][0], line[n][1]).distance_to(Vector2(line[n - 1][0], line[n - 1][1]))
	return sum


## 벽선을 따라 u만큼 간 자리의 (x, z).
static func _on_line(line: Array, u: float) -> Vector2:
	return Vector2(_wall_y(line, u, 0), _wall_y(line, u, 1))


## 벽선을 따라 u만큼 간 자리의 발치(column 2)나 꼭대기(column 3).
static func _wall_y(line: Array, u: float, column: int) -> float:
	var left: float = maxf(u, 0.0)
	for n: int in range(1, line.size()):
		var long: float = Vector2(line[n][0], line[n][1]).distance_to(Vector2(line[n - 1][0], line[n - 1][1]))
		if left <= long:
			return lerpf(line[n - 1][column], line[n][column], left / long)
		left -= long
	return line[-1][column]
