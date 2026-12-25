extends RefCounted
## 등반벽 하나의 충돌면. 입력은 docs/contracts.md 4절 `walls`의 한 행이다.
##
## 모양은 벽 좌표 (u, y, depth)에서 짓고 _world()로만 맵 좌표에 옮긴다. u는 line을 따라간
## 길이, y는 절대 고도, depth는 line에서 바깥으로 나온 거리다. u가 0보다 작거나 벽 길이보다
## 큰 곳은 바위 쪽으로 꺾어 양 끝을 막은 옆면이다.
##
## 이어진 암벽 한 장에 돌출부마다 껍데기 하나를 겹친다. 껍데기의 열린 가장자리는 모두 암벽 속에
## 묻히므로 바깥에서 쏜 레이는 언제나 더 앞에 있는 면에 닿는다. 보이기 위한 면은 따로 만들지 않는다.

const RETURN := 9.0  # 양 끝을 바위 쪽으로 꺾는 길이
const CAP: Array[float] = [2.6, 5.3, 8.0, RETURN]  # 선 뒤로 꼭대기 덮개의 줄을 두는 거리. 옆면도 같은 자리에서 나눈다
const CAP_DROP := 0.4  # 덮개의 마지막 줄을 지면 아래로 내리는 깊이
const FOOTING := 2.0  # 발치 아래로 묻는 깊이
const BLOCK := 2.3  # 암벽 면 하나의 너비와 높이. 사람 키보다 조금 크다
const CRACK := 0.35  # 세로 절리의 반폭
const BEVEL := 0.7  # 옆면으로 꺾는 모서리를 양쪽에서 깎는 폭. 모서리는 선에서 0.5 m 안쪽에 남는다
const BURY := 0.7  # 돌출부의 가장자리를 벽 속에 묻는 깊이. 잔 요철과 닳은 능각보다 깊어야 틈이 없다
const OVERHANG := 0.56  # 밑면이 1 m 오르는 동안 내미는 거리의 한계. 수직에서 29°다
const LAYERS := 6  # 돌출부의 세로줄 하나에 놓는 점의 수. 순서는 _sculpt에 적었다
const BODY := 0.35  # 플레이어 캡슐의 반지름
const BIN := 3.0  # point()가 삼각형을 찾는 칸의 크기

# 암벽을 위에서 아래까지 가르는 세로선 하나.
class Column:
	var u: float
	var pillar: int  # 번호가 같은 선은 한 덩어리 바위다
	var belly: float  # 덩어리 가운데가 앞으로 부푼 거리
	var sway: float  # 줄마다 좌우로 흔들리는 폭
	var crack: int  # 번호가 같은 두 선은 함께 흔들린다

	func _init(at: float, block: int, swell := 0.0, loose := 0.0, seam := 0) -> void:
		u = at
		pillar = block
		belly = swell
		sway = loose
		crack = seam

# 능각이나 홈. 위아래 끝은 벽으로 스며들어 턱을 남기지 않는다.
class Rib:
	const NOTCH := 4.6  # 등이 닳은 깊이를 정하는 간격

	var u: float
	var y0: float
	var y1: float
	var half: float
	var side: float  # 능각은 1, 홈은 -1
	var below: float  # 아래 끝에서 깊이 1 m를 얻는 데 드는 높이
	var above: float  # 위 끝에서 깊이 1 m를 얻는 데 드는 높이
	var peak: float  # 가장 깊은 거리
	var knee: Vector2  # 등과 가장자리의 한가운데에 남는 비율. x는 왼쪽, y는 오른쪽
	var wear := PackedFloat64Array()  # NOTCH마다 등이 닳은 깊이. 0.7 m 이하

	func _init(row: Dictionary) -> void:
		u = row["u"]
		y0 = row["y0"]
		y1 = row["y1"]
		half = row["half"]
		var out: float = row["out"]
		side = signf(out)
		# 위로 가며 내미는 끝을 더 길게 푼다. 잔 요철을 더해도 수직에서 30°를 넘지 않는다.
		below = 3.2 if out > 0.0 else 2.0
		above = 2.0 if out > 0.0 else 3.2
		# 짧은 능각은 이 기울기를 지키려고 깊이를 줄인다.
		peak = minf(absf(out), (y1 - y0) / (below + above))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(row["id"])
		knee = Vector2(rng.randf_range(0.36, 0.64), rng.randf_range(0.36, 0.64))
		for i in ceili((y1 - y0) / NOTCH) + 2:
			wear.append(rng.randf() * minf(0.3 * peak, 0.7))

	func depth(at_u: float, y: float) -> float:
		var across := (at_u - u) / half
		if absf(across) >= 1.0 or y <= y0 or y >= y1:
			return 0.0
		var middle := knee.x if across < 0.0 else knee.y
		across = absf(across) * 2.0
		var share := lerpf(1.0, middle, across) if across < 1.0 else lerpf(middle, 0.0, across - 1.0)
		# 양 끝의 경사와 닳은 등 가운데 얕은 쪽을 고른다. 두 기울기가 겹쳐 가팔라지는 곳이 없다.
		var i := floori((y - y0) / NOTCH)
		var crest := peak - lerpf(wear[i], wear[i + 1], (y - y0) / NOTCH - i)
		return side * share * minf(crest, minf((y - y0) / below, (y1 - y) / above))

