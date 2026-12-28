extends RefCounted
## 지면과, 장식을 놓을 자리. 실제 지면의 높이와 법선, 그 자리가 길인지 물가인지 벼랑인지, 무엇을 놓을 수 있고 안 되면 왜인지를 준다.
## 읽기만 하며 충돌, 판정, 표현을 만들지 않는다. 쓰는 법은 docs/hydro/api.md에 있다. 배치 검사는 tests/hydro/placement.gd에서 실행한다.

const Ground := preload("res://src/geo/ground.gd")
const Water := preload("res://src/geo/water.gd")

# at()의 area와 raster()의 칸에 서는 표시
const WATER := 1 << 0  # 계획 수면보다 낮은 땅
const BANK := 1 << 1  # 젖은 둔덕. 물가에서 3 m 안, 수면 위 0.7 m까지의 걷는 경사
const WORN := 1 << 2  # 물에 닿은 바위. 물가에서 4 m 안의 40도를 넘는 비탈
const PATH := 1 << 3  # 길의 폭 안
const WALK := 1 << 4  # 길에서 걸어서 이어지는 땅
const CLIFF := 1 << 5  # 50도를 넘는 비탈과 벽
const BRINK := 1 << 6  # 벼랑 끝. 2.5 m 안에서 3 m 넘게 떨어지는 걷는 땅이다. 풀과 눈이 덮으면 발밑을 못 본다
const KEEP := 1 << 7  # 전투터, 돌을 차는 줄, 물건 곁
const LOW := 1 << 8  # 여기부터 셋은 raster()에만 선다. 풀, 이끼, 잔돌을 놓을 수 있다
const TREE := 1 << 9  # 나무를 세울 수 있다
const ROCK := 1 << 10  # 큰 바위를 놓을 수 있다

const SIZE := {"low": Vector2(0.0, 0.5), "tree": Vector2(3.0, 10.0), "rock": Vector2(2.5, 3.0)}  # 크기를 주지 않을 때의 [반지름, 키]
const STEEP := {"low": 50.0, "tree": 35.0, "rock": 50.0}  # 놓을 수 있는 가장 가파른 비탈
const FORM := {  # 높이마다의 굵기. [키에 대한 비율, 반지름에 대한 비율]. solids.gd의 소나무 수관, 바위와 같다
	"tree": [Vector2(0.5, 0.3), Vector2(0.62, 1.0), Vector2(0.8, 0.8), Vector2(1.0, 0.2)],
	"rock": [Vector2(-0.35, 0.78), Vector2(0.0, 0.95), Vector2(0.12, 1.0), Vector2(0.5, 0.92), Vector2(0.82, 0.62), Vector2(1.0, 0.26)]}
const EYES: Array[Vector2] = [Vector2(5.416, 0.552), Vector2(5.446, 2.272), Vector2(4.763, 4.257)]  # 게임 카메라가 발에서 [뒤로, 위로] 물러난 거리. 시선을 위로 10도, 평소 8도 아래, 30도 아래로 둘 때다
const AHEAD: Array[float] = [6.0, 12.0, 18.0, 24.0, 30.0]  # 걸으며 내다보는 앞길
const WALKS := 40.0  # 걷는 한계
const ROOM := 6.0  # 재어 줄 수 있는 가장 큰 반지름
const NEAR := 12.0  # 길을 찾는 거리. 카메라가 물러난 거리에 ROOM을 더한 것보다 멀다
const BIN := 8.0

var water: RefCounted  # water.gd. 계획이 없는 맵이면 물이 없다

