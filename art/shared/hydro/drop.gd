extends RefCounted
## 낙수의 그물. 물길의 끝에서 입술까지의 목은 물길의 면에, 입술에서 소까지는 낙수의 면에 놓는다. 두 면은 입술의 점을 그대로 함께 쓴다.
##
## 물은 실제 충돌면에 붙는다. 칸마다 그 안에서 가장 나온 바위를 찾아 네 귀를 모두 그 앞에 두므로 바위가 면을 뚫지 못한다. 턱을 넘은 물은
## 한 번에 벽으로 돌아가지 않고 떨어지며 조금씩 붙는다. 벽이 없는 낙차에서는 같은 일을 지면 위에서 한다.
##
## 폭은 falls().width에서 온다. line의 wet은 손이 안 붙는 바위를 적은 것이라 물의 폭으로 쓰지 않는다.

const Film := preload("res://art/shared/hydro/film.gd")
const Course := preload("res://art/shared/hydro/course.gd")

const CLEAR := 0.045  # 가장 나온 바위에서 띄우는 두께
const BODY := 0.11  # 물줄기의 가운데가 그보다 더 두툼한 몫
const STEP := 0.25  # 떨어지는 쪽 칸의 높이
const LEDGE := 0.3  # 한 칸에서 바위가 이보다 더 드나들면 칸을 셋으로 나눈다
const CLING := 0.32  # 턱을 넘은 물이 1 m 떨어지는 동안 벽 쪽으로 돌아오는 한계
const LEAN := 0.9  # 옆으로 1 m 가는 동안 드나드는 한계
const SPREAD := 1.16  # 붓이 가장자리를 뜯어 낼 몫까지 넓힌 그물의 폭
const BLUR := 0.87  # 목의 가장자리가 붓질로 풀리는 자리의 가로. 그물은 그만큼 물가 밖까지 놓는다
const DIP := 0.9  # 소의 수면 아래로 잠기는 자락. 물에 잠긴 카메라에게도 낙수가 잘려 보이지 않는다
const STEEP := 3.4  # 벽 없는 비탈에서 물이 1 m 나가는 동안 떨어지는 한계
const VOID := -1000.0