# 벽에서 자란 고깔(cone)이나 부채(fan). 값의 뜻은 relief 행과 같다.
class Perch:
	var id: String
	var fan: bool
	var u: float
	var y: float
	var out: float
	var half: float
	var root: float
	var reach: float  # 벽면에서 잰 반폭. half에서 벽까지 얇아지는 옆자락을 더했다
	var pitch: float  # 윗면이 벽 쪽으로 1 m 가는 동안 오르는 높이. 17~21°
	var seat := 0.0  # 능각 위에 앉은 돌출부는 능각이 나온 만큼 더 나온다

	func _init(row: Dictionary) -> void:
		id = row["id"]
		fan = row["kind"] == "fan"
		u = row["u"]
		y = row["y"]
		out = row["out"]
		half = row["half"]
		root = row["root"]
		reach = half + minf(half / 3.0, out * 0.5)
		pitch = tan(deg_to_rad(17.0 + hash(id) % 41 * 0.1))

var _id := ""
var _salt := 0

# 벽의 뼈대. 꺾임점 k와 k + 1 사이가 변 k이고, 첫 변과 마지막 변은 옆면이다.
var _knots := PackedVector2Array()  # (x, z)
var _reach := PackedFloat64Array()  # 꺾임점의 u
var _foot := PackedFloat64Array()
var _rim := PackedFloat64Array()
var _sides := PackedVector2Array()  # 변마다 바깥을 보는 법선

var _ribs: Array[Rib] = []
var _perches: Array[Perch] = []

# 암벽과 돌출부의 삼각형. 꼭짓점마다 벽 좌표와 맵 좌표를 짝으로 둔다.
var _spot := PackedVector3Array()  # (u, y, depth)
var _at := PackedVector3Array()
var _tri := PackedInt32Array()  # 세 개씩 한 면. 바깥에서 볼 때 시계 방향이다

var _grip := PackedVector3Array()  # 물체 grip의 면
var _slick := PackedVector3Array()  # 물체 slick의 면
var _bins: Dictionary = {}  # Vector2i 칸 -> 그 칸에 걸친 삼각형의 _tri 시작 번호 목록
var _stands: Dictionary = {}  # 돌출부 id -> 설 자리


## 면을 모두 계산한다. 노드를 만들지 않으므로 다른 스레드에서 불러도 된다.
func setup(row: Dictionary) -> void:
	_id = row["id"]
	_salt = hash(_id) & 0xffff
	_lay_frame(row["line"])
	for feature: Dictionary in row.get("relief", []):
		match feature["kind"]:
			"rib", "groove":
				_ribs.append(Rib.new(feature))
			"cone", "fan":
				_perches.append(Perch.new(feature))
	_lay_face()
	for perch in _perches:
		_grow(perch)
	_split(row.get("slick", []))
	_index()


## 맵 원점에 놓인 빈 조각에 잡히는 벽과 젖은 벽을 붙인다.
func build(piece: Node3D) -> void:
	_attach(piece, "grip", 3, _grip)
	if not _slick.is_empty():
		_attach(piece, "slick", 1, _slick)