var _ground: RefCounted
var _bounds: Rect2
var _roads: Array[Road] = []
# 지형 높이만으로 배치를 결정할 수 없는 곳. 상판과 미확정 수로는 보행로 목록과 분리한다.
var _reservations: Array[Road] = []
var _by_reservation := {}
var _tracks: Array[PackedVector3Array] = []  # 길마다 약 2 m 간격의 실제 바닥
var _spots: Array[Array] = []  # 비우는 자리. [까닭, 한쪽 끝, 다른 끝, 반지름]
var _walls: Array[PackedVector2Array] = []
var _solids: Array[Array] = []  # 이미 놓인 지물. [가운데, 도, 가로 반지름, 세로 반지름]
var _lines: Array[Array] = []  # 가리면 안 되는 선. [까닭, 눈, 표적]
var _state := PackedByteArray()  # 지면 칸마다 1은 걸어서 닿는 땅, 2는 벽 속
var _by_road := {}  # Vector2i 칸 → 그 칸에서 NEAR 안에 드는 _roads의 번호
var _by_line := {}  # Vector2i 칸 → 그 칸에서 ROOM 안에 드는 _lines의 번호
var _brinks := {}  # Vector2i 칸 → 벼랑 끝의 점들. 물은 칸만 셈해 둔다
var _looked := false


