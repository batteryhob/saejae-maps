extends RefCounted
## 산불이 지나간 뒤에도 꺼지지 않은 잔불. burn.gd가 세운 탄 나무, 밑동, 통나무와 그을린 바닥 몇 자리에 남아 은근히 단다.
## 숯불의 지도 한 장을 땅(hills.gdshader)과 탄 나무(snag.gdshader)가 함께 읽으므로 둘의 불이 어긋나지 않는다. 빛은 그 면의 색으로만
## 들고, 떠오르는 것은 없다. 비탈의 주홍은 여기 것이 아니라 농묵의 획에 실린 안료다(cinnabar.gdshaderinc).
## 길 한복판, 전투터, 물건과 단서 곁, 산 나무 곁에는 두지 않는다.
## 그림이다. 충돌, 판정, 광원을 만들지 않는다. 움직임은 셰이더의 시간뿐이라 걷는 동안 GDScript가 하는 일이 없고, 맵을 다시 열어도 같다.

const Grid := preload("res://art/shared/stream_grid.gd")
const CELL := 0.75 # 숯불 지도의 한 칸(m)
# 불길의 아래 끝과 위 끝에서 남은 불의 세기. 불은 L에서 넘어와 K의 위에서부터 내려왔다
const HEAT := {"k": Vector2(0.62, 0.90), "l": Vector2(0.86, 1.0)}
const WOOD := {"k": 0.46, "l": 0.66} # 탄 나무와 잔해 가운데 아직 불을 문 몫
const BEDS := {"k": 0.50, "l": 0.56} # 길에서 보이는 그을린 바닥 한 칸(PLOT m)에 숯불이 남은 몫
const PLOT := 11.0
const LANE := Vector2(3.0, 0.60) # 길 가운데에서 늘 비우는 폭. x는 적어도(m), y는 걷는 폭에 대한 몫
const RIM := 4.5 # 마당의 테두리에서 불이 들어오는 폭(m). 전투터의 원은 grove의 mask.b가 따로 비운다
const SIDE := 24.0 # 바닥의 숯불을 두는, 비운 폭에서 가장 먼 거리(m)
const STEEP := 0.88 # 바닥의 숯불이 앉을 수 있는 가장 가파른 땅(m/m). 이보다 서면 흙이 아니라 바위로 칠해진다
const ALIVE := 9.0 # 산 나무의 밑동에서 비우는 거리(m). 수관 밑에서 타면 산 나무에 불이 붙은 것으로 보인다
const SHY := 9.0 # 물건, 문, 단서에서 비우는 거리(m)
const LOT := 32.0 # 비울 길을 찾는 칸(m)

var texture: ImageTexture
var spots := [] # 잔불 자리 {kind, at, size, heat, along}. 검사 도구도 읽는다

var _map: String
var _frame: Rect2
var _size: Vector2i
var _field := PackedByteArray()
var _burn # 불을 붙이는 동안만 붙든다. 오래 붙들면 burn과 서로 물려 맵을 떠나도 풀리지 않는다
var _host
var _aisles := {} # 칸 → [비울 길의 토막이나 마당]
var _things: Array[Vector2] = []


func _init(map: String, frame: Rect2) -> void:
	_map = map
	_frame = frame
	_size = Vector2i((frame.size / CELL).ceil())
	_field.resize(_size.x * _size.y)
	texture = ImageTexture.create_from_image(_sheet())


func _sheet() -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_R8, _field)


## 탄 나무와 잔해가 다 선 다음 한 번. 불을 붙일 자리를 골라 지도를 칠한다.
func kindle(burn, host) -> void:
	_burn = burn
	_host = host
	_measure()
	_wood()
	_floor()
	for spot: Dictionary in spots:
		_paint(spot)
	texture.update(_sheet())
	_burn = null
	_host = null
	_aisles.clear()
	_things.clear()
	_field.clear()


# ---- 비울 자리 -------------------------------------------------------------------