## 벽 좌표 (u, y)에서 가장 바깥에 있는 충돌면 위의 점. y는 묻힌 발치와 꼭대기 바로 아래 사이로 맞춘다.
func point(u: float, y: float) -> Vector3:
	y = clampf(y, _level(_foot, u) - FOOTING + 0.02, _level(_rim, u) - 0.02)
	var base := _on_line(u)
	var out := _outward(u)
	var depth := -INF
	var bin: Array = _bins.get(Vector2i(floori(u / BIN), floori(y / BIN)), [])
	for t: int in bin:
		var a := _seen(_tri[t], base, out, y)
		var b := _seen(_tri[t + 1], base, out, y)
		var c := _seen(_tri[t + 2], base, out, y)
		var wa := b.x * c.y - b.y * c.x
		var wb := c.x * a.y - c.y * a.x
		var wc := a.x * b.y - a.y * b.x
		var area := wa + wb + wc
		# 바깥을 보는 면은 area가 음수다. 두 면이 맞닿은 선 위에서도 놓치지 않게 조금 넘친다.
		if area < -1e-6 and maxf(wa, maxf(wb, wc)) < -area * 1e-4:
			depth = maxf(depth, (wa * a.z + wb * b.z + wc * c.z) / area)
	if depth == -INF:
		depth = _relief(u, y)
	return Vector3(base.x + out.x * depth, y, base.y + out.y * depth)


## 돌출부 윗면에서 캡슐이 벽에 닿지 않고 설 수 있는 발바닥 위치.
func stand(perch_id: String) -> Vector3:
	return _stands[perch_id]


# line의 양 끝에 바위 쪽으로 꺾은 옆면을 더한다.
func _lay_frame(line: Array) -> void:
	for p: Array in line:
		_knots.append(Vector2(float(p[0]), float(p[1])))
		_foot.append(float(p[2]))
		_rim.append(float(p[3]))
		_reach.append(0.0 if _reach.is_empty() else _reach[-1] + _knots[-2].distance_to(_knots[-1]))
	var left := _facing(_knots[0], _knots[1])
	var right := _facing(_knots[-2], _knots[-1])
	_knots.insert(0, _knots[0] - left * RETURN)
	_knots.append(_knots[-1] - right * RETURN)
	_reach.insert(0, -RETURN)
	_reach.append(_reach[-1] + RETURN)
	_foot.insert(0, _foot[0])
	_foot.append(_foot[-1])
	_rim.insert(0, _rim[0])
	_rim.append(_rim[-1])
	for k in _knots.size() - 1:
		_sides.append(_facing(_knots[k], _knots[k + 1]))


# 왼쪽에서 오른쪽으로 적은 변이 바라보는 쪽. x는 동쪽, y 성분은 남쪽(z)이다.
static func _facing(from: Vector2, to: Vector2) -> Vector2:
	var along := (to - from).normalized()
	return Vector2(-along.y, along.x)


func _segment(u: float) -> int:
	var k := _sides.size() - 1
	while k > 0 and u < _reach[k]:
		k -= 1
	return k


func _level(levels: PackedFloat64Array, u: float) -> float:
	var k := _segment(u)
	return remap(u, _reach[k], _reach[k + 1], levels[k], levels[k + 1])


func _on_line(u: float) -> Vector2:
	var k := _segment(u)
	return _knots[k].lerp(_knots[k + 1], inverse_lerp(_reach[k], _reach[k + 1], u))


# 꺾임점 둘레에서는 법선을 서서히 돌린다. 튀어나온 바위가 볼록한 꺾임에서 벌어지거나
# 오목한 꺾임에서 서로 파고들지 않는다.
func _outward(u: float) -> Vector2:
	var k := _segment(u)
	var next := k
	var turn := 0.0
	if k > 0 and u - _reach[k] < _bend(k):
		next = k - 1
		turn = 1.0 - (u - _reach[k]) / _bend(k)
	elif k < _sides.size() - 1 and _reach[k + 1] - u < _bend(k + 1):
		next = k + 1
		turn = 1.0 - (_reach[k + 1] - u) / _bend(k + 1)
	return _sides[k].lerp(_sides[next], turn * 0.5).normalized()


# 꺾임점 k의 양쪽에서 법선을 돌리는 거리. 옆면으로 꺾는 두 모서리는 짧게 돈다.
func _bend(k: int) -> float:
	return 1.0 if k == 1 or k == _sides.size() - 1 else 3.0