## 길의 한 조각. 넓은 바닥(pad)이면 poly만 쓴다.
class Road:
	var id: String
	var deck := false
	var a: Vector3
	var b: Vector3
	var left: Vector2  # 두 끝의 폭
	var right: Vector2
	var poly := PackedVector2Array()
	var box: Rect2

	## 가장자리까지의 거리. 안쪽은 음수다. schema.gd의 _probe()와 같다.
	func edge(p: Vector2) -> float:
		if not poly.is_empty():
			var best := INF
			for n: int in poly.size():
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[n - 1], poly[n])))
			return -best if Geometry2D.is_point_in_polygon(p, poly) else best
		var from := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - from
		var t := clampf((p - from).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var v := p - from - ab * t
		var wide := left if v.cross(ab) > 0.0 else right
		return v.length() - lerpf(wide.x, wide.y, t)


## 연 맵의 땅과 물. map은 그룹 "map"의 노드이고 playable 뒤에 부른다. 한 번 만들어 들고 쓴다. 여섯 맵 모두에서 된다.
static func of(map: Node3D) -> RefCounted:
	var land := new()
	land._setup(map)
	return land


# 공개 조회 -----------------------------------------------------------------

## (x, z)의 땅. pos는 실제 충돌 면, slope는 도, path는 12 m 안에서 가장 가까운 길의 id, edge는 그 가장자리까지의 거리(안쪽은 음수),
## water는 water.at(), area는 WATER부터 KEEP까지의 표시다. deck은 상판, channel은 수위 미확정 하상이다.
## 둘 모두 경계에서 6 m 이내일 때 id와 부호 있는 거리(_edge)를 준다. pos는 상판 아래의 실제 지면이다.
func at(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var out := {"pos": Vector3(x, _ground.height(x, z), z), "normal": normal(x, z), "path": "", "edge": INF, "water": water.at(x, z)}
	out["slope"] = rad_to_deg(acos(out["normal"].y))
	for n: int in _by_road.get(_tile(p), []):
		var gap := _roads[n].edge(p)
		if gap < out["edge"] and gap <= NEAR:
			out["edge"] = gap
			out["path"] = _roads[n].id
	out["deck"] = ""
	out["channel"] = ""
	out["deck_edge"] = INF
	out["channel_edge"] = INF
	for n: int in _by_reservation.get(_tile(p), []):
		var road := _reservations[n]
		var key := "deck" if road.deck else "channel"
		var dist := road.edge(p)
		if dist <= ROOM and dist < out[key + "_edge"]:
			out[key] = road.id
			out[key + "_edge"] = dist
	out["area"] = _area(p, out)
	return out


## 이 자리에 놓으면 안 되는 까닭들. 비었으면 놓아도 된다. what은 low(풀, 이끼, 잔돌), tree, rock이고 size는 [반지름, 키]다.
## invalid 잘못된 종류·좌표·규격, edge 맵 밖, slope 비탈, path 길·다리, water 물·미확정 하상, arena 전투터, kick 차는 줄, prop 물건 곁, wall 벽 앞뒤, solid 이미 놓인 지물, brink 벼랑 끝,
## sight 관찰 지점의 시선, ahead 앞길을 보는 시선, camera 카메라가 드는 자리
func bars(x: float, z: float, what := "low", size := Vector2.ZERO) -> PackedStringArray:
	if not SIZE.has(what) or not is_finite(x) or not is_finite(z):
		return PackedStringArray(["invalid"])
	if size == Vector2.ZERO:
		size = SIZE[what]
	if not _valid_size(size):
		return PackedStringArray(["invalid"])
	return _bars(Vector2(x, z), at(x, z), what, size, false)


## 배치 후보는 유효한 반지름과 키가 있어야 주변 물길·시야를 검사할 수 있다.
static func _valid_size(size: Vector2) -> bool:
	return size.is_finite() and size.x >= 0.0 and size.x <= ROOM and size.y > 0.0


## rect를 step 간격으로 나눈 칸마다 한가운데의 표시. 서쪽에서 동쪽으로, 북쪽 줄부터 적는다. 크기는 [반지름, 키]다.
func raster(rect: Rect2, step: float, tree := Vector2(3.0, 10.0), rock := Vector2(2.5, 3.0)) -> PackedInt32Array:
	if not rect.is_finite() or not rect.end.is_finite() or not rect.has_area() or step <= 0.0 or not is_finite(step):
		return PackedInt32Array()
	if not _valid_size(tree) or not _valid_size(rock):
		return PackedInt32Array()
	var shape := (rect.size / step).ceil()
	if not shape.is_finite() or shape.x * shape.y > 2147483647:
		return PackedInt32Array()
	var count := Vector2i(shape)
	var out := PackedInt32Array()
	for iz: int in count.y:
		for ix: int in count.x:
			var p := rect.position + Vector2(ix + 0.5, iz + 0.5) * step
			var here := at(p.x, p.y)
			var bits: int = here["area"]
			for row: Array in [["low", SIZE["low"], LOW], ["tree", tree, TREE], ["rock", rock, ROCK]]:
				if _bars(p, here, row[0], row[1], true).is_empty():
					bits |= row[2]
			out.append(bits)
	return out


## 충돌 삼각형의 법선. ground.gd의 height()와 같은 면이다.
func normal(x: float, z: float) -> Vector3:
	var size: Vector2i = _ground.size
	var gx: float = (x - _ground.origin.x) / _ground.cell
	var gz: float = (z - _ground.origin.y) / _ground.cell
	var ix := clampi(int(gx), 0, size.x - 2)
	var iz := clampi(int(gz), 0, size.y - 2)
	var fx := gx - ix
	var fz := gz - iz
	var n := iz * size.x + ix
	var a: float = _ground.heights[n]
	var b: float = _ground.heights[n + 1]
	var c: float = _ground.heights[n + size.x]
	var d: float = _ground.heights[n + size.x + 1]
	var rise := Vector2(d - c, d - b)
	if absf(a - d) <= absf(b - c):
		rise = Vector2(b - a, d - b) if fx >= fz else Vector2(d - c, c - a)
	elif fx + fz <= 1.0:
		rise = Vector2(b - a, c - a)
	return Vector3(-rise.x, _ground.cell, -rise.y).normalized()


# 표시와 까닭 ----------------------------------------------------------------

func _area(p: Vector2, here: Dictionary) -> int:
	var out := 0
	var slope: float = here["slope"]
	var wet: Dictionary = here["water"]
	if not wet.is_empty():
		if wet["wet"]:
			out |= WATER
		elif wet["shore"] <= 3.0 and here["pos"].y - wet["surface"] <= 0.7 and slope <= WALKS:
			out |= BANK
		elif wet["shore"] <= 4.0 and slope > WALKS:
			out |= WORN
	if here["edge"] <= 0.0:
		out |= PATH
	var state := _state_at(p)
	if state == 1 and slope <= WALKS:
		out |= WALK
	if state == 2 or slope > 50.0:
		out |= CLIFF
	if _falls_away(p):
		out |= BRINK
	if here["deck_edge"] <= 0.0 or here["channel_edge"] <= 0.0 or not _kept(p, 0.0).is_empty():
		out |= KEEP
	return out


## one이면 까닭 하나를 찾는 대로 그친다.
func _bars(p: Vector2, here: Dictionary, what: String, size: Vector2, one: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var body := 0.0 if what == "tree" else size.x  # 나무는 밑동이 가늘어 길과 물과 끝까지의 거리를 가운데에서 잰다
	var wet: Dictionary = here["water"]
	if not _bounds.has_point(p):
		out.append("edge")
	if here["slope"] > STEEP[what] or _state_at(p) == 2:
		out.append("slope")
	if here["deck_edge"] <= size.x or here["edge"] <= body + (0.0 if what == "low" else 0.6):
		out.append("path")
	if here["channel_edge"] <= size.x or (not wet.is_empty() and wet["shore"] <= body + (1.0 if what == "tree" else 0.0)):
		out.append("water")
	if one and not out.is_empty():
		return out
	out.append_array(_kept(p, size.x))
	if _fills(p, size.x):
		out.append("solid")
	if _near_brink(p, body + (0.6 if what == "tree" else 0.0)):
		out.append("brink")
	if what == "low" or (one and not out.is_empty()):
		return out
	if _by_wall(p, size.x):
		out.append("wall")
	out.append_array(_hides(p, here["pos"].y, what, size))
	return out


func _kept(p: Vector2, spare: float) -> PackedStringArray:
	var out := PackedStringArray()
	for spot: Array in _spots:
		if not spot[0] in out and p.distance_to(Geometry2D.get_closest_point_to_segment(p, spot[1], spot[2])) <= spot[3] + spare:
			out.append(spot[0])
	return out


func _fills(p: Vector2, spare: float) -> bool:
	for solid: Array in _solids:
		var v: Vector2 = (p - solid[0]).rotated(deg_to_rad(solid[1]))
		if (v / Vector2(solid[2] + spare, solid[3] + spare)).length() <= 1.0:
			return true
	return false


## 벽 앞은 벽에 붙고 떨어지는 자리라 넓게, 뒤는 올라서는 자리라 좁게 비운다.
func _by_wall(p: Vector2, spare: float) -> bool:
	for line: PackedVector2Array in _walls:
		for n: int in range(1, line.size()):
			var v := p - Geometry2D.get_closest_point_to_segment(p, line[n - 1], line[n])
			if v.length() <= spare + (3.0 if v.cross(line[n] - line[n - 1]) > 0.0 else 11.0):
				return true
	return false


## 밑동의 고도가 y인 것이 가리는 시선과, 그 속에 드는 카메라.
func _hides(p: Vector2, y: float, what: String, size: Vector2) -> PackedStringArray:
	_look()
	var out := PackedStringArray()
	for n: int in _by_line.get(_tile(p), []):
		var line: Array = _lines[n]
		if line[0] in out:
			continue
		var from := Vector2(line[1].x, line[1].z)
		var ab := Vector2(line[2].x, line[2].z) - from
		var t := clampf((p - from).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(from + ab * t) <= _girth(what, (lerpf(line[1].y, line[2].y, t) - y) / size.y) * size.x:
			out.append(line[0])
	for n: int in _by_road.get(_tile(p), []):
		if not _roads[n].poly.is_empty():
			continue
		var feet := _roads[n].a
		var far := p.distance_to(Vector2(feet.x, feet.z))
		for eye: Vector2 in EYES:
			if absf(far - eye.x) <= _girth(what, (feet.y + eye.y - y) / size.y) * size.x:
				out.append("camera")
				return out
	return out


## 키에 대한 높이 rel에서의 굵기. 위아래로 벗어나면 닿지 않는다.
static func _girth(what: String, rel: float) -> float:
	var form: Array = FORM[what]
	for n: int in range(1, form.size()):
		if rel >= form[n - 1].x and rel <= form[n].x:
			return remap(rel, form[n - 1].x, form[n].x, form[n - 1].y, form[n].y)
	return -1.0


# 벼랑 끝 --------------------------------------------------------------------

## 걸어서 닿는 마른 땅이고 2.5 m 안에서 3 m 넘게 떨어지는가. 가장 낮은 자리는 격자점이거나 둘레에 있다.
func _falls_away(p: Vector2) -> bool:
	if _state_at(p) != 1 or normal(p.x, p.y).y < cos(deg_to_rad(WALKS)):
		return false
	var least: float = _ground.height(p.x, p.y) - 3.0
	var size: Vector2i = _ground.size
	var g: Vector2 = (p - _ground.origin) / _ground.cell
	var low := Vector2i((g - Vector2(1.7, 1.7)).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var high := Vector2i((g + Vector2(1.7, 1.7)).ceil()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var found := false
	var lowest := INF
	for iz: int in range(low.y, high.y + 1):
		for ix: int in range(low.x, high.x + 1):
			var y: float = _ground.heights[iz * size.x + ix]
			lowest = minf(lowest, y)
			found = found or (y <= least and g.distance_to(Vector2(ix, iz)) * _ground.cell <= 2.5)
	if lowest > least:
		return false
	for k: int in (0 if found else 24):
		var q := p + Vector2.from_angle(k * TAU / 24.0) * 2.5
		found = found or _ground.height(q.x, q.y) <= least
	return found and not water.at(p.x, p.y).get("wet", false)


## reach 안에 벼랑 끝이 있는가. 0.5 m 간격의 점으로 본다.
func _near_brink(p: Vector2, reach: float) -> bool:
	if _falls_away(p):
		return true
	if reach <= 0.0:
		return false
	var low := _tile(p - Vector2(reach, reach))
	var high := _tile(p + Vector2(reach, reach))
	for iz: int in range(low.y, high.y + 1):
		for ix: int in range(low.x, high.x + 1):
			var at_tile := Vector2i(ix, iz)
			if not _brinks.has(at_tile):
				var found := PackedVector2Array()
				for k: int in 256:
					var q := (Vector2(at_tile) + Vector2((k % 16) + 0.5, (k >> 4) + 0.5) / 16.0) * BIN
					if _falls_away(q):
						found.append(q)
				_brinks[at_tile] = found
			for q: Vector2 in _brinks[at_tile]:
				if p.distance_to(q) <= reach:
					return true
	return false


# 준비 ----------------------------------------------------------------------

func _setup(map: Node3D) -> void:
	water = Water.of(map)
	_ground = map.ground
	_bounds = map.data["bounds"]
	for row: Dictionary in map.data["floors"]:
		if row["kind"] != "stream":
			_add_road(row)
		elif water.rivers().is_empty():
			_add_road(row, true)
	for link: Dictionary in map.data["links"]:
		var deck := Road.new()
		deck.id = link["id"]
		deck.deck = true
		deck.a = link["from"]
		deck.b = link["to"]
		deck.left = Vector2.ONE * link["w"] * 0.5
		deck.right = deck.left
		deck.box = Rect2(deck.a.x, deck.a.z, 0.0, 0.0).expand(Vector2(deck.b.x, deck.b.z)).grow(deck.left.x)
		_reservations.append(deck)
	for n: int in _reservations.size():
		_bin(_by_reservation, _reservations[n].box.grow(ROOM), n)
	for n: int in _roads.size():
		_bin(_by_road, _roads[n].box.grow(NEAR), n)
	for row: Dictionary in map.data["walls"]:
		var line := PackedVector2Array()
		for p: Array in row["line"]:
			line.append(Vector2(p[0], p[1]))
		_walls.append(line)
	for row: Dictionary in map.data["solids"]:
		for p: Array in row["at"]:
			_solids.append([Vector2(p[0], p[2]), p[3], row["size"].x * 0.5, row["size"].z * 0.5])
	_add_spots(map.data)
	_flood()
	for beat: Dictionary in map.data["beats"]:
		for id: String in beat["see"]:
			_add_sight(beat["pos"], _target(map, id))


func _add_road(row: Dictionary, reserve := false) -> void:
	if row["kind"] == "pad":
		var pad := Road.new()
		pad.id = row["id"]
		for p: Array in row["poly"]:
			pad.poly.append(Vector2(p[0], p[1]))
		pad.box = Rect2(pad.poly[0], Vector2.ZERO)
		for p: Vector2 in pad.poly:
			pad.box = pad.box.expand(p)
		_roads.append(pad)
		return
	var rows := Ground.trace(row["pts"], 2.0)
	var track := PackedVector3Array()
	for p: PackedFloat32Array in rows:
		track.append(Vector3(p[0], _ground.height(p[0], p[2]), p[2]))
	for n: int in range(1, rows.size()):
		var road := Road.new()
		road.id = row["id"]
		road.a = track[n - 1]
		road.b = track[n]
		road.left = Vector2(rows[n - 1][4], rows[n][4])
		road.right = Vector2(rows[n - 1][5], rows[n][5])
		var wide := maxf(road.left[road.left.max_axis_index()], road.right[road.right.max_axis_index()])
		road.box = Rect2(road.a.x, road.a.z, 0.0, 0.0).expand(Vector2(road.b.x, road.b.z)).grow(wide)
		if reserve:
			_reservations.append(road)
		else:
			_roads.append(road)
	if not reserve:
		_tracks.append(track)


func _add_spots(data: Dictionary) -> void:
	for row: Dictionary in data["arenas"]:
		var mid := Vector2(row["center"].x, row["center"].z)
		_spots.append(["arena", mid, mid, row["clear"]])
	# schema.gd가 검증한 전투터별 기믹을 사용한다. 인접 전투터의 더 가까운 돌과 섞지 않는다.
	var origins := {}
	for row: Dictionary in data["props"]:
		if row["kind"] in ["fire", "kickrock", "splash"]:
			origins[row["arena"]] = Vector2(row["pos"].x, row["pos"].z)
	for row: Dictionary in data["props"]:
		if row["pos"] is String or row["kind"] in ["hint", "kickrock", "splash"]:
			continue
		var p := Vector2(row["pos"].x, row["pos"].z)
		if row["kind"] != "dummy":
			_spots.append(["prop", p, p, 5.0 if row["kind"] == "portal" else 3.0])
			continue
		_spots.append(["kick", origins[row["arena"]], p, 2.0])


## 길 바닥에서 걸어서 이어지는 지면 칸. schema.gd의 Field와 같은 규칙이다.
func _flood() -> void:
	var wide: int = _ground.size.x - 1
	_state.resize(wide * (_ground.size.y - 1))
	for line: PackedVector2Array in _walls:  # 벽선 뒤 5 m까지의 격자는 발치 고도지만 바위 속이다
		for n: int in range(1, line.size()):
			var ab := line[n] - line[n - 1]
			var back := Vector2(ab.y, -ab.x).normalized()
			for u: int in floori(ab.length() / 0.75) + 1:
				for k: int in 7:
					_state[_quad(line[n - 1] + ab.normalized() * u * 0.75 + back * (0.25 + k * 0.75))] = 2
	var open := PackedInt32Array()
	for road: Road in _roads:
		var i := _quad(Vector2(road.a.x, road.a.z))
		if road.poly.is_empty() and _state[i] == 0 and _walkable(i):
			_state[i] = 1
			open.append(i)
	while not open.is_empty():
		var i := open[-1]
		open.resize(open.size() - 1)
		for step: int in [-1, 1, -wide, wide]:
			var j := i + step
			if j < 0 or j >= _state.size() or (absi(step) == 1 and absi(j % wide - i % wide) != 1):
				continue
			if _state[j] == 0 and _walkable(j):
				_state[j] = 1
				open.append(j)


func _walkable(i: int) -> bool:
	var wide: int = _ground.size.x - 1
	var n := i + floori(float(i) / wide)
	var a: float = _ground.heights[n]
	var b: float = _ground.heights[n + 1]
	var c: float = _ground.heights[n + wide + 1]
	var d: float = _ground.heights[n + wide + 2]
	var most: float = tan(deg_to_rad(WALKS)) * _ground.cell
	if absf(a - d) <= absf(b - c):
		return Vector2(b - a, d - b).length() <= most and Vector2(d - c, c - a).length() <= most
	return Vector2(b - a, c - a).length() <= most and Vector2(d - c, d - b).length() <= most


func _quad(p: Vector2) -> int:
	var size: Vector2i = _ground.size
	var i := Vector2i(((p - _ground.origin) / _ground.cell).floor()).clamp(Vector2i.ZERO, size - Vector2i(2, 2))
	return i.y * (size.x - 1) + i.x


func _state_at(p: Vector2) -> int:
	return _state[_quad(p)] if _bounds.has_point(p) else 0


# 가리면 안 되는 선 -----------------------------------------------------------

## 관찰 지점의 눈높이와 게임 카메라에서 표적까지. 카메라의 선은 지형이 막지 않을 때만 센다.
func _add_sight(feet: Vector3, goal: Vector3) -> void:
	_lines.append(["sight", feet + Vector3.UP * 1.6, goal])
	var way := Vector3(goal.x - feet.x, 0.0, goal.z - feet.z).normalized()
	var eye := feet - way * EYES[1].x + Vector3.UP * EYES[1].y
	if _clear(eye, goal):
		_lines.append(["sight", eye, goal])


## docs/contracts.md 4절의 표적. 물건은 지금 자리가 아니라 데이터의 자리다. 든 돌이 옮겨져도 장식의 자리가 바뀌지 않는다.
func _target(map: Node3D, id: String) -> Vector3:
	for row: Dictionary in map.data["props"]:
		if row["id"] == id:
			var pos: Vector3 = map.where(row)
			return (pos if row["pos"] is String else Vector3(pos.x, _ground.height(pos.x, pos.z), pos.z)) + Vector3.UP
	return map.anchor(id) + Vector3.UP


## 앞길을 보는 선을 처음 쓸 때 한 번 긋는다. 모든 길을 양쪽으로 걸으며 카메라에서 앞길의 바닥 0.5 m 위까지다. 지형에 이미 막힌 선은 뺀다.
func _look() -> void:
	if _looked:
		return
	_looked = true
	for track: PackedVector3Array in _tracks:
		_look_along(track)
		track.reverse()
		_look_along(track)
	for n: int in _lines.size():
		var a := Vector2(_lines[n][1].x, _lines[n][1].z)
		var b := Vector2(_lines[n][2].x, _lines[n][2].z)
		_bin(_by_line, Rect2(a, Vector2.ZERO).expand(b).grow(ROOM), n, a, b)


func _look_along(track: PackedVector3Array) -> void:
	var run := PackedFloat32Array([0.0])
	for n: int in range(1, track.size()):
		run.append(run[-1] + Vector2(track[n].x - track[n - 1].x, track[n].z - track[n - 1].z).length())
	for n: int in track.size() - 1:
		var on := track[mini(n + 2, track.size() - 1)] - track[n]
		var way := Vector3(on.x, 0.0, on.z).normalized()
		var eye := track[n] - way * EYES[1].x + Vector3.UP * EYES[1].y
		var k := n
		for far: float in AHEAD:
			while k < track.size() and run[k] < run[n] + far:
				k += 1
			if k == track.size():
				break
			var to := track[k] - track[n]
			if way.dot(Vector3(to.x, 0.0, to.z).normalized()) > 0.5 and _clear(eye, track[k] + Vector3.UP * 0.5):
				_lines.append(["ahead", eye, track[k] + Vector3.UP * 0.5])


func _clear(from: Vector3, to: Vector3) -> bool:
	var count := ceili(Vector2(to.x - from.x, to.z - from.z).length() / 0.75)
	for k: int in range(1, count):
		var p := from.lerp(to, lerpf(0.02, 0.97, float(k) / count))
		if _ground.height(p.x, p.z) > p.y:
			return false
	return true


# 칸 ------------------------------------------------------------------------

static func _tile(p: Vector2) -> Vector2i:
	return Vector2i((p / BIN).floor())


## box에 걸친 칸에 번호를 적는다. a와 b를 주면 그 선에서 ROOM 안에 드는 칸만 적는다.
static func _bin(bins: Dictionary, box: Rect2, n: int, a := Vector2.INF, b := Vector2.INF) -> void:
	var low := _tile(box.position)
	var high := _tile(box.end)
	for iz: int in range(low.y, high.y + 1):
		for ix: int in range(low.x, high.x + 1):
			var mid := Vector2(ix + 0.5, iz + 0.5) * BIN
			if a == Vector2.INF or mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, a, b)) <= ROOM + BIN * 0.71:
				bins.get_or_add(Vector2i(ix, iz), []).append(n)