func _measure() -> void:
	for row: Dictionary in _host.stage.data.floors:
		if row.has("poly"):
			var yard := PackedVector2Array()
			for p: Array in row.poly:
				yard.append(Vector2(p[0], p[1]))
			var low := yard[0]
			var high := yard[0]
			for p in yard:
				low = low.min(p)
				high = high.max(p)
			_file(low, high, [yard])
			continue
		for i in range(1, row.pts.size()):
			var a: Array = row.pts[i - 1]
			var b: Array = row.pts[i]
			var from := Vector2(a[0], a[2])
			var to := Vector2(b[0], b[2])
			_file(from.min(to), from.max(to), [from, to, maxf(LANE.x, LANE.y * maxf(a[3], a[4])), maxf(LANE.x, LANE.y * maxf(b[3], b[4]))])
	for link: Dictionary in _host.stage.data.links:
		var from := Vector2(link.from.x, link.from.z)
		var to := Vector2(link.to.x, link.to.z)
		_file(from.min(to), from.max(to), [from, to, 0.5 * link.w + 1.0, 0.5 * link.w + 1.0])
	for row: Dictionary in _host.stage.data.props:
		var at: Vector3 = _host.stage.where(row)
		_things.append(Vector2(at.x, at.z))


func _file(low: Vector2, high: Vector2, row: Array) -> void:
	var from := Vector2i(((low - Vector2.ONE * SIDE) / LOT).floor())
	var to := Vector2i(((high + Vector2.ONE * SIDE) / LOT).floor())
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			_aisles.get_or_add(Vector2i(x, z), []).append(row)


## 늘 비우는 폭의 가장자리에서 잰 거리(m). 그 안이면 음수이고, SIDE보다 멀면 어림값이다. 마당은 테두리에서 RIM까지만 불이 든다.
func aisle(p: Vector2) -> float:
	var out := 99.0
	for row: Array in _aisles.get(Vector2i((p / LOT).floor()), []):
		if row.size() == 1:
			var yard: PackedVector2Array = row[0]
			var gap := INF
			for i in yard.size():
				gap = minf(gap, p.distance_to(Geometry2D.get_closest_point_to_segment(p, yard[i - 1], yard[i])))
			out = minf(out, RIM + (-gap if Geometry2D.is_point_in_polygon(p, yard) else gap))
		else:
			var from: Vector2 = row[0]
			var to: Vector2 = row[1]
			var on := Geometry2D.get_closest_point_to_segment(p, from, to)
			var half := lerpf(row[2], row[3], from.distance_to(on) / maxf(from.distance_to(to), 0.001))
			out = minf(out, p.distance_to(on) - half)
	return out


## 이 자리의 room 둘레에 불을 두어도 되는가.
func _free(p: Vector2, room: float) -> bool:
	if not _frame.grow(-4.0).has_point(p) or _burn.at(p) < 0.62 or _host._reserve_cell(p).b > 0.0 or aisle(p) < room:
		return false
	if _things.any(func(thing: Vector2) -> bool: return thing.distance_squared_to(p) < SHY * SHY):
		return false
	if _host.given.any(func(spot: Vector2) -> bool: return spot.distance_squared_to(p) < ALIVE * ALIVE):
		return false
	var cell := Vector2i((p / Grid.SIZE).floor())
	for z in range(-1, 2):
		for x in range(-1, 2):
			for group: Array in _host.tree_rows.get(cell + Vector2i(x, z), {}).values():
				for tree: Transform3D in group:
					if Vector2(tree.origin.x, tree.origin.z).distance_squared_to(p) < ALIVE * ALIVE:
						return false
	return true


func _near(p: Vector2, room: float) -> bool:
	return spots.any(func(spot: Dictionary) -> bool: return Vector2(spot.at.x, spot.at.z).distance_squared_to(p) < room * room)


# ---- 불이 남은 자리 ----------------------------------------------------------------

## 불길의 어디쯤인가. K의 아래 끝에서 0, 재 너머 L에 닿으면 1이다.
func _rise(y: float) -> float:
	return 1.0 if _burn.zone else smoothstep(_burn.blaze.x, _burn.blaze.y, y)


func _warmth(p: Vector3, salt: int) -> float:
	var span: Vector2 = HEAT[_map]
	return lerpf(span.x, span.y, _rise(p.y)) * lerpf(0.82, 1.0, _burn._luck(Vector2(p.x, p.z), salt))