func _world(u: float, y: float, depth: float) -> Vector3:
	var p := _on_line(u) + _outward(u) * depth
	return Vector3(p.x, y, p.y)


# 능각과 홈만으로 벽이 나오거나 들어간 거리. 잔 요철과 돌출부는 빼고 센다.
func _relief(u: float, y: float) -> float:
	var rise := 0.0
	var fall := 0.0
	for rib in _ribs:
		var depth := rib.depth(u, y)
		rise = maxf(rise, depth)
		fall = minf(fall, depth)
	return rise + fall


# 벽 id와 세 번호로 정해지는 0~1. 언제 다시 지어도 같은 바위가 나온다.
func _dice(a: int, b: int, c: int) -> float:
	var h := (a * 374761393 + b * 668265263 + c * 1103515245 + _salt * 1274126177) & 0x7fffffff
	h = ((h ^ (h >> 15)) * 1103515245 + 12345) & 0x7fffffff
	return (h ^ (h >> 13)) / 2147483647.0


func _put(u: float, y: float, depth: float) -> int:
	_spot.append(Vector3(u, y, depth))
	_at.append(_world(u, y, depth))
	return _at.size() - 1


# 바깥에서 본 왼쪽 아래, 왼쪽 위, 오른쪽 위, 오른쪽 아래를 두 면으로 잇는다.
# 대각선은 더 나온 두 점 사이에 두어 골이 아니라 모서리가 서게 한다.
func _quad(a: int, b: int, c: int, d: int) -> void:
	if _spot[a].z + _spot[c].z >= _spot[b].z + _spot[d].z:
		_tri.append_array(PackedInt32Array([a, b, c, a, c, d]))
	else:
		_tri.append_array(PackedInt32Array([a, b, d, b, c, d]))


# 꺾임점과 능각, 홈의 선을 먼저 놓고 그 사이를 BLOCK 간격으로 채운다. 채운 선의 절반은 좁은
# 두 줄로 갈라 세로 절리를 만들고, 절리 양쪽은 서로 다른 덩어리가 된다. 선이 흔들리는 폭은 이웃과의
# 간격보다 훨씬 좁아 면이 뒤집히지 않는다. 앞뒤로 CAP.size() + 1개씩은 옆면이다.
func _columns() -> Array[Column]:
	var length := _reach[-2]
	var pins: Array[float] = [BEVEL, length - BEVEL]  # 흔들면 안 되는 선. 깎은 모서리와 꺾임점
	for k in range(2, _reach.size() - 2):
		pins.append(_reach[k])
	var keys: Array[float] = []
	keys.append_array(pins)
	for part: float in [0.0, -1.0, 1.0, -0.5, 0.5]:
		for rib in _ribs:
			var u := rib.u + rib.half * part
			var apart := keys.all(func(v: float) -> bool: return absf(v - u) > 0.45)
			if apart and u > BEVEL and u < length - BEVEL:
				keys.append(u)
	keys.sort()

	var columns: Array[Column] = []
	for ring in range(CAP.size() - 1, -1, -1):
		columns.append(Column.new(-CAP[ring], 0))
	columns.append(Column.new(-BEVEL, 0))
	var pillar := 0
	for i in keys.size() - 1:
		var gap := keys[i + 1] - keys[i]
		var loose := 0.0 if pins.has(keys[i]) else minf(0.24 * minf(gap, keys[i] - keys[i - 1]), 0.5)
		columns.append(Column.new(keys[i], pillar, 0.0, loose, columns.size()))
		var parts := maxi(roundi(gap / BLOCK), 1)
		for part in range(1, parts):
			var seam := columns.size()
			var u := keys[i] + gap * (part + 0.24 * (_dice(seam, 0, 0) - 0.5)) / parts
			if _dice(seam, 0, 1) < 0.5:
				columns.append(Column.new(u - CRACK, pillar, 0.0, 0.36, seam))
				pillar += 1
				columns.append(Column.new(u + CRACK, pillar, 0.0, 0.36, seam))
			else:
				columns.append(Column.new(u, pillar, 0.18, 0.36, seam))
	columns.append(Column.new(length - BEVEL, pillar))
	columns.append(Column.new(length + BEVEL, pillar))
	for ring in CAP.size():
		columns.append(Column.new(length + CAP[ring], pillar))
	return columns