## 낙수 앞에서 마주 본 바위. 가로 x는 물길 오른쪽, 깊이는 물이 나가는 쪽이다. 벽의 충돌 삼각형을 그대로 옮겨 적는다.
class Face:
	const DX := 0.2
	const DY := 0.0833333

	var at: Vector3
	var side: Vector3
	var out: Vector3
	var left: float
	var top: float
	var nx: int
	var ny: int
	var front := PackedFloat32Array()  # 격자점에서 가장 바깥에 있는 면의 깊이
	var peak := PackedFloat32Array()  # 칸 안에서 가장 나온 깊이

	func setup(half: float, high: float, low: float) -> void:
		left = -half
		top = high
		nx = ceili(half * 2.0 / DX) + 1
		ny = ceili((high - low) / DY) + 1
		front.resize(nx * ny)
		front.fill(VOID)
		peak.resize(nx * ny)
		peak.fill(VOID)

	func read(soup: PackedVector3Array) -> void:
		var wide := (nx - 1) * DX
		var tall := (ny - 1) * DY
		for i: int in range(0, soup.size(), 3):
			var a := _seen(soup[i])
			var b := _seen(soup[i + 1])
			var c := _seen(soup[i + 2])
			var low := a.min(b).min(c)
			var high := a.max(b).max(c)
			if high.x < 0.0 or low.x > wide or high.y < 0.0 or low.y > tall:
				continue
			_edge(a, b)
			_edge(b, c)
			_edge(c, a)
			var area := (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
			if absf(area) < 1e-5:
				continue
			var gx := ((b.z - a.z) * (c.y - a.y) - (c.z - a.z) * (b.y - a.y)) / area
			var gy := ((c.z - a.z) * (b.x - a.x) - (b.z - a.z) * (c.x - a.x)) / area
			for iy: int in range(maxi(ceili(low.y / DY), 0), mini(floori(high.y / DY), ny - 1) + 1):
				var y := iy * DY
				var from := INF
				var to := -INF
				for line: Array in [[a, b], [b, c], [c, a]]:
					var p: Vector3 = line[0]
					var q: Vector3 = line[1]
					if (p.y <= y) != (q.y <= y):
						var x := p.x + (q.x - p.x) * (y - p.y) / (q.y - p.y)
						from = minf(from, x)
						to = maxf(to, x)
				if to < from:
					continue
				for ix: int in range(maxi(ceili(from / DX - 0.001), 0), mini(floori(to / DX + 0.001), nx - 1) + 1):
					var z := a.z + gx * (ix * DX - a.x) + gy * (y - a.y)
					var k := iy * nx + ix
					if z > front[k]:
						front[k] = z
		for iy: int in ny - 1:
			for ix: int in nx - 1:
				var k := iy * nx + ix
				peak[k] = maxf(peak[k], maxf(maxf(front[k], front[k + 1]), maxf(front[k + nx], front[k + nx + 1])))

	func _seen(p: Vector3) -> Vector3:
		p -= at
		return Vector3(p.dot(side) - left, top - at.y - p.y, p.dot(out))

	func _edge(a: Vector3, b: Vector3) -> void:
		var count := ceili(maxf(absf(a.x - b.x) / DX, absf(a.y - b.y) / DY) * 1.5) + 1
		for n: int in count + 1:
			var p := a.lerp(b, float(n) / count)
			var ix := floori(p.x / DX)
			var iy := floori(p.y / DY)
			if ix >= 0 and iy >= 0 and ix < nx - 1 and iy < ny - 1:
				var k := iy * nx + ix
				if p.z > peak[k]:
					peak[k] = p.z

	## (x, y)에 가장 가까운 격자점의 깊이. 바위가 없으면 VOID다.
	func depth(x: float, y: float) -> float:
		return front[clampi(roundi((top - y) / DY), 0, ny - 1) * nx + clampi(roundi((x - left) / DX), 0, nx - 1)]

	## 네모 안에서 가장 나온 깊이.
	func highest(x0: float, x1: float, high: float, low: float) -> float:
		var out_ := VOID
		var from := clampi(floori((x0 - left) / DX), 0, nx - 2)
		var to := clampi(floori((x1 - left) / DX), 0, nx - 2)
		for iy: int in range(clampi(floori((top - high) / DY + 0.01), 0, ny - 2), clampi(floori((top - low) / DY - 0.01), 0, ny - 2) + 1):
			for ix: int in range(from, to + 1):
				out_ = maxf(out_, peak[iy * nx + ix])
		return out_

## 낙수의 그물 한 줄. 점은 왼쪽에서 오른쪽으로 놓는다.
class Row:
	var at := PackedVector3Array()
	var half: float  # 그물의 반폭
	var hit := PackedFloat32Array()  # 바위에 부딪혀 흰 몫

var _stage: Node3D
var _water: RefCounted
var _channel: Film
var _sheet: Film


func setup(stage: Node3D, water: RefCounted, channel: Film, sheet: Film) -> void:
	_stage = stage
	_water = water
	_channel = channel
	_sheet = sheet


## 낙차 하나를 놓는다. last_row는 윗물의 띠가 넘겨준 마지막 줄, pool은 낙수를 받는 물의 첫 줄들이다. 물이 소에 닿는 줄의 [foot 가운데,
## side 오른쪽, out 나가는 쪽, half 반폭, spread 앞뒤로 퍼진 반경]을 준다.
func hang(fall: Dictionary, last_row: Course.Row, pool: Array[Course.Row]) -> Dictionary:
	var above: Dictionary = _water.sections(fall["from"])[-1]
	var below: Dictionary = _water.sections(fall["to"])[0]
	var bands := maxi(12, ceili(fall["width"] * 2.5))  # 입술의 칸. tools/woodland/audit/nine.gd가 이 수로 접점을 센다
	var rows := _over_ground(fall, above, below, pool, bands * 2) if fall["wall"] == "" else _down_wall(fall, above, below, bands * 2)
	# 낙수는 입술의 칸을 둘로 나눠 쓴다. 나눈 점이 이웃한 두 점을 이은 곧은 변 위에 있어야 틈이 없다.
	var lip := rows[0].at
	var crest := PackedVector3Array()
	for j: int in range(0, lip.size(), 2):
		crest.append(lip[j])
	for j: int in range(1, lip.size(), 2):
		lip[j] = (lip[j - 1] + lip[j + 1]) * 0.5
	rows[0].at = lip
	_neck(last_row, crest, fall["wall"] != "")
	var flight := sqrt(2.0 * fall["drop"] / 9.81)
	for n: int in rows.size():
		var row := rows[n]
		var last := row.at.size() - 1
		for j: int in last + 1:
			var u := j * 2.0 / last - 1.0
			var p := row.at[j]
			_sheet.point(p, Vector2(u, sqrt(clampf((above["surface"] - p.y) / fall["drop"], 0.0, 1.0))), Vector2(row.half, flight),
				Vector4(u * row.half, row.hit[j], maxf(crest[bands >> 1].y - p.y, 0.0), p.distance_to(lip[j])))
		if n > 0:
			_sheet.row(last)
	var end := rows[-1]
	for j: int in end.at.size():
		var u := j * 2.0 / (end.at.size() - 1) - 1.0
		_sheet.point(end.at[j] - Vector3(0.0, DIP, 0.0), Vector2(u, 1.12), Vector2(end.half, flight),
			Vector4(u * end.half, end.hit[j], crest[bands >> 1].y - end.at[j].y + DIP, end.at[j].distance_to(lip[j]) + DIP))
	_sheet.row(end.at.size() - 1)
	return _landing(rows, bands, below)


## 측량한 발치와 달리 그물은 튀어나온 바위와 지면 위로 돌아 나온다.
## 주 물줄기의 각 가닥이 소의 수위를 통과하는 곳을 모아 그 폭과 깊이에 포말을 놓는다. 물이 찬 폭은 줄마다, 좌우마다 다르다. 가장자리의
## 가닥은 가운데보다 몇 줄 뒤에서 옆으로 더 나가 닿으므로, 가로도 한 줄의 폭이 아니라 닿은 자리에서 잰다.
static func _landing(rows: Array[Row], bands: int, below: Dictionary) -> Dictionary:
	var level: float = below["surface"]
	var land := rows[-1]
	for row: Row in rows:
		if row.at[bands].y <= level:
			land = row
			break
	var across := _flat(land.at[0]).direction_to(_flat(land.at[-1]))
	var side := Vector3(across.x, 0.0, across.y)
	var out := side.cross(Vector3.UP)
	if out.dot(below["dir"]) < 0.0:
		out = -out
	var foot := (land.at[0] + land.at[-1]) * 0.5
	foot.y = level
	var low := Vector2(INF, INF)  # 닿은 자리들의 가로(side)와 앞뒤(out)
	var high := -low
	var extent := floori(bands / SPREAD)
	for j in range(bands - extent, bands + extent + 1):
		for n in range(1, rows.size()):
			var a := rows[n - 1].at[j]
			var b := rows[n].at[j]
			if a.y > level and b.y <= level:
				var hit := a.lerp(b, (a.y - level) / (a.y - b.y)) - foot
				var reach := Vector2(hit.dot(side), hit.dot(out))
				low = low.min(reach)
				high = high.max(reach)
				break
	var half := land.half / SPREAD
	var spread := 0.0
	if high.x > low.x:
		foot += side * ((low.x + high.x) * 0.5) + out * ((low.y + high.y) * 0.5)
		half = (high.x - low.x) * 0.5 * bands / (SPREAD * extent)  # 잰 가닥의 끝에서 붓이 뜯기 시작하는 자리까지
		spread = (high.y - low.y) * 0.5
	return {"foot": foot, "side": side, "out": out, "half": half, "spread": spread}


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## 폭과 가운데가 떨어지며 천천히 바뀌는 몫. -1에서 1까지.
static func _sway(at: float, salt: float) -> float:
	return 0.55 * sin(at * 0.31 + salt) + 0.3 * sin(at * 0.73 + salt * 2.3) + 0.15 * sin(at * 1.9 + salt * 4.1)


# 벽을 타는 낙수 ---------------------------------------------------------------

func _down_wall(fall: Dictionary, above: Dictionary, below: Dictionary, columns: int) -> Array[Row]:
	var face := _face(fall, above, below)
	var wide: float = fall["width"]
	var low: float = fall["foot"].y
	var lip := _brow(face, wide, above["surface"])
	var salt := float(hash(fall["id"]) % 628) * 0.01
	var levels := _levels(face, wide, lip, low - 0.05)
	var halves := PackedFloat32Array()
	var mids := PackedFloat32Array()
	var drift := 0.0
	for n: int in levels.size():
		var fell := lip - levels[n]
		var part := fell / (lip - low)
		var half := 0.5 * wide * (1.0 - 0.14 * smoothstep(0.0, 1.4, fell) + 0.36 * smoothstep(0.12, 1.0, part) + 0.10 * _sway(fell, salt) * smoothstep(0.5, 4.0, fell))
		half = lerpf(half, minf(half, 0.55 * below["width"]), smoothstep(0.75, 1.0, part))
		if n > 0:  # 물은 바위의 골로 모인다
			var pull := clampf((_mean(face, drift - 0.5, half, levels[n]) - _mean(face, drift + 0.5, half, levels[n])) * 0.5, -0.3, 0.3)
			drift = clampf(drift + (pull - drift * 0.1) * (levels[n - 1] - levels[n]), -0.15 * wide, 0.15 * wide)
		halves.append(half * SPREAD)
		mids.append(drift * (1.0 - smoothstep(0.8, 1.0, part)))
	var out := _drape(face, levels, halves, mids, columns, (fall["foot"] - face.at).dot(face.out), low)
	return out


func _face(fall: Dictionary, above: Dictionary, below: Dictionary) -> Face:
	var face := Face.new()
	var line: Array = []
	for row: Dictionary in _stage.data["walls"]:
		if row["id"] == fall["wall"]:
			line = row["line"]
	var u := 0.0
	for n: int in line.size() - 1:
		var a := Vector2(line[n][0], line[n][1])
		var b := Vector2(line[n + 1][0], line[n + 1][1])
		if u + a.distance_to(b) >= fall["axis"] or n == line.size() - 2:
			var way := a.direction_to(b)
			var on: Vector2 = a + way * (fall["axis"] - u)
			face.at = Vector3(on.x, 0.0, on.y)
			face.side = Vector3(way.x, 0.0, way.y)
			break
		u += a.distance_to(b)
	if face.side.dot(above["right"] - above["left"]) < 0.0:
		face.side = -face.side
	face.out = face.side.cross(Vector3.UP)
	if face.out.dot(below["center"] - above["center"]) < 0.0:
		face.out = -face.out
	face.setup(fall["width"] * 0.95 + 1.6, above["surface"] + 0.4, fall["foot"].y - 0.6)
	for holder: Node in _stage.piece(fall["wall"]).find_children("*", "CollisionShape3D", true, false):
		var shape := (holder as CollisionShape3D).shape as ConcavePolygonShape3D
		if shape != null:
			face.read((holder as CollisionShape3D).global_transform * shape.get_faces())
	return face


static func _mean(face: Face, x: float, half: float, y: float) -> float:
	var sum := 0.0
	for k: float in [-0.7, -0.35, 0.0, 0.35, 0.7]:
		sum += maxf(face.depth(x + k * half, y), -2.0)
	return sum * 0.2


## 벼랑 끝의 둥근 머리에서 바위가 45도보다 가팔라지는 높이. 가운데 줄들의 중간값이다.
func _brow(face: Face, wide: float, up: float) -> float:
	var found: Array[float] = []
	var x := -0.42 * wide
	while x <= 0.42 * wide:
		var y := up - 0.1
		while y > up - 3.0:
			var here := face.depth(x, y)
			if here > VOID and face.depth(x, y - 0.25) - here < 0.25 and face.depth(x, y - 1.0) - here < 0.9:
				break
			y -= Face.DY
		found.append(y)
		x += Face.DX
	found.sort()
	return found[found.size() >> 1] - 0.05


## 줄의 높이. 바위가 갑자기 드나드는 데는 촘촘히 자른다.
func _levels(face: Face, wide: float, lip: float, low: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([lip])
	var y := lip
	while y > low + STEP * 1.2:
		var jump := 0.0
		for k: float in [-0.45, -0.3, -0.15, 0.0, 0.15, 0.3, 0.45]:
			var a := face.depth(k * wide, y)
			var b := face.depth(k * wide, y - STEP)
			if a > VOID and b > VOID:
				jump = maxf(jump, absf(a - b))
		if jump > LEDGE:
			out.append(y - STEP / 3.0)
			out.append(y - STEP * 2.0 / 3.0)
		y -= STEP
		out.append(y)
	out.append(low)
	return out


func _drape(face: Face, levels: PackedFloat32Array, halves: PackedFloat32Array, mids: PackedFloat32Array, columns: int, land: float, low: float) -> Array[Row]:
	var count := columns + 1
	var last := levels.size() - 1
	var need := PackedFloat32Array()
	need.resize(levels.size() * count)
	need.fill(VOID)
	for n: int in last:
		for j: int in columns:
			var u := j * 2.0 / columns - 1.0
			var v := (j + 1) * 2.0 / columns - 1.0
			var rock := face.highest(minf(mids[n] + u * halves[n], mids[n + 1] + u * halves[n + 1]), maxf(mids[n] + v * halves[n], mids[n + 1] + v * halves[n + 1]),
				levels[n], levels[n + 1])
			for k: int in [n * count + j, n * count + j + 1, (n + 1) * count + j, (n + 1) * count + j + 1]:
				need[k] = maxf(need[k], rock)
	var out: Array[Row] = []
	var before := PackedFloat32Array()
	var foam := PackedFloat32Array()
	foam.resize(count)
	for n: int in last + 1:
		var dy := levels[n - 1] - levels[n] if n > 0 else 0.0
		var step := halves[n] * 2.0 / columns
		var at := PackedFloat32Array()
		for j: int in count:
			var u := j * 2.0 / columns - 1.0
			var rock := need[n * count + j]
			if rock == VOID:
				rock = before[j] if n > 0 else 0.0
			var d := rock + CLEAR
			if n > 0:
				d = maxf(d, before[j] - CLING * dy)
			d = maxf(d, land - 0.42 * (levels[n] - low) - absf(u) * 0.3)
			at.append(d)
		for j: int in range(2, columns - 1):  # 가장자리 두 줄은 바위에 붙여 둔다
			at[j] = maxf(at[j], at[j - 1] - LEAN * step)
		for j: int in range(columns - 2, 1, -1):
			at[j] = maxf(at[j], at[j + 1] - LEAN * step)
		var row := Row.new()
		row.half = halves[n]
		var thick := BODY * smoothstep(0.0, 1.2, levels[0] - levels[n])
		for j: int in count:
			var u := j * 2.0 / columns - 1.0
			var push := (at[j] - before[j]) / dy if n > 0 else 0.0
			foam[j] = maxf(foam[j] * exp(-dy / 1.5), smoothstep(0.35, 1.3, push))
			var x := mids[n] + u * halves[n]
			var d := at[j] + thick * (1.0 - u * u)
			row.at.append(face.at + face.side * x + face.out * d + Vector3.UP * levels[n])
			row.hit.append(foam[j])
		out.append(row)
		before = at
	return out


# 벽이 없는 낙차 ---------------------------------------------------------------

## 두 물길의 끝을 잇는 비탈을 실제 지면을 따라 내려간다. 옆으로 기운 땅에서도 칸마다 제 땅에 붙는다. 양옆의 바위는 물을 가리기만 한다.
## 발치에서는 소의 실제 물가에 폭을 맞추고 소의 첫 줄들까지 들어가 수면 밑에서 끝난다. 그래야 둑에 걸려 비스듬히 잘리지 않는다.
func _over_ground(fall: Dictionary, above: Dictionary, below: Dictionary, pool: Array[Course.Row], columns: int) -> Array[Row]:
	var ground: RefCounted = _stage.ground
	var a := _flat(above["center"])
	var b := pool[0].mid
	var long := a.distance_to(b)
	var pull_a := _flat(above["dir"]).normalized() * long * 0.5
	var pull_b := _flat(below["dir"]).normalized() * long * 0.5
	var fine := ceili(long / 0.05)
	var path := PackedVector2Array()
	var bed := PackedFloat32Array()
	for n: int in fine + 1:
		var t := float(n) / fine
		var p := a * (2.0 * t * t * t - 3.0 * t * t + 1.0) + pull_a * (t * t * t - 2.0 * t * t + t) + b * (3.0 * t * t - 2.0 * t * t * t) + pull_b * (t * t * t - t * t)
		path.append(p)
		bed.append(ground.height(p.x, p.y))
	# 물이 떨어지기 시작하는 자리. 거기까지는 물길이다.
	var lip := fine >> 1
	for n: int in range(0, fine - 10):
		if bed[n] - bed[n + 10] > 0.28 and above["surface"] - bed[n + 10] > 0.35:
			lip = n
			break
	# 줄마다 가운데와 그물의 두 끝.
	var salt := float(hash(fall["id"]) % 628) * 0.01
	var mids := PackedVector2Array()
	var arms: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	var far := INF
	var fell := 0.0
	for n: int in range(lip, fine + 1):
		if n > lip:
			far += Vector2(path[n].distance_to(path[n - 1]), bed[n] - bed[n - 1]).length()
			fell += absf(bed[n] - bed[n - 1])
		if far < 0.2 and n < fine:
			continue
		far = 0.0
		var t := float(n) / fine
		var part := float(n - lip) / (fine - lip)
		var way := (path[mini(n + 6, fine)] - path[maxi(n - 6, 0)]).normalized()
		var half := 0.5 * lerpf(above["width"], below["width"], t) * (1.0 - 0.16 * sin(PI * part) + 0.12 * _sway(fell, salt) * smoothstep(0.0, 1.0, fell)) * SPREAD
		mids.append(path[n])
		for side: int in 2:
			var arm := Vector2(-way.y, way.x) * (half if side == 1 else -half)
			arms[side].append(arm.lerp((pool[0].shore[side] - b) * 1.06, smoothstep(0.35, 1.0, part)))
	for row: Course.Row in pool.slice(1):
		mids.append(row.mid)
		for side: int in 2:
			arms[side].append((row.shore[side] - row.mid) * 1.02)
	# 턱을 넘는 수면은 가로로 판판하고 윗물의 깊이가 3분의 2쯤 남는다. 땅의 굴곡을 따라 씌우면 양옆의 둔덕이 흰 혹으로 솟는다.
	var brink: float = bed[lip] + 0.62 * maxf(above["surface"] - bed[lip], 0.0)
	var out: Array[Row] = []
	var count := columns + 1
	var foam := PackedFloat32Array()
	foam.resize(count)
	var steep := PackedFloat32Array()
	steep.resize(count)
	for n: int in mids.size():
		# 소의 물은 발치를 벗어나며 바로 낮아진다. 그물의 끝은 그 자리의 수면보다 늘 밑에 있어야 한다.
		var sunk := maxi(n - (mids.size() - pool.size()), 0)
		var under: float = minf(below["surface"], pool[sunk].up) - 0.06 - 0.05 * sunk
		# 물은 낮은 데로 모인다. 줄마다 수면보다 높은 땅을 빼고 물이 찬 폭만 쓴다.
		var up := brink
		if n > 0:
			var core := out[-1].at[columns >> 1]
			up = maxf(ground.height(mids[n].x, mids[n].y) + CLEAR + 0.05, core.y - STEEP * _flat(core).distance_to(mids[n]))
			up = maxf(up, under)
		for side: int in 2:
			var arm := arms[side][n]
			var full := arm.length()
			var reach := minf(1.1 * _wet(mids[n], arm, up + (0.0 if n == 0 else 0.08)), full)
			if n > 0:  # 폭은 물이 흐르는 만큼만 천천히 바뀐다
				reach = minf(maxf(reach, arms[side][n - 1].length() * 0.86), full)
			arms[side][n] = arm * (maxf(reach, 0.3 * full) / full)
		var row := Row.new()
		row.half = arms[0][n].distance_to(arms[1][n]) * 0.5
		var step := row.half * 2.0 / columns
		var ys := PackedFloat32Array()
		var land := PackedFloat32Array()
		var spots := PackedVector2Array()
		for j: int in count:
			var u := j * 2.0 / columns - 1.0
			var p := mids[n] + arms[0 if u < 0.0 else 1][n] * absf(u)
			var y: float = ground.height(p.x, p.y)
			spots.append(p)
			land.append(y)
			y += CLEAR + 0.05 * (1.0 - u * u)
			if n == 0:
				y = maxf(y, brink)
			else:  # 턱을 넘은 물은 곧장 꺾이지 않고 앞으로 나가며 떨어진다
				var was := out[-1].at[j]
				y = maxf(y, was.y - STEEP * Vector2(was.x, was.z).distance_to(p))
			ys.append(maxf(y, under))
		for j: int in range(2, columns - 1):
			ys[j] = maxf(ys[j], ys[j - 1] - 1.4 * step)
		for j: int in range(columns - 2, 1, -1):
			ys[j] = maxf(ys[j], ys[j + 1] - 1.4 * step)
		for j: int in [0, columns]:  # 양 끝은 땅에 묻는다
			ys[j] = maxf(land[j] - 0.04, under)
		if n == mids.size() - 1:
			ys.fill(under)
		for j: int in count:
			row.at.append(Vector3(spots[j].x, ys[j], spots[j].y))
			var now := 0.0
			if n > 0:
				var was := out[-1].at[j]
				now = (was.y - ys[j]) / maxf(Vector2(was.x, was.z).distance_to(spots[j]), 0.01)
				foam[j] = maxf(foam[j] * 0.88, smoothstep(0.5, 1.6, steep[j] - now))  # 가파르다가 눕는 데서 부서진다
			steep[j] = lerpf(steep[j], now, 0.5) if n > 1 else now
			row.hit.append(foam[j])
		out.append(row)
	_lift(out, ground, columns)
	# 양옆 비탈의 높이를 물에 옮기면 윗물보다 높은 띠가 턱 너머에서 거꾸로 솟는다.
	# 단면의 양쪽은 물이 찬 높이까지만 그리고 그 위의 기슭은 노출한다.
	for row: Row in out:
		for j: int in count:
			row.at[j].y = minf(row.at[j].y, above["surface"])
	return out


## 가운데에서 arm 쪽으로 나가다 수면보다 높은 땅을 만나는 데까지의 거리.
func _wet(mid: Vector2, arm: Vector2, up: float) -> float:
	var long := arm.length()
	var gone := 0.0
	while gone < long:
		var p := mid + arm * ((gone + 0.05) / long)
		if _stage.ground.height(p.x, p.y) > up:
			break
		gone += 0.05
	return gone


## 칸의 가운데에서 땅이 면을 뚫으면 네 귀를 그만큼 올린다.
func _lift(rows: Array[Row], ground: RefCounted, columns: int) -> void:
	for n: int in range(0, rows.size() - 2):
		for j: int in range(1, columns - 1):
			var mid := (rows[n].at[j] + rows[n + 1].at[j + 1]) * 0.5
			var short: float = ground.height(mid.x, mid.z) + CLEAR * 0.6 - mid.y
			if short <= 0.0:
				continue
			for row: Row in [rows[n], rows[n + 1]]:
				for k: int in [j, j + 1]:
					row.at[k] += Vector3(0.0, short, 0.0)


# 입술로 가는 목 ----------------------------------------------------------------

## 윗물의 띠가 끝난 줄에서 입술까지. 벽 위에는 지면보다 조금 높은 바위 덮개가 있어 지면만 읽으면 물이 그 속에 묻힌다. 실제 윗면을 위에서 재고
## 수면은 하류에서 거슬러 오르며 정한다. 바위가 수면보다 높은 데는 그대로 드러난다. 폭은 실제로 물이 차는 데서 시작해 입술의 폭으로 벌어진다.
func _neck(from: Course.Row, crest: PackedVector3Array, rocky: bool) -> void:
	var bands := crest.size() - 1
	var up := from.up
	var left := from.mid + (from.shore[0] - from.mid) / BLUR
	var right := from.mid + (from.shore[1] - from.mid) / BLUR
	var start := (left + right) * 0.5
	var lip := (_flat(crest[0]) + _flat(crest[bands])) * 0.5
	var long := start.distance_to(lip)
	var way := Vector2((right - left).y, -(right - left).x).normalized()
	if way.dot(lip - start) < 0.0:
		way = -way
	var bend := way * long - (lip - start)  # 물길이 오던 쪽으로 나가다가 입술을 향해 휜다
	var count := maxi(2, ceili(long / 0.3))
	var spots: Array[PackedVector2Array] = []
	var tops: Array[PackedFloat32Array] = []
	for i: int in count + 1:
		var t := float(i) / count
		var line := PackedVector2Array()
		var high := PackedFloat32Array()
		for j: int in bands + 1:
			var p := left.lerp(right, float(j) / bands).lerp(_flat(crest[j]), t) + bend * (t * t * t - 2.0 * t * t + t)
			line.append(p)
			high.append(_top(p, up, rocky))
		spots.append(line)
		tops.append(high)
	var level := PackedFloat32Array()
	level.resize(count + 1)
	level[count] = crest[bands >> 1].y
	var deep := clampf(up - tops[0][bands >> 1], 0.075, 0.6)  # 윗물의 깊이가 입술에서 얇은 막이 된다
	# 벼랑 끝의 바위는 얇은 막으로 덮고, 벽 없는 턱은 넘어가는 물의 깊이를 그대로 둔다.
	var film := 0.09 if rocky else maxf(0.09, crest[bands >> 1].y - tops[count][bands >> 1])
	for i: int in range(count - 1, -1, -1):
		var core: Array[float] = []
		for j: int in range(bands * 3 / 8, bands - bands * 3 / 8 + 1):
			core.append(tops[i][j])
		core.sort()
		level[i] = minf(up, maxf(level[i + 1] + 0.002, core[core.size() >> 1] + lerpf(deep, 0.075, smoothstep(long - 1.7, long - 0.2, long * i / count))))
	level[0] = up
	var ys: Array[PackedFloat32Array] = []
	ys.resize(count + 1)
	for i: int in range(count, -1, -1):
		var t := float(i) / count
		var line := PackedFloat32Array()
		for j: int in bands + 1:
			var u := absf(j * 2.0 / bands - 1.0)
			var y := level[i]
			if i == count:
				y = crest[j].y
			elif i > 0:
				# 벼랑 끝에 가까울수록 바위를 얇게 덮고, 양 가장자리는 바위로 잦아든다.
				y = minf(y, tops[i][j] + lerpf(0.5, film, smoothstep(0.55, 1.0, t)) * (1.0 - 0.8 * smoothstep(0.6, 1.0, u)))
				if u < 0.45 and tops[i][j] < level[i] + 0.05:
					y = maxf(y, tops[i][j] + 0.03)
				y = maxf(y, ys[i + 1][j])
			line.append(y)
		ys[i] = line
	for i: int in range(1, count - 1):
		for j: int in range(bands >> 2, bands - (bands >> 2)):
			var p := (spots[i][j] + spots[i + 1][j + 1]) * 0.5
			var rock := _top(p, up, rocky)
			var short := rock + 0.02 - (ys[i][j] + ys[i + 1][j + 1]) * 0.5
			if short > 0.0 and rock < level[i] + 0.04:
				for k: int in [j, j + 1]:
					ys[i][k] += short
					ys[i + 1][k] += short
	# 첫 줄은 물길의 실제 정점을 쓴다. 양쪽 폭이 달라도 같은 물가에서 붓결이 이어진다.
	var axis := left.direction_to(right)
	for i: int in range(1, count + 1):
		var t := float(i) / count
		var turn := smoothstep(0.0, 1.0, t)
		var half := spots[i][0].distance_to(spots[i][bands]) * 0.5
		for j: int in bands + 1:
			var u := j * 2.0 / bands - 1.0
			if not rocky:
				ys[i][j] = minf(ys[i][j], up)
			var p := crest[j] if i == count else Vector3(spots[i][j].x, ys[i][j], spots[i][j].y)
			var across := (spots[0][j] - from.mid).dot(axis)
			var bank := from.mid.distance_to(from.shore[0 if across < 0.0 else 1])
			var lane := clampf(Course.SHORE * across / maxf(bank, 0.001), -1.0, 1.0)
			var fade := smoothstep(2.0 * BLUR - 1.0, 1.0, absf(u))
			# 벼랑을 넘는 물은 목에서 희게 부서지고, 낮은 턱은 위에서 오던 물빛 그대로 매끈하게 넘어간다.
			# 벼랑 밖 지면까지의 낙차는 수심이 아니다. 입구의 깊이를 받아 낙수의 두께까지 줄인다.
			var column := lerpf(maxf(from.up - tops[0][j], 0.25), BODY, turn)
			var depth := minf(ys[i][j] - tops[i][j], column)
			_channel.point(p, Vector2(lerpf(lane, u, turn), from.run + long * t), Vector2(depth, lerpf(from.speed, 3.0, turn)),
				Vector4(lerpf(bank, half, turn), lerpf(from.white, 1.0 if rocky else from.white, smoothstep(0.25, 1.0, t)), t, fade))
		if i == 1:
			_channel.stitch(from.first, from.first + Course.BANDS, bands)
		else:
			_channel.row(bands)


## 위에서 내려다본 바위나 땅의 높이.
func _top(p: Vector2, up: float, rocky: bool) -> float:
	var land: float = _stage.ground.height(p.x, p.y)
	if not rocky:
		return land
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, up + 2.6, p.y), Vector3(p.x, up - 2.6, p.y), 1)
	var hit := _stage.get_world_3d().direct_space_state.intersect_ray(ray)
	return maxf(land, hit["position"].y) if not hit.is_empty() else land