## 불은 몇 자리씩 모여 남고 그 사이는 식은 재다. 0.25..1.7
func _herd(p: Vector2) -> float:
	return clampf(0.95 + 0.8 * sin(0.061 * p.x + 0.047 * p.y + 0.8) + 0.6 * sin(0.083 * p.y - 0.052 * p.x + 2.6), 0.25, 1.7)


func _wood() -> void:
	for cell: Vector2i in _burn.snags:
		for key: String in _burn.snags[cell]:
			for tree: Transform3D in _burn.snags[cell][key]:
				var foot := Vector2(tree.origin.x, tree.origin.z)
				if _burn._luck(foot, 41) > WOOD[_map] * _herd(foot) or not _free(foot, 0.6):
					continue
				_light("snag", Vector3(foot.x, _host.ground.height(foot.x, foot.y), foot.y), 0.85, 42)
	for block: Vector2i in _burn.broken:
		for key: String in _burn.broken[block]:
			var kind := key.get_slice("_", 0)
			var own := int(key.get_slice("_", 1))
			for pose: Transform3D in _burn.broken[block][key]:
				var foot := Vector2(pose.origin.x, pose.origin.z)
				if kind != "log" and _burn._luck(foot, 41) > 1.25 * WOOD[_map] * _herd(foot) or not _free(foot, 0.6):
					continue
				_light(kind, Vector3(foot.x, _host.ground.height(foot.x, foot.y), foot.y), 0.80 if kind == "log" else 0.85, 42)
				if kind == "log":
					spots[-1].along = Vector2(pose.basis.x.x, pose.basis.x.z) * 0.40 * _burn.LOGS[own]


## 나무가 없는 그을린 바닥. 길섶부터 눈에 드는 데까지, 칸마다 길에 가까운 쪽을 먼저 찾는다. K에서 처음 만나는 탄 자리와 L의 어귀에는 꼭 남긴다.
func _floor() -> void:
	for z in int(_frame.size.y / PLOT):
		for x in int(_frame.size.x / PLOT):
			var root: Vector2 = _frame.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * PLOT
			if _burn._luck(root, 51) > (0.95 if _burn._sparked(root) else BEDS[_map] * _herd(root)):
				continue
			var best := Vector2.INF
			var least := SIDE
			var wide := lerpf(0.9, 1.9, pow(_burn._luck(root, 52), 1.5))
			for n in 12:
				var p: Vector2 = root + PLOT * 0.48 * _burn._toss(root, 53, n)
				var gap := aisle(p)
				if gap >= least or gap < 0.8 * wide or _burn.at(p) < 0.74 or _host._slope(p).length() > STEEP:
					continue
				if not _free(p, 0.8 * wide) or not _burn._clear(p, p, 0.6 * wide) or _near(p, 5.0) or _burn._brink(p):
					continue
				least = gap
				best = p
			if best == Vector2.INF:
				continue
			_light("floor", Vector3(best.x, _host.ground.height(best.x, best.y), best.y), wide, 54)


func _light(kind: String, at: Vector3, size: float, salt: int) -> void:
	spots.append({"kind": kind, "at": at, "size": size, "heat": _warmth(at, salt), "along": Vector2.ZERO})


## 지도에 한 자리를 찍는다. 가운데는 제 세기이고 둘레로 잦아든다. 통나무는 몸을 따라 길다.
func _paint(spot: Dictionary) -> void:
	var middle := (Vector2(spot.at.x, spot.at.z) - _frame.position) / CELL
	var along: Vector2 = spot.along / CELL
	var reach: float = 1.7 * spot.size / CELL
	var low := Vector2i((middle - along.abs() - Vector2.ONE * reach).floor()).max(Vector2i.ZERO)
	var high := Vector2i((middle + along.abs() + Vector2.ONE * reach).ceil()).min(_size - Vector2i.ONE)
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var p := Vector2(x + 0.5, z + 0.5)
			var off := p.distance_to(Geometry2D.get_closest_point_to_segment(p, middle - along, middle + along)) / reach
			var k := z * _size.x + x
			_field[k] = maxi(_field[k], int(255.0 * spot.heat * (1.0 - smoothstep(0.16, 1.0, off))))