# 옆면까지 이어진 암벽 한 장. 덩어리마다 앞뒤로 조금씩 어긋나고 점마다 제 칸 안에서 흔들린다.
# 잔 요철(grain)은 0.33 m를 넘지 않는다.
func _lay_face() -> void:
	var columns := _columns()
	var tall := 0.0
	for k in _rim.size():
		tall = maxf(tall, _rim[k] - _foot[k])
	var rows := maxi(roundi((tall + FOOTING) / BLOCK), 4) + 1
	for c in columns.size():
		var column := columns[c]
		var storey := 2.0 + 2.0 * _dice(column.pillar, 0, 2)  # 덩어리 하나가 차지하는 줄 수
		for r in rows:
			var u := column.u + column.sway * (_dice(column.crack, r, 3) - 0.5)
			var bottom := _level(_foot, u) - FOOTING
			var top := _level(_rim, u)
			if c == 0 or c == columns.size() - 1:
				top -= CAP_DROP
			var row := float(r)
			if r > 0 and r < rows - 1:
				row += 0.4 * (_dice(c, r, 4) - 0.5)
			var y := lerpf(bottom, top, row / (rows - 1))
			var block := floori((r + column.pillar) / storey)
			var grain := lerpf(-0.28, 0.1, _dice(column.pillar, block, 5)) + column.belly
			grain += 0.1 * (_dice(c, r, 6) - 0.5)
			grain *= minf((top - bottom) / ((rows - 1) * BLOCK), 1.0)  # 꼭대기가 낮아 줄이 촘촘한 곳은 요철도 얕다
			_put(u, y, _relief(u, y) + grain * _calm(u, y))
	for c in columns.size() - 1:
		for r in rows - 1:
			var bl := c * rows + r
			_quad(bl, bl + 1, bl + rows + 1, bl + rows)
	_lay_cap(columns.size(), rows)


# 능각과 홈, 돌출부의 윗면 둘레에서는 잔 요철을 줄여 기울기 한계와 설 자리를 지킨다.
func _calm(u: float, y: float) -> float:
	if _relief(u, y) != 0.0:
		return 0.4
	for perch in _perches:
		var beside := absf(u - perch.u) < perch.reach + BLOCK
		if beside and y > perch.y - 1.5 and y < perch.y + 5.0:
			return 0.4
	return 1.0


# 암벽의 윗줄을 뒤로 이어 꼭대기를 덮는다. 양 끝은 옆면의 윗줄을 그대로 쓰므로 모서리가 벌어지지 않는다.
# 걷는 면이라 젖은 면으로 자르지 않고 바로 grip에 넣는다.
func _lay_cap(columns: int, rows: int) -> void:
	var left := CAP.size()  # 옆면에서 모서리에 가장 가까운 선의 순번
	var right := columns - 1 - left
	var front := PackedInt32Array()
	for c in range(left, right + 1):
		front.append(c * rows + rows - 1)
	for ring in CAP.size():
		var back := PackedInt32Array()
		back.append((left - 1 - ring) * rows + rows - 1)
		for i in range(1, front.size() - 1):
			back.append(_put_cap(_spot[(left + i) * rows + rows - 1].x, ring))
		back.append((right + 1 + ring) * rows + rows - 1)
		for i in front.size() - 1:
			for v: int in [front[i], back[i], back[i + 1], front[i], back[i + 1], front[i + 1]]:
				_grip.append(_at[v])
		front = back


func _put_cap(u: float, ring: int) -> int:
	var k := _segment(u)
	var p := _mitre(k, CAP[ring]).lerp(_mitre(k + 1, CAP[ring]), inverse_lerp(_reach[k], _reach[k + 1], u))
	var y := _rim_behind(p)
	if ring == CAP.size() - 1:
		y -= CAP_DROP
	_spot.append(Vector3(u, y, -CAP[ring]))
	_at.append(Vector3(p.x, y, p.y))
	return _at.size() - 1


# 꺾임점 k에서 이어진 두 변의 뒤로 똑같이 back만큼 떨어진 점. 양 끝에서는 옆면을 빼고 본벽만 본다.
# 8 m 변이 40°씩 꺾여도 9 m 뒤의 줄이 뒤집히지 않는다.
func _mitre(k: int, back: float) -> Vector2:
	var a := _sides[maxi(k - 1, 1)]
	var b := _sides[mini(k, _sides.size() - 2)]
	return _knots[k] - (a + b) * back / (1.0 + a.dot(b))


# 벽 뒤 p의 꼭대기 고도. 선에서 가장 가까운 점의 고도라 GROUND의 꼭대기 floor와 한 평면이 된다.
# 꺾임 안쪽에서 두 변이 똑같이 가까우면 높은 쪽을 따른다. 덮개가 지면보다 낮아 턱이 생기지 않게 한다.
func _rim_behind(p: Vector2) -> float:
	var near := INF
	var y := 0.0
	for k in range(1, _sides.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, _knots[k], _knots[k + 1])
		var gap := p.distance_to(q)
		var level := lerpf(_rim[k], _rim[k + 1], _knots[k].distance_to(q) / _knots[k].distance_to(_knots[k + 1]))
		if gap < near - 0.05:
			near = gap
			y = level
		elif gap < near + 0.05:
			y = maxf(y, level)
	return y


# 돌출부 하나를 벽에 붙이고 설 자리를 정한다.
func _grow(perch: Perch) -> void:
	perch.seat = maxf(_relief(perch.u, perch.y), 0.0)
	# 거친 모양이 한계보다 더 내밀면 흔들림만 줄여 다시 깎는다. 크기와 자리는 바뀌지 않는다.
	var wild := 1.0
	var spots := _sculpt(perch, wild)
	while wild > 0.1 and _steepest(spots) > OVERHANG:
		wild *= 0.6
		spots = _sculpt(perch, wild)

	var first := _at.size()
	for spot in spots:
		_put(spot.x, spot.y, spot.z)
	for i in range(first, _at.size() - LAYERS):
		if (i - first) % LAYERS < LAYERS - 1:
			_quad(i + 1, i, i + LAYERS, i + LAYERS + 1)

	# 뒤로는 캡슐이 벽에 닿지 않고 앞으로는 윗면이 남는 자리. 윗면의 가운데 선은 흔들지 않으므로
	# 이 점은 충돌면 바로 위에 있다. 0.04 m는 둥근 캡슐 바닥이 비탈에 파묻히지 않을 높이다.
	var wall := 0.0
	for up: float in [0.5, 1.4, 2.3, 3.0]:
		for aside: float in [-BODY, 0.0, BODY]:
			wall = maxf(wall, _relief(perch.u + aside, perch.y + up))
	var nose := perch.seat + perch.out
	var nearest := wall + BODY + 0.27
	if nearest > nose - 0.3:
		push_warning("%s: 바로 위 능각이 튀어나와 윗면에 설 자리가 없다" % perch.id)
	var depth := minf(maxf(nearest, nose - 0.58 * perch.out), nose - 0.3)
	_stands[perch.id] = _world(perch.u, perch.y + (nose - depth) * perch.pitch + 0.04, depth)


# 돌출부의 꼭짓점을 벽 좌표로 돌려준다. 왼쪽 세로줄부터, 줄마다 위에서 아래로 LAYERS개다.
#   0 윗면이 벽 속으로 들어간 끝, 1 윗면의 바깥 끝, 2 이마 아래, 3과 4 밑면, 5 벽 속의 뿌리
# 윗면은 벽 쪽으로 오르는 한 평면이다. 아래로 갈수록 단면을 통째로 벽 안으로 밀어 넣는다.
# 그래서 벽에 닿은 윤곽은 아래로 좁아지다 사라지고, 폭이 넓은 부채도 밑면의 기울기가 out / root에 머문다.
func _sculpt(perch: Perch, wild: float) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(perch.id)
	var out := perch.out
	var reach := perch.reach
	var ratio := perch.root / out
	var blunt := rng.randf_range(1.55, 2.0) if perch.fan else rng.randf_range(1.4, 1.7)
	var tilt := rng.randf_range(-0.05, 0.05)
	var bias := rng.randf_range(-0.14, 0.14)
	var skew := rng.randf_range(-0.22, 0.22) * perch.half * wild
	var bow := rng.randf_range(-1.0, 1.0) * clampf(ratio * 0.3 - 0.65, 0.1, 0.35) * wild
	var narrow := minf(0.5 if perch.fan else 0.3, maxf(ratio * 0.75 - 1.4, 0.0) * out / reach)
	var brow := clampf(perch.root * 0.1, 0.35, 0.7)
	var sides := clampi(roundi(reach / 0.8), 3, 8)
	var spots := PackedVector3Array()
	for c in range(-sides, sides + 1):
		var edge := absi(c) == sides  # 벽 속에 묻히는 양 끝 줄
		var loose := c != 0 and not edge
		var s := (c + (rng.randf_range(-0.22, 0.22) if loose else 0.0)) / sides
		var x := s * reach * (1.0 + bias * signf(s))
		var jut := out * (1.0 - pow(absf(s), blunt))
		if edge:
			x *= 1.0 + BURY / (out * blunt)  # 옆면의 기울기를 그대로 이어 묻는다
			jut = -BURY
		elif c % 2 != 0:
			# 한 줄 걸러 들어가 뿌리에서 끝까지 뻗는 주름이 선다
			jut *= 1.0 - wild * (rng.randf_range(0.05, 0.14) if perch.fan else rng.randf_range(0.0, 0.08))

		var u := perch.u + x
		var lip := perch.seat + jut
		if edge:
			lip = minf(lip, _relief(u, perch.y) - BURY)
		var level := perch.y + tilt * x + (perch.seat + out) * perch.pitch  # 윗면이 선과 만나는 고도
		var back := minf(_relief(u, level), 0.0) - BURY - 0.5
		spots.append(Vector3(u, level - back * perch.pitch, back))
		var lift := rng.randf_range(-0.035, 0.035) if loose else 0.0
		spots.append(Vector3(u, level - lip * perch.pitch + lift, lip))

		for t: float in [0.0, 0.36, 0.7, 1.0 + BURY / out]:
			var shake := wild if not edge and t < 1.0 else 0.0
			var in_u := clampf(x, -reach, reach) * narrow * minf(t, 1.0)
			var at_u := u - in_u + skew * t + rng.randf_range(-0.07, 0.07) * out * shake * minf(t * 3.0, 1.0)
			var y := perch.y - brow - (perch.root - brow) * t + rng.randf_range(-0.03, 0.03) * perch.root * shake
			var depth := perch.seat + jut - out * (t + bow * t * maxf(1.0 - t, 0.0))
			depth += rng.randf_range(-0.05, 0.03) * out * shake
			if edge or t > 1.0:
				depth = minf(depth, _relief(at_u, y) - BURY)
			spots.append(Vector3(at_u, y, depth))
	return spots


# 밑면이 1 m 오르는 동안 바깥으로 가장 멀리 내민 거리. 대각선을 어느 쪽으로 긋든 성립하게 네 귀를 모두 잰다.
static func _steepest(spots: PackedVector3Array) -> float:
	var worst := 0.0
	for i in spots.size() - LAYERS:
		var layer := i % LAYERS
		if layer == 0 or layer == LAYERS - 1:
			continue
		var a := spots[i + 1]  # 순서는 _quad와 같다
		var b := spots[i]
		var c := spots[i + LAYERS]
		var d := spots[i + LAYERS + 1]
		for across: Vector3 in [d - a, c - b]:
			for up: Vector3 in [b - a, c - d]:
				var n := across.cross(up)
				worst = maxf(worst, -n.y / Vector2(n.x, n.z).length())
	return worst


# 삼각형을 slick 다각형의 변에서 잘라 안쪽은 젖은 벽, 바깥쪽은 잡히는 벽으로 보낸다.
func _split(slicks: Array) -> void:
	var pools: Array[PackedVector2Array] = []  # 볼록 조각. 반시계 방향이라 변의 왼쪽이 안이다
	var frames: Array[Rect2] = []
	for slick: Dictionary in slicks:
		for pool in Geometry2D.decompose_polygon_in_convex(PackedVector2Array(slick["poly"])):
			pools.append(pool)
			frames.append(_box(pool))
	for t in range(0, _tri.size(), 3):
		var dry: Array[PackedInt32Array] = [_tri.slice(t, t + 3)]
		var box := _box_of(t)
		for p in pools.size():
			if not box.intersects(frames[p], true):
				continue
			var pool := pools[p]
			var rest: Array[PackedInt32Array] = []
			for shard in dry:
				var wet := shard
				var trimmed: Array[PackedInt32Array] = []
				for i in pool.size():
					var halves := _cut(wet, pool[i], pool[(i + 1) % pool.size()])
					wet = halves[0]
					if halves[1].size() >= 3:
						trimmed.append(halves[1])
					if wet.size() < 3:
						break
				if wet.size() < 3:
					rest.append(shard)  # 다각형에 닿지 않았으니 자르지 않은 채로 둔다
				else:
					rest.append_array(trimmed)
					_slick.append_array(_faces(wet))
			dry = rest
		for shard in dry:
			_grip.append_array(_faces(shard))


# 볼록 조각을 직선 a→b의 왼쪽과 오른쪽으로 나눈다. 새 점은 늘 왼쪽 점에서 오른쪽 점으로 보간한다.
# 이웃 삼각형도 똑같은 점을 얻으므로 이음매가 벌어지지 않는다.
func _cut(shard: PackedInt32Array, a: Vector2, b: Vector2) -> Array[PackedInt32Array]:
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	for i in shard.size():
		var here := shard[i]
		var next := shard[(i + 1) % shard.size()]
		var s := _beside(here, a, b)
		var e := _beside(next, a, b)
		if s >= 0.0:
			left.append(here)
		if s <= 0.0:
			right.append(here)
		if s * e < 0.0:
			var seam := _between(here, next, s / (s - e)) if s > 0.0 else _between(next, here, e / (e - s))
			left.append(seam)
			right.append(seam)
	return [left, right]


# 꼭짓점이 직선 a→b에서 왼쪽으로 떨어진 거리. 0.1 mm 안이면 선 위로 본다.
func _beside(v: int, a: Vector2, b: Vector2) -> float:
	var gap := (b - a).normalized().cross(_flat(v) - a)
	return 0.0 if absf(gap) < 1e-4 else gap


func _between(from: int, to: int, weight: float) -> int:
	_spot.append(_spot[from].lerp(_spot[to], weight))
	_at.append(_at[from].lerp(_at[to], weight))
	return _at.size() - 1


func _flat(v: int) -> Vector2:
	return Vector2(_spot[v].x, _spot[v].y)


static func _box(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box


# _tri의 t번에서 시작하는 삼각형이 벽 좌표에서 차지하는 네모
func _box_of(t: int) -> Rect2:
	return _box(PackedVector2Array([_flat(_tri[t]), _flat(_tri[t + 1]), _flat(_tri[t + 2])]))


func _faces(shard: PackedInt32Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in range(1, shard.size() - 1):
		faces.append(_at[shard[0]])
		faces.append(_at[shard[i]])
		faces.append(_at[shard[i + 1]])
	return faces


# 삼각형을 벽 좌표의 칸에 나눠 담는다. 꺾임 둘레에서 면이 조금 휘어 보이는 만큼 u 쪽에 여유를 둔다.
func _index() -> void:
	for t in range(0, _tri.size(), 3):
		var box := _box_of(t)
		for i in range(floori((box.position.x - 0.4) / BIN), floori((box.end.x + 0.4) / BIN) + 1):
			for j in range(floori((box.position.y - 0.01) / BIN), floori((box.end.y + 0.01) / BIN) + 1):
				var key := Vector2i(i, j)
				if not _bins.has(key):
					_bins[key] = []
				var bin: Array = _bins[key]
				bin.append(t)


# 벽 앞에서 (u, y)를 마주 볼 때 꼭짓점이 놓인 자리. x는 오른쪽, y는 위, z는 바깥으로 나온 거리다.
func _seen(v: int, base: Vector2, out: Vector2, y: float) -> Vector3:
	var from := Vector2(_at[v].x, _at[v].z) - base
	return Vector3(from.dot(Vector2(out.y, -out.x)), _at[v].y - y, from.dot(out))


func _attach(piece: Node3D, kind: String, layers: int, faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = kind
	body.collision_layer = layers
	body.collision_mask = 0
	body.set_meta("id", _id)
	body.set_meta("kind", kind)
	body.add_child(holder)
	piece.add_child(body)
