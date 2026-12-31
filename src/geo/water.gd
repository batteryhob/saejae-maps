extends RefCounted
## 물길의 계획 수면과 수심. maps/<맵>_water.gd의 계획, stream 바닥, 실제 지면에서 셈한다. 읽기만 하며 충돌, 판정, 표현을 만들지 않는다.
## 게임 규칙은 물을 모른다. 돌려주는 값과 쓰는 법은 docs/hydro/api.md에 있다.
##
## 수면은 하류에서 거슬러 오르며 정한다. 단면마다 계획 유량이 흐르는 데 드는 수심을 골바닥에 더하고, 하류의 수면보다 낮으면 하류를 따른다.
## 그래서 수면은 어디서나 하류로 낮아지고, 소는 하류의 목이 붙드는 높이까지 찬다.
##
## 단면은 적은 중심선을 직각으로 자른다. 가장 낮은 표본이 폭의 끝에 걸린 단면은 골이 아니라 비탈을 자른 것이므로 실제 지면의 내리막 위로 옮긴다.
## 두 단면 사이의 턱이 수면 위로 드러나면 그 턱에 단면을 더 놓는다. 두 단면의 물가를 이은 줄이 땅에서 뜨는 데에도 더 놓아 물가가 실제 둑을 따른다.
## 그래서 단면의 간격은 1 m보다 좁을 수 있다. 지류는 본류의 물에 처음 드는 단면에서 그친다.
##
## 단면은 유량·수위 설계값이다. 굽이·합류와 얇게 젖은 물가의 최종 수면은 at(), 배치선은 flowline(), 낙차는 fall_at()에서 읽는다.

const Ground := preload("res://src/geo/ground.gd")

const STEP := 1.0  # 단면의 간격
const FINE := 0.25  # 단면을 가로질러 지면을 읽는 간격
const BRIM := 3.0  # 적은 폭 밖으로 물가를 찾는 거리. 격자 한 칸(1.5 m)에 걸쳐 서는 소의 바위벽까지 닿고, 굽이 안쪽에서 아래쪽 물길에는 닿지 않는다
const ROUGH := 0.06  # 매닝 조도계수. 자갈과 바위가 깔린 산골 물
const LOOK := 6.0  # 골바닥의 기울기를 재는 거리
const TRAIL := 10.0  # 비탈을 가로지른 단면을 만났을 때 내리막을 따라가 보는 거리
const LEAN := 0.5  # 내리막의 방향은 앞뒤 이만큼으로 잡는다
const GRADE := Vector2(0.004, 0.6)  # 그 기울기의 한계
const LEAST := 0.04  # 가장 얕은 수심. 소로 떨어지는 짧은 비탈에서도 물이 이어진다
const TILT := 0.002  # 고인 수면이 하류로 낮아지는 기울기
const SEEP := 0.01  # 이웃한 두 단면 사이의 물이 이보다 얕아지면 그 턱에 단면을 더 놓는다
const HANG := 0.02  # 두 단면의 물가를 이은 줄의 바로 밖이 마른 땅이고 수면보다 이만큼 낮으면 물이 허공에서 끊긴 것이라 그 사이에 단면을 더 놓는다
const BESIDE := 0.05  # 물가의 바로 밖으로 치는 거리
const CLOSEST := 0.1  # 물가를 맞추느라 단면을 더 놓을 때의 가장 좁은 간격
const HELD := 0.03  # 흐르는 데 드는 수심보다 이만큼 깊으면 하류의 목이 붙든 물이다
const WHITE := 1.0  # 프루드 수가 이보다 큰 자리가 3 m 넘게 이어지면 물살이 부서지는 여울목이다
const SMALL := 0.07  # 유량이 이보다 적으면 실개천
const LARGE := 0.2  # 이보다 많으면 계곡 물길. 그 사이는 발목 깊이의 냇물
const NEAR := 9.0  # at()이 물을 찾는 거리
const BIN := 4.0
const SLACK := 0.001  # 띠의 가장자리에 걸친 점도 안으로 친다. 띠 한 조각의 크기에 대한 비율이다
const NOWHERE := Vector2(1e9, 1e9)

var _ground: RefCounted
var _bounds: Rect2
var _walls := {}  # 벽 id → wall.gd
var _wall_rows := {}  # 벽 id → 데이터 행
var _plan := {}
var _reaches := {}  # 구간 id → reach()가 주는 것
var _beside := {}  # 구간 id → 끊기지 않고 이어지는 [앞 구간, 뒤 구간]. 없으면 빈 이름이다
var _lines := {}  # 구간 id → 적은 중심선
var _cuts := {}  # 구간 id → Cut의 배열
var _sections := {}  # 구간 id → sections()가 주는 것
var _falls: Array[Dictionary] = []
var _boxes: Array[Rect2] = []  # 폭포마다 위에서 본 둘레
var _zones: Array[Dictionary] = []

# 물의 면. 모든 구간의 단면을 차례로 이어 적는다. n번 조각은 n번과 n + 1번 단면 사이다
var _rows: Array[Dictionary] = []
var _base := {}  # 구간 id → 그 구간 첫 단면의 번호
var _left := PackedVector2Array()
var _right := PackedVector2Array()
var _ups := PackedFloat64Array()
var _broad := PackedFloat64Array()  # 단면의 폭. 다른 강의 물속에서 그치는 끝은 0이다
var _shore_a := PackedVector2Array()  # n번 조각의 왼쪽 물가는 2n, 오른쪽 물가는 2n + 1. 다른 물에 덮인 데는 뺀다
var _shore_b := PackedVector2Array()
var _caps := PackedInt32Array()  # 물이 시작하거나 그치는 단면. 그 단면도 물가다
var _quads := {}  # Vector2i 칸 → 그 칸에 걸친 조각
var _bins := {}  # Vector2i 칸 → 그 칸에서 NEAR 안에 드는 조각


## 물길을 가로지른 단면. side는 적은 중심선에서 하류를 보고 왼쪽으로 잰 거리다.
class Cut:
	var at: Vector2  # side가 0인 자리
	var axis: Vector2  # 적은 중심선 위의 자리. 내리막으로 옮긴 단면이 아니면 at과 같다
	var way: Vector2  # 하류 쪽
	var run: float
	var rim: Vector2  # 물길로 치는 side의 [오른쪽 끝, 왼쪽 끝]
	var from: float  # 첫 표본의 side
	var ys := PackedFloat32Array()  # FINE 간격의 지면
	var seat := 0  # 가장 낮은 표본
	var bed := INF
	var grade := 0.0  # 여기부터 LOOK만큼 내려가는 동안의 기울기
	var flow := 0.0
	var thin := 0.0  # 유량이 흐르는 데 드는 수심
	var up := -INF  # 계획 수면
	var shore := Vector2.ZERO  # 물가의 side. [오른쪽, 왼쪽]
	var area := 0.0

	func spot(side: float) -> Vector2:
		return at + Vector2(way.y, -way.x) * side

	func low() -> Vector2:
		return spot(from + seat * FINE)

	func middle() -> Vector2:
		return spot((shore.x + shore.y) * 0.5)

	func level(side: float) -> float:
		var k := clampf((side - from) / FINE, 0.0, ys.size() - 1.001)
		return lerpf(ys[int(k)], ys[int(k) + 1], k - int(k))

	## 수면이 y일 때의 물가. 막아 주는 둑이 없으면 물길의 끝이다.
	func brink(y: float) -> Vector2:
		var out := rim
		var a := seat
		while a > 0 and ys[a - 1] < y:
			a -= 1
		if a > 0:
			out.x = from + (a - (y - ys[a]) / (ys[a - 1] - ys[a])) * FINE
		var b := seat
		while b + 1 < ys.size() and ys[b + 1] < y:
			b += 1
		if b + 1 < ys.size():
			out.y = from + (b + (y - ys[b]) / (ys[b + 1] - ys[b])) * FINE
		return out

	## 수면이 y이고 물가가 ends일 때 물의 [넓이, 바닥에 닿는 길이].
	func fill(y: float, ends: Vector2) -> Vector2:
		var out := Vector2.ZERO
		var side := ends.x
		var deep := maxf(y - level(side), 0.0)
		while side < ends.y:
			var next := minf((floorf((side - from) / FINE + 0.001) + 1.0) * FINE + from, ends.y)
			var below := maxf(y - level(next), 0.0)
			out += Vector2((deep + below) * 0.5 * (next - side), Vector2(next - side, below - deep).length())
			side = next
			deep = below
		return out

	## k번째 표본을 지나 way 쪽으로는 물이 넘지 못한다.
	func close(k: int, way_side: int) -> void:
		k += way_side
		while k >= 0 and k < ys.size():
			ys[k] += 100.0
			k += way_side

	## 가장 낮은 표본이 물길의 끝에 걸렸고 그 바로 밖이 더 낮은가. 비탈을 가로지른 단면이라 물은 그리로 흐르지 않는다.
	func adrift() -> bool:
		var side := from + seat * FINE
		return (side - FINE < rim.x and ys[seat - 1] < bed) or (side + FINE > rim.y and ys[seat + 1] < bed)

	## 물가가 땅에 닿지 않는가. 수면의 끝이 허공에 뜬다.
	func spills() -> bool:
		return up - minf(level(shore.x), level(shore.y)) > SEEP * 2.0

	## 이음매의 단면은 뒤 구간의 첫 단면과 하나다.
	func follow(other: Cut) -> void:
		flow = other.flow
		thin = other.thin
		up = other.up
		shore = other.shore
		area = other.area


## 연 맵의 물. map은 그룹 "map"의 노드이고 playable 뒤에 부른다. 한 번 만들어 들고 쓴다. 계획이 없는 맵이면 물이 없다.
static func of(map: Node3D) -> RefCounted:
	var path := "res://maps/%s_water.gd" % map.data["map"]
	var plan: Dictionary = load(path).PLAN if ResourceLoader.exists(path) else {}
	var water := new()
	water.setup(map.data, map.ground, map.walls, plan)
	return water


func setup(data: Dictionary, ground: RefCounted, walls: Dictionary, plan: Dictionary) -> void:
	_ground = ground
	_bounds = data["bounds"]
	_walls = walls
	_plan = plan
	if plan.is_empty():
		return
	for row: Dictionary in data["walls"]:
		_wall_rows[row["id"]] = row
	var floors := {}
	for row: Dictionary in data["floors"]:
		floors[row["id"]] = row
	_link()
	for id: String in _reaches:
		_lines[id] = _trace(id, floors)
	for id: String in _reaches:
		_cuts[id] = _slice(id, floors)
		_level(id)
	for river: Dictionary in plan["rivers"]:
		if river["into"] != "":
			_meet(river["reaches"][-1], river["into"])
	for id: String in _reaches:
		_fill(id)
		_reaches[id]["length"] = _cuts[id][-1].run
	_index()
	_lay_zones(floors)
	for id: String in _reaches:
		_lay_sections(id)
	_lay_falls(floors)
	for ford: Dictionary in zones("ford"):
		_wade(ford, Ground.trace(floors[ford["path"]]["pts"], FINE))


# 공개 조회 -----------------------------------------------------------------

## 강과 지류. [id, name, reaches(상류에서 하류로), into(물을 받는 구간. 맵 밖으로 나가면 "")]
func rivers() -> Array:
	return _plan.get("rivers", [])


## 구간 하나. 물길이 아닌 id면 까닭을 알리고 빈 것을 준다.
func reach(id: String) -> Dictionary:
	if not _reaches.has(id):
		var old: Dictionary = _plan.get("moved", {}).get(id, {})
		push_error("water: %s는 물길이 아니다.%s" % [id, "" if old.is_empty() else " 지금은 길이고, 그 골의 물은 %s다" % ", ".join(PackedStringArray(old["now"]))])
		return {}
	return _reaches[id]


## 구간을 약 1 m마다 가로지른 단면. 상류에서 하류로.
## center는 양안의 기하 중앙이고 bed는 탐색 폭에서 가장 낮은 표본이다. 합류부의 수면은 flowline()을 따른다.
## axis는 데이터에 적은 설계선이 지나는 땅이다. 물 밖일 수 있으므로 물을 그리는 데 쓰지 않는다.
func sections(id: String) -> Array:
	return [] if reach(id).is_empty() else _sections[id]


## 구간의 들머리에서 run m 내려간 단면. 앞뒤 단면을 잇는다.
func section(id: String, run: float) -> Dictionary:
	var rows := sections(id)
	if rows.is_empty():
		return {}
	var n := 0
	while n < rows.size() - 2 and rows[n + 1]["run"] <= run:
		n += 1
	var t := clampf(inverse_lerp(rows[n]["run"], rows[n + 1]["run"], run), 0.0, 1.0)
	return _between(rows[n], rows[n + 1], t)


## (x, z)의 물. 9 m 안에 물이 없으면 빈 것이다. 마른 자리에서는 가장 가까운 물가의 값이고 depth가 0이다.
## side는 물의 가운데에서 하류를 보고 왼쪽으로 잰 거리다. shore는 계획 물가까지의 근삿값이며 얇게 젖은 쪽도 음수다.
## 폭포 투영이면 kind는 fall, depth는 물막 두께다. 소와 겹치는 곳은 소를 먼저 돌려준다. 낙차의 높이는 fall_at()에서 읽는다.
func at(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var ground: float = _ground.height(x, z)
	var cover := _cover(p)
	var wet: bool = not cover.is_empty() and ground < cover[0]
	if not wet:
		for n: int in _falls.size():
			var here := _falling(n, p)
			if not here.is_empty():
				return here
	var gap := NEAR * NEAR
	var edge := -1
	for n: int in _bins.get(_tile(p), []):
		for k: int in [n * 2, n * 2 + 1]:
			var far := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, _shore_a[k], _shore_b[k]))
			if far < gap:
				gap = far
				edge = k
	var cap := -1
	for n: int in _caps:
		var far := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, _left[n], _right[n]))
		if far < gap:
			gap = far
			cap = n
	gap = sqrt(gap)
	if not cover.is_empty():  # 띠 안에서 수면 위로 드러난 땅은 물가에 선 것으로 친다
		return _answer(cover[1], cover[2], (cover[3] - 0.5) * 2.0, 0.0, ground, cover[0], wet, -gap if wet else 0.0)
	if cap >= 0:
		return _answer(cap, 0.0, 0.0, 0.0, ground, _ups[cap], false, gap)
	if edge < 0:
		return {}
	var n := edge >> 1
	var t := _down(edge, Geometry2D.get_closest_point_to_segment(p, _shore_a[edge], _shore_b[edge]))
	if gap < FINE:
		var film := _margin(p, ground)
		if film > 0.0:
			return _answer(n, t, -1.0 if edge & 1 else 1.0, gap, ground, ground + film, true, gap - FINE)
	return _answer(n, t, -1.0 if edge & 1 else 1.0, gap, ground, lerpf(_ups[n], _ups[n + 1], t), false, gap)


## 단면 사이를 곧게 잇다 보면 수면이 둑에 닿기 전에 끝난다. 물이 찬 모서리에서만
## 측량 한 칸 안의 실제 지면까지 연장한다. 먼저 둑에 닿으면 거기서 그친다.
## 굽이에서 가까운 모서리가 바뀌어도 수면이 튀지 않도록 거리의 역제곱으로 섞는다.
func _margin(p: Vector2, ground: float) -> float:
	var depth := 0.0
	var total := 0.0
	for n: int in _quads.get(_tile(p), []):
		for k: int in [n * 2, n * 2 + 1]:
			var q := Geometry2D.get_closest_point_to_segment(p, _shore_a[k], _shore_b[k])
			var d2 := p.distance_squared_to(q)
			if d2 >= FINE * FINE:
				continue
			var up := lerpf(_ups[n], _ups[n + 1], _down(k, q))
			var head: float = up - _ground.height(q.x, q.y)
			var weight := (1.0 - d2 / (FINE * FINE)) / maxf(d2, 1e-10)
			total += weight
			# 얕을수록 짧게 퍼진다. 둑 뒤편에 독립된 물막을 만들지 않도록 모서리에서 수심도 제한한다.
			var width := minf(FINE, maxf(0.0, head) / GRADE.y)
			var skin := head * (1.0 - smoothstep(0.0, width, sqrt(d2))) if width > 0.0 else head
			depth += weight * minf(up - ground, skin)
	return maxf(depth / total, 0.0) if total > 0.0 else 0.0


## 물가 k 위의 점 q가 제 조각에서 차지하는 하류 쪽 비율. k는 _shore_a의 번호다.
func _down(k: int, q: Vector2) -> float:
	var n := k >> 1
	var line := _right if k & 1 else _left
	var way := line[n + 1] - line[n]
	return clampf((q - line[n]).dot(way) / maxf(way.length_squared(), 1e-9), 0.0, 1.0)


## 폭포. top은 물길이 끝나는 자리, foot은 아래 물에 닿는 자리다. line은 그 사이에 물이 지나는 자리들이다.
func falls() -> Array[Dictionary]:
	return _falls


## 합류부의 실제 수면을 따르는 배치선. 양안의 기하 중앙과 최저 하상 중 하나를 따른다.
## 수면이 없는 위치에 임의로 연결선을 만들지 않는다. step은 평면에서의 최대 표본 간격이다.
func flowline(id: String, step := 0.1, follow_bed := false) -> PackedVector3Array:
	var rows := sections(id)
	var path := PackedVector3Array()
	if step <= 0.0 or not is_finite(step):
		push_error("water: 표본 간격은 유한한 양수여야 한다")
		return path
	var key := "bed" if follow_bed else "center"
	for n: int in rows.size() - 1:
		var a := _flat(rows[n][key])
		var b := _flat(rows[n + 1][key])
		var count := maxi(1, ceili(a.distance_to(b) / step))
		for k: int in range(0 if n == 0 else 1, count + 1):
			var p := a.lerp(b, float(k) / count)
			var spot := at(p.x, p.y)
			if not spot.get("wet", false):
				push_error("water: %s %d의 두 단면 사이가 마르다" % [id, n])
				return PackedVector3Array()
			path.append(Vector3(p.x, spot["surface"], p.y))
	return path


## 절벽 위와 아래가 같은 XZ에 겹쳐도 낙차를 따라간다. distance는 물줄기의 3차원 누적 거리(m).
func fall_at(id: String, distance: float) -> Dictionary:
	for fall: Dictionary in _falls:
		if fall["id"] != id:
			continue
		var line: Array = fall["line"]
		var run := clampf(distance, 0.0, fall["length"])
		for n: int in range(1, line.size()):
			var a: Dictionary = line[n - 1]
			var b: Dictionary = line[n]
			if run > b["run"] or b["run"] <= a["run"]:
				continue
			var t := inverse_lerp(a["run"], b["run"], run)
			var pos: Vector3 = a["pos"].lerp(b["pos"], t)
			var dir: Vector3 = a["pos"].direction_to(b["pos"])
			return {"id": id, "run": run, "pos": pos, "dir": dir, "free": (a if t < 0.5 else b)["free"]}
	push_error("water: 폭포 %s를 찾을 수 없다" % id)
	return {}


## 이름 있는 자리. kind를 주면 그것만 준다. 두 구간에 걸친 자리는 parts가 둘이다.
## pool 소, plunge 폭포 소, ford 길이 건너는 여울, join 합류, riffle 물살이 부서지는 여울목(id가 없다)
func zones(kind := "") -> Array[Dictionary]:
	return _zones.filter(func(zone: Dictionary) -> bool: return kind == "" or zone["kind"] == kind)


# 물의 면 --------------------------------------------------------------------

## p를 덮은 물의 [수면, 조각의 번호, 하류 쪽 비율, 왼쪽 비율]. 없으면 빈 것이다.
## 두 물이 겹친 데서는 제 물가에서 먼 쪽이 더 큰 몫을 갖는다. 물가에서는 몫이 0이라 어느 물가를 넘어도 수면이 끊기지 않는다.
func _cover(p: Vector2) -> Array:
	var out := []
	var total := 0.0
	var up := 0.0
	var most := 0.0
	for n: int in _quads.get(_tile(p), []):
		var t := _inside(p, _left[n], _right[n], _left[n + 1], _right[n + 1])
		if t == Vector2.INF:
			continue
		var share := minf(t.y, 1.0 - t.y) * lerpf(_broad[n], _broad[n + 1], t.x) + 1e-6
		total += share
		up += share * lerpf(_ups[n], _ups[n + 1], t.x)
		if share > most:
			most = share
			out = [0.0, n, t.x, t.y]
	if not out.is_empty():
		out[0] = up / total
	return out


## 조각 하나의 네 물가 점 안에 든 p의 (하류 쪽 비율, 왼쪽 비율). 밖이면 INF다. 앞의 왼쪽과 뒤의 오른쪽을 이은 대각선으로 나눈 두 삼각형이다.
static func _inside(p: Vector2, la: Vector2, ra: Vector2, lb: Vector2, rb: Vector2) -> Vector2:
	var w := _weights(p, la, ra, rb)
	if minf(w.x, minf(w.y, w.z)) >= -SLACK:
		return Vector2(clampf(w.z, 0.0, 1.0), clampf(w.x, 0.0, 1.0))
	w = _weights(p, la, rb, lb)
	if minf(w.x, minf(w.y, w.z)) >= -SLACK:
		return Vector2(clampf(1.0 - w.x, 0.0, 1.0), clampf(w.x + w.z, 0.0, 1.0))
	return Vector2.INF


static func _weights(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var area := (b - a).cross(c - a)
	if absf(area) < 1e-6:
		return -Vector3.ONE
	var v := (p - a).cross(c - a) / area
	var w := (b - a).cross(p - a) / area
	return Vector3(1.0 - v - w, v, w)


## at()이 주는 것. n번 단면에서 t만큼 내려간 자리의 값이다. across는 가운데가 0, 왼쪽 물가가 1이고 beyond는 물가를 벗어난 거리다.
func _answer(n: int, t: float, across: float, beyond: float, ground: float, up: float, wet: bool, shore: float) -> Dictionary:
	var a := _rows[n]
	var b := _rows[n + 1] if t > 0.0 else a
	return {"wet": wet, "reach": a["reach"], "run": lerpf(a["run"], b["run"], t), "side": across * (lerpf(a["width"], b["width"], t) * 0.5 + beyond),
		"surface": up, "ground": ground, "depth": up - ground if wet else 0.0, "dir": a["dir"].lerp(b["dir"], t).normalized(),
		"speed": lerpf(a["speed"], b["speed"], t), "kind": (a if t < 0.5 else b)["kind"], "shore": shore}


## 단면들을 이어 띠를 깔고 칸마다 적는다.
func _index() -> void:
	for id: String in _reaches:
		var cuts: Array = _cuts[id]
		var ends_in_water := _joins(id)
		_base[id] = _left.size()
		if _beside[id][0] == "":
			_caps.append(_left.size())
		for n: int in cuts.size():
			var cut: Cut = cuts[n]
			var k := _left.size()
			_left.append(cut.spot(cut.shore.y))
			_right.append(cut.spot(cut.shore.x))
			_ups.append(cut.up)
			_broad.append(0.0 if ends_in_water and n == cuts.size() - 1 else cut.shore.y - cut.shore.x)
			if n > 0:
				var box := Rect2(_left[k], Vector2.ZERO).expand(_right[k]).expand(_left[k - 1]).expand(_right[k - 1])
				_put(_quads, box.grow(FINE), k - 1)
				_put(_bins, box.grow(NEAR), k - 1)
		if _beside[id][1] == "" and not ends_in_water:
			_caps.append(_left.size() - 1)
	for id: String in _reaches:
		for n: int in _cuts[id].size():
			var k: int = _base[id] + n
			for line: PackedVector2Array in [_left, _right]:
				var from := 0
				var to := 10 if n + 1 < _cuts[id].size() else 0
				while from < to and _covered(id, line[k].lerp(line[k + 1], (from + 0.5) * 0.1)):
					from += 1
				while to > from and _covered(id, line[k].lerp(line[k + 1], (to - 0.5) * 0.1)):
					to -= 1
				_shore_a.append(line[k].lerp(line[k + 1], from * 0.1) if to > from else NOWHERE)
				_shore_b.append(line[k].lerp(line[k + 1], to * 0.1) if to > from else NOWHERE)


## 구간 id의 물가에 있는 p가 다른 구간의 물속인가.
func _covered(id: String, p: Vector2) -> bool:
	for n: int in _quads.get(_tile(p), []):
		if n >= _base[id] and n < _base[id] + _cuts[id].size():
			continue
		var t := _inside(p, _left[n], _right[n], _left[n + 1], _right[n + 1])
		if t != Vector2.INF and minf(t.y, 1.0 - t.y) * lerpf(_broad[n], _broad[n + 1], t.x) > 0.02 and _ground.height(p.x, p.y) < lerpf(_ups[n], _ups[n + 1], t.x):
			return true
	return false


static func _put(bins: Dictionary, box: Rect2, n: int) -> void:
	var low := _tile(box.position)
	var high := _tile(box.end)
	for iz: int in range(low.y, high.y + 1):
		for ix: int in range(low.x, high.x + 1):
			bins.get_or_add(Vector2i(ix, iz), []).append(n)


static func _tile(p: Vector2) -> Vector2i:
	return Vector2i((p / BIN).floor())


# 단면 ----------------------------------------------------------------------

## 구간마다 앞뒤 구간과 폭포를 적는다.
func _link() -> void:
	for river: Dictionary in _plan["rivers"]:
		var ids: Array = river["reaches"]
		for n: int in ids.size():
			_reaches[ids[n]] = {"id": ids[n], "river": river["id"], "up": [], "down": ids[n + 1] if n + 1 < ids.size() else river["into"],
				"fall": "", "meets": 0.0, "length": 0.0}
			_beside[ids[n]] = ["", ""]
	for id: String in _reaches:
		if _reaches[id]["down"] != "":
			_reaches[_reaches[id]["down"]]["up"].append(id)
	for fall: Dictionary in _plan["falls"]:
		_reaches[fall["from"]]["fall"] = fall["id"]
	for river: Dictionary in _plan["rivers"]:
		var ids: Array = river["reaches"]
		for n: int in range(1, ids.size()):
			if _reaches[ids[n - 1]]["fall"] == "":
				_beside[ids[n - 1]][1] = ids[n]
				_beside[ids[n]][0] = ids[n - 1]


## 떨어지지 않고 다른 강의 물로 드는 구간인가.
func _joins(id: String) -> bool:
	return _reaches[id]["down"] != "" and _reaches[id]["fall"] == "" and _beside[id][1] == ""


## 구간의 중심선. 떨어진 물을 받는 구간은 벼랑이나 턱의 발치에서 시작하고(그동안 run은 음수다), 받아 줄 물이 없으면 맵 끝까지 간다.
func _trace(id: String, floors: Dictionary) -> Array[PackedFloat32Array]:
	var out := Ground.trace(floors[id]["pts"], STEP)
	for fall: Dictionary in _plan["falls"]:
		if fall["to"] == id:
			var first := out[0]
			var from := Vector2(first[0], first[2])
			var hit := _axis(fall, floors)
			var foot: Vector2 = hit[1]
			if fall["wall"] != "":
				# 기준선과 실제 암벽 발치는 다르다. 소가 벽의 바닥까지 차도록 마지막 지면 표본을 포함한다.
				var wall: RefCounted = _walls[fall["wall"]]
				var toe := _flat(wall.point(hit[0], _ground.height(foot.x, foot.y)))
				var away := from.direction_to(foot)
				foot += away * (maxf(0.0, (toe - foot).dot(away)) + FINE * 0.5)
			for k: int in range(1, ceili(from.distance_to(foot) / STEP) + 1):
				var p := from.move_toward(foot, k * STEP)
				if _ground.height(p.x, p.y) > _ground.height(from.x, from.y) + 0.1:  # 턱의 비탈이다
					break
				out.push_front(_moved(first, p, -from.distance_to(p)))
	if _reaches[id]["down"] == "" and not id in _plan.get("sinks", []):  # 땅속으로 스미는 물은 적은 자리에서 그친다
		var last := out[-1]
		var from := Vector2(last[0], last[2])
		var way := (from - Vector2(out[-2][0], out[-2][2])).normalized()
		var long := INF
		for axis: int in 2:
			if way[axis] != 0.0:
				long = minf(long, ((_bounds.end if way[axis] > 0.0 else _bounds.position)[axis] - from[axis]) / way[axis])
		for k: int in range(1, ceili(long / STEP) + 1):
			var more := minf(k * STEP, long)
			out.append(_moved(last, from + way * more, last[3] + more))
	return out


static func _moved(row: PackedFloat32Array, p: Vector2, run: float) -> PackedFloat32Array:
	var out := row.duplicate()
	out[0] = p.x
	out[2] = p.y
	out[3] = run
	return out


## 이음매에서는 앞뒤 구간의 이웃한 점으로 방향을 잡는다. 그래서 두 구간이 같은 단면을 갖는다.
func _slice(id: String, floors: Dictionary) -> Array:
	var deeps: Array[PackedFloat32Array] = []
	for pool: Dictionary in _plan["pools"]:
		if pool["on"] == id:
			deeps.append_array(Ground.trace(floors[pool["id"]]["pts"], 0.5))
	var rows: Array = _lines[id]
	var before: Variant = _lines[_beside[id][0]][-2] if _beside[id][0] != "" else rows[0]
	var after: Variant = _lines[_beside[id][1]][1] if _beside[id][1] != "" else rows[-1]
	var out: Array = []
	for n: int in rows.size():
		var a: PackedFloat32Array = rows[n - 1] if n > 0 else before
		var b: PackedFloat32Array = rows[n + 1] if n + 1 < rows.size() else after
		var cut := Cut.new()
		cut.at = Vector2(rows[n][0], rows[n][2])
		cut.axis = cut.at
		cut.way = Vector2(b[0] - a[0], b[2] - a[2]).normalized()
		cut.run = rows[n][3]
		cut.rim = Vector2(-rows[n][5], rows[n][4])
		for deep: PackedFloat32Array in deeps:  # 소는 물길보다 넓다
			var v := Vector2(deep[0], deep[2]) - cut.at
			if absf(v.dot(cut.way)) < 0.6 and v.length() < NEAR:
				var side := v.dot(Vector2(cut.way.y, -cut.way.x))
				cut.rim = Vector2(minf(cut.rim.x, side - deep[5]), maxf(cut.rim.y, side + deep[4]))
		_read(cut)
		out.append(cut)
	return out


## 단면을 따라 지면을 읽고 물길 안에서 가장 낮은 표본을 찾는다.
func _read(cut: Cut) -> void:
	cut.area = 0.0  # 경사를 다시 읽었으므로 앞 수위와 같아도 양안을 다시 구한다.
	var first := floori((cut.rim.x - BRIM) / FINE)
	var last := ceili((cut.rim.y + BRIM) / FINE)
	cut.from = first * FINE
	cut.ys.clear()
	cut.bed = INF
	for k: int in range(first, last + 1):
		var p := cut.spot(k * FINE).clamp(_bounds.position, _bounds.end)
		var y: float = _ground.height(p.x, p.y)
		if y < cut.bed and k * FINE >= cut.rim.x - 0.001 and k * FINE <= cut.rim.y + 0.001:
			cut.bed = y
			cut.seat = cut.ys.size()
		cut.ys.append(y)


## 골바닥의 기울기를 잰다. 달라진 단면은 수심도 다시 셈하게 한다.
func _level(id: String) -> void:
	for n: int in _cuts[id].size():
		var cut: Cut = _cuts[id][n]
		var grade := _grade(_cuts[id], n)
		if cut.grade != grade:
			cut.grade = grade
			cut.flow = 0.0


## 비탈을 가로질러 물이 흐르지 않는 데에 놓인 단면들을 앞 단면의 골바닥에서 이어지는 내리막 위로 옮긴다. 내리막이 제자리에 놓인 단면과
## 다시 만나는 데까지다. run은 바꾸지 않는다. 옮긴 것이 있으면 참이다.
func _follow(id: String) -> bool:
	var cuts: Array = _cuts[id]
	var out := false
	var n := 1
	while n < cuts.size() - 1:
		var before: Cut = cuts[n - 1]
		if _strays(before, cuts[n]):
			var line := _descend(before.low(), TRAIL)
			var m := n
			var long := -1.0
			while long < 0.0 and m + 1 < cuts.size() and cuts[m + 1].run - before.run < TRAIL:
				m += 1
				if not cuts[m].spills():
					long = _hits(line, cuts[m])
			if long > 0.0:
				for k: int in range(n, m):
					_lay(cuts[k], line, long * (cuts[k].run - before.run) / (cuts[m].run - before.run), cuts[k - 1], cuts[m])
				n = m
				out = true
		n += 1
	return out


## 비탈을 가로지른 단면 가운데 물가가 땅에 닿지 않거나, 앞 단면의 물에서 옆으로 어긋나 끊긴 것. 물이 고여 양쪽 땅에 닿은 소의 단면은 아니다.
func _strays(a: Cut, b: Cut) -> bool:
	return b.adrift() and (b.spills() or (minf(a.shore.y, b.shore.y) - maxf(a.shore.x, b.shore.x) < FINE and _ledge(a, b) > 0.0))


## p에서 실제 지면이 가장 가파르게 낮아지는 쪽으로 FINE씩 long까지 내려간 줄. 웅덩이에 닿으면 그친다.
func _descend(p: Vector2, long: float) -> PackedVector2Array:
	var out := PackedVector2Array([p])
	var low: float = _ground.height(p.x, p.y)
	while out.size() * FINE < long:
		var next := p
		for k: int in 32:
			var q := p + Vector2.from_angle(k * TAU / 32.0) * FINE
			var y: float = _ground.height(q.x, q.y)
			if y < low:
				low = y
				next = q
		if next == p:
			break
		p = next
		out.append(p)
	return out


## _descend()의 줄이 단면을 물길의 폭 안에서 지나는 데까지의 길이. 지나지 않으면 음수다.
static func _hits(line: PackedVector2Array, cut: Cut) -> float:
	for n: int in line.size() - 1:
		var hit: Variant = Geometry2D.segment_intersects_segment(line[n], line[n + 1], cut.spot(cut.rim.x), cut.spot(cut.rim.y))
		if hit != null:
			return n * FINE + line[n].distance_to(hit)
	return -1.0


static func _along(line: PackedVector2Array, long: float) -> Vector2:
	var k := clampf(long / FINE, 0.0, line.size() - 1.001)
	return line[int(k)].lerp(line[int(k) + 1], k - int(k))


## 단면을 내리막의 long인 자리에 직각으로 놓는다. 폭은 적은 폭 안에서 지면이 그 자리보다 SEEP 넘게 낮아지거나 앞뒤의 단면을 넘기 전까지다.
func _lay(cut: Cut, line: PackedVector2Array, long: float, before: Cut, after: Cut) -> void:
	cut.at = _along(line, long)
	cut.way = (_along(line, long + LEAN) - _along(line, long - LEAN)).normalized()
	cut.flow = 0.0
	var low: float = _ground.height(cut.at.x, cut.at.y) - SEEP
	var ends := Vector2(-FINE, FINE)
	for way: int in [-1, 1]:
		var side := FINE * 2.0
		while side <= (cut.rim.y if way > 0 else -cut.rim.x):
			var p := cut.spot(way * side)
			if _ground.height(p.x, p.y) < low or (p - before.at).dot(before.way) < FINE or (after != null and (p - after.at).dot(after.way) > -FINE):
				break
			if way > 0:
				ends.y = side
			else:
				ends.x = -side
			side += FINE
	cut.rim = ends
	_read(cut)
	cut.close(roundi((ends.x - cut.from) / FINE), -1)
	cut.close(roundi((ends.y - cut.from) / FINE), 1)


func _nearest(id: String, p: Vector2) -> Cut:
	var out: Cut = _cuts[id][0]
	for cut: Cut in _cuts[id]:
		if cut.at.distance_squared_to(p) < out.at.distance_squared_to(p):
			out = cut
	return out


## 지류는 적은 선의 끝(본류의 가운데)보다 먼저 본류의 물에 든다. 끝까지 이어서 비탈을 가로지른 단면들을 실제 내리막 위로 옮기고,
## 본류를 한 번 채워 골바닥이 처음 잠기는 단면을 찾아 그 아래의 단면은 버린다.
## 본류는 거기서부터 지류의 유량을 더해 다시 채운다.
func _meet(id: String, into: String) -> void:
	var cuts: Array = _cuts[id]
	_reaches[id]["meets"] = _nearest(into, cuts[-1].at).run
	if not _joins(id):
		return
	var first := cuts.size()
	while first > 1 and cuts[first - 1].adrift():
		first -= 1
	var line := _descend(cuts[first - 1].low(), cuts[-1].run - cuts[first - 1].run + LEAN)
	for n: int in range(first, cuts.size()):
		_lay(cuts[n], line, cuts[n].run - cuts[first - 1].run, cuts[n - 1], null)
	_fill(into)
	for n: int in range(first - 1, cuts.size()):
		if _over(into, cuts[n].low()) - cuts[n].bed >= LEAST:
			cuts.resize(n + 1)
			break
	_level(id)
	_reaches[id]["meets"] = _nearest(into, cuts[-1].low()).run
	for cut: Cut in _cuts[into]:
		cut.up = -INF


## 구간 id의 물이 p에서 서는 높이. 띠 밖이면 -INF다. _index() 전에 쓰므로 가까운 단면만 본다.
func _over(id: String, p: Vector2) -> float:
	var cuts: Array = _cuts[id]
	var mid := cuts.find(_nearest(id, p))
	for n: int in range(maxi(mid - 6, 0), mini(mid + 6, cuts.size() - 1)):
		var a: Cut = cuts[n]
		var b: Cut = cuts[n + 1]
		var t := _inside(p, a.spot(a.shore.y), a.spot(a.shore.x), b.spot(b.shore.y), b.spot(b.shore.x))
		if t != Vector2.INF:
			return lerpf(a.up, b.up, t.x)
	return -INF


## 물을 받는 구간부터 정하고, 그 수면에서 거슬러 오른다. 폭포의 위쪽은 아래쪽과 이어지지 않는다.
func _fill(id: String) -> void:
	var cuts: Array = _cuts[id]
	var end: Cut = cuts[-1]
	if end.up > -INF:
		return
	if _beside[id][1] != "":
		_fill(_beside[id][1])
		end.follow(_cuts[_beside[id][1]][0])
	elif _joins(id):
		_fill(_reaches[id]["down"])
		_enter(id, _reaches[id]["down"])
	_rise(id)
	if _follow(id):
		_level(id)
		_rise(id)
	# 새 단면과 수위가 변한 이웃만 다시 검사한다. 합류 상대는 이미 채워졌고 이 루프에서 바뀌지 않는다.
	var settled := {}
	while _mend(id, settled):
		_rise(id)


## 끝에서 거슬러 오르며 수면을 정한다. 하류의 물이 정한 끝 단면은 그대로 둔다.
func _rise(id: String) -> void:
	var cuts: Array = _cuts[id]
	var end: Cut = cuts[-1]
	var given: bool = _beside[id][1] != "" or _joins(id)
	var up := end.up if given else -INF
	for n: int in range(cuts.size() - (2 if given else 1), -1, -1):
		var cut: Cut = cuts[n]
		var flow := _flow(id, cut.run)
		if cut.flow != flow:
			cut.flow = flow
			cut.thin = _thin(cut, cut.grade)
		if n + 1 < cuts.size():
			up += TILT * (cuts[n + 1].run - cut.run)
		up = maxf(up, cut.bed + cut.thin)
		if cut.up == up and cut.area > 0.0:
			continue
		cut.up = up
		cut.shore = _touch(cut)
		cut.area = cut.fill(up, cut.shore).x
	if _joins(id):  # 본류의 물속에는 둑이 없으므로 앞 단면의 폭 그대로 든다
		var side := end.from + end.seat * FINE
		end.shore = Vector2(minf(cuts[-2].shore.x, side - FINE), maxf(cuts[-2].shore.y, side + FINE))
		end.area = end.fill(end.up, end.shore).x


## 수면이 실제 지면에 닿는 물가. 표본 사이의 꺾인 지면까지 맞추어 물가가 둑에서 뜨거나 묻히지 않게 한다. 둑이 없는 끝은 그대로다.
func _touch(cut: Cut) -> Vector2:
	var out := cut.brink(cut.up)
	for axis: int in 2:
		var way := 1 if axis == 1 else -1
		var k := (out[axis] - cut.from) / FINE
		var low := floorf(k) if way > 0 else ceilf(k)  # 물에 잠긴 표본
		if low + way < 0 or low + way >= cut.ys.size() or cut.ys[int(low)] >= cut.up or cut.ys[int(low) + way] < cut.up or cut.ys[int(low) + way] > cut.up + 50.0:
			continue
		var wet := cut.from + low * FINE
		var dry := wet + way * FINE
		for n: int in 6:
			var mid := (wet + dry) * 0.5
			var p := cut.spot(mid)
			if _ground.height(p.x, p.y) < cut.up:
				wet = mid
			else:
				dry = mid
		out[axis] = wet
	return out


## 이웃한 두 단면의 골바닥을 이은 줄이나 물의 가운데를 이은 줄에서 지면이 드러나면 가장 드러난 자리에 단면을 더 놓는다. 놓은 것이 있으면 참이다.
## 턱마루의 단면은 제 수심을 가지므로 물이 턱을 타고 넘고, 턱이 상류의 골바닥보다 높으면 상류의 물이 턱까지 찬다.
## 두 단면의 물가를 이은 줄이 땅에서 뜬 데에도 단면을 놓는다. 그 단면은 제 수면에서 둑을 다시 찾는다.
func _mend(id: String, settled: Dictionary) -> bool:
	var cuts: Array = _cuts[id]
	var out := false
	for n: int in range(cuts.size() - 2, -1, -1):
		var a: Cut = cuts[n]
		var b: Cut = cuts[n + 1]
		var check: Array = settled.get(a, [])
		if not check.is_empty() and check[0] == b and check[1] == a.up and check[2] == b.up:
			continue
		var at := _ledge(a, b)
		if at == 0.0:
			# 실제 내리막에 맞춘 지류를 다시 가로지르면 단면끼리 교차해 수면이 튄다.
			if _joins(id) and (a.at != a.axis or b.at != b.axis):
				continue
			at = _gape(id, a, b)
			if at == 0.0 or b.run - a.run < CLOSEST * 2.0:
				settled[a] = [b, a.up, b.up]
				continue
		elif b.run - a.run < FINE:  # 더 나눌 수 없는 턱이면 상류의 물이 그만큼 더 찬다
			out = true
			a.thin += SEEP
			continue
		out = true
		at = clampf(at, FINE * 0.4 / (b.run - a.run), 1.0 - FINE * 0.4 / (b.run - a.run))
		var cut := Cut.new()
		cut.at = a.at.lerp(b.at, at)
		cut.axis = a.axis.lerp(b.axis, at)
		cut.way = a.way.lerp(b.way, at).normalized()
		cut.run = lerpf(a.run, b.run, at)
		cut.rim = a.rim.lerp(b.rim, at)
		cut.grade = lerpf(a.grade, b.grade, at)
		_read(cut)
		if _joins(id):
			_shut(cut, _reaches[id]["down"])
		cuts.insert(n + 1, cut)
	return out


## 두 단면의 골바닥을 이은 줄과 물의 가운데를 이은 줄에서 물이 가장 얕은 자리. a에서 b로 가는 비율이고, 모두 SEEP보다 깊으면 0이다.
func _ledge(a: Cut, b: Cut) -> float:
	var least := SEEP
	var out := 0.0
	for ends: Array in [[a.low(), b.low()], [a.middle(), b.middle()]]:
		for k: int in range(1, 10):
			var p: Vector2 = ends[0].lerp(ends[1], k * 0.1)
			var deep: float = lerpf(a.up, b.up, k * 0.1) - _ground.height(p.x, p.y)
			if deep < least:
				least = deep
				out = k * 0.1
	return out


## 두 단면의 물가를 이은 줄에서 바로 밖의 마른 땅이 수면보다 가장 낮은 자리. a에서 b로 가는 비율이고, 모두 HANG보다 덜 낮으면 0이다.
## 지류의 물가가 본류의 물에 덮인 데는 물가가 아니므로 뺀다.
func _gape(id: String, a: Cut, b: Cut) -> float:
	var most := HANG
	var out := 0.0
	for left: bool in [false, true]:
		var from := a.spot(a.shore.y if left else a.shore.x)
		var to := b.spot(b.shore.y if left else b.shore.x)
		var beyond := (to - from).orthogonal().normalized() * BESIDE
		if beyond.dot(a.middle() + b.middle() - from - to) > 0.0:
			beyond = -beyond
		for k: int in range(1, 10):
			var p := from.lerp(to, k * 0.1) + beyond
			var y: float = _ground.height(p.x, p.y)
			var hang := lerpf(a.up, b.up, k * 0.1) - y
			if hang > most and not (_joins(id) and _over(_reaches[id]["down"], p) > y):
				most = hang
				out = k * 0.1
	return out


## 지류의 끝 단면은 본류의 물속에 있고 수면이 본류와 같다. 그 앞의 단면들은 본류의 물가를 조금 지난 데서 그친다.
func _enter(id: String, into: String) -> void:
	var cuts: Array = _cuts[id]
	var end: Cut = cuts[-1]
	end.flow = _flow(id, end.run)
	end.up = _over(into, end.low())
	if end.up == -INF:
		end.up = _nearest(into, end.at).up
	for n: int in range(maxi(cuts.size() - 12, 0), cuts.size() - 1):
		_shut(cuts[n], into)


func _shut(cut: Cut, into: String) -> void:
	for way: int in [-1, 1]:
		var k := cut.seat + way * 2
		var last := roundi(((cut.rim.y if way > 0 else cut.rim.x) + way * 0.5 - cut.from) / FINE)
		while (last - k) * way > 0 and cut.ys[k] < cut.bed + 1.0 and _over(into, cut.spot(cut.from + k * FINE)) <= cut.ys[k]:
			k += way
		if (last - k) * way > 0 and cut.ys[k] < cut.bed + 1.0:
			cut.close(k, way)


func _flow(id: String, run: float) -> float:
	var ends: Array = _plan["flows"][id]
	var out := lerpf(ends[0], ends[1], maxf(run, 0.0) / _lines[id][-1][3])
	for other: String in _reaches[id]["up"]:
		if _reaches[other]["river"] != _reaches[id]["river"] and run >= _reaches[other]["meets"]:
			out += _flow(other, _lines[other][-1][3])
	return out


## 여기부터 LOOK만큼 내려가는 동안의 기울기. 구간의 끝에서는 마지막 LOOK을 쓴다.
static func _grade(cuts: Array, n: int) -> float:
	var last := cuts.size() - 1
	var a := n
	while a > 0 and cuts[last].run - cuts[a].run < LOOK:
		a -= 1
	var b := a
	while b < last and cuts[b].run - cuts[a].run < LOOK:
		b += 1
	return clampf((cuts[a].bed - cuts[b].bed) / (cuts[b].run - cuts[a].run), GRADE.x, GRADE.y)


## 매닝 식으로 cut.flow가 흐르는 가장 얕은 수심.
static func _thin(cut: Cut, grade: float) -> float:
	var low := 0.0
	var high := 1.5
	for k: int in 14:
		var mid := (low + high) * 0.5
		var water := cut.fill(cut.bed + mid, cut.brink(cut.bed + mid))
		var carried := water.x * pow(water.x / maxf(water.y, 0.001), 2.0 / 3.0) * sqrt(grade) / ROUGH
		if carried < cut.flow:
			low = mid
		else:
			high = mid
	return maxf(high, LEAST)


# 이름 있는 자리 --------------------------------------------------------------

func _lay_zones(floors: Dictionary) -> void:
	for fall: Dictionary in _plan["falls"]:
		if fall["pool"] != "":
			_zones.append(_zone(fall["pool"], fall["name"] + " 소", "plunge", [_held(fall["to"], 0)]))
	for pool: Dictionary in _plan["pools"]:
		var pts: Array = floors[pool["id"]]["pts"]
		var mid: Array = pts[pts.size() >> 1]
		var n: int = _cuts[pool["on"]].find(_nearest(pool["on"], Vector2(mid[0], mid[2])))
		_zones.append(_zone(pool["id"], pool["name"], "pool", [_held(pool["on"], n)]))
	for ford: Dictionary in _plan["fords"]:
		var path := Ground.trace(floors[ford["path"]]["pts"], 0.5)
		var parts: Array = []
		for on: String in ford["on"]:
			parts.append(_crossed(on, path))
		_zones.append(_zone(ford["id"], ford["name"], "ford", parts))
		_zones[-1]["path"] = ford["path"]
	for river: Dictionary in _plan["rivers"]:
		if river["into"] != "":
			var last: Dictionary = _reaches[river["reaches"][-1]]
			_zones.append(_zone(river["join"], river["name"] + " 합류", "join", [[river["into"], last["meets"] - 3.0, last["meets"] + 3.0],
					[last["id"], last["length"] - 3.0, last["length"]]]))
	for id: String in _reaches:
		var runs := PackedFloat64Array()
		for cut: Cut in _cuts[id]:
			var white := _froude(cut) >= WHITE
			if white:
				runs.append(cut.run)
			if not runs.is_empty() and (not white or cut == _cuts[id][-1]):
				if runs[-1] - runs[0] >= 3.0:
					_zones.append(_zone("", "", "riffle", [[id, runs[0], runs[-1]]]))
				runs.clear()


## n번째 단면에서 앞뒤로, 하류의 목이 붙든 물이 이어지는 데까지. [구간 id, 처음, 끝]
func _held(on: String, n: int) -> Array:
	var cuts: Array = _cuts[on]
	var a := n
	while a > 0 and cuts[a - 1].up - cuts[a - 1].bed > cuts[a - 1].thin + HELD:
		a -= 1
	var b := n
	while b < cuts.size() - 1 and cuts[b + 1].up - cuts[b + 1].bed > cuts[b + 1].thin + HELD:
		b += 1
	return [on, cuts[a].run, cuts[b].run]


## 길이 물길을 지나는 자리에서 앞뒤로, 물길의 가운데가 길의 폭 안에 든 데까지. [구간 id, 처음, 끝]
func _crossed(on: String, path: Array[PackedFloat32Array]) -> Array:
	var cuts: Array = _cuts[on]
	var inside := {}  # 가운데가 길의 폭 안에 든 단면
	var mid := 0  # 길의 가운데에 가장 가까운 단면
	var best := INF
	for n: int in path.size():
		var p := Vector2(path[n][0], path[n][2])
		var a := path[maxi(n - 1, 0)]
		var b := path[mini(n + 1, path.size() - 1)]
		var way := Vector2(b[0] - a[0], b[2] - a[2]).normalized()
		for k: int in _bins.get(_tile(p), []):
			var first: int = k - _base[on]
			if first < 0 or first >= cuts.size() - 1:
				continue
			for m: int in [first, first + 1]:
				var v: Vector2 = cuts[m].at - p
				if v.length() < best:
					best = v.length()
					mid = m
				var side := -way.cross(v)
				if absf(v.dot(way)) <= 0.3 and side <= path[n][4] and -side <= path[n][5]:
					inside[m] = true
	var from := mid
	while inside.has(from - 1):
		from -= 1
	var to := mid
	while inside.has(to + 1):
		to += 1
	return [on, cuts[from].run, cuts[to].run]


## 여울을 길의 가운데로 건널 때 젖는 길이(across)와 가장 깊은 곳(wade)을 적는다.
func _wade(ford: Dictionary, path: Array[PackedFloat32Array]) -> void:
	var from := INF
	var to := -INF
	ford["wade"] = 0.0
	for step: PackedFloat32Array in path:
		var here := at(step[0], step[2])
		if here.is_empty() or not here["wet"]:
			continue
		for part: Dictionary in ford["parts"]:
			if part["reach"] == here["reach"] and here["run"] >= part["from"] - STEP and here["run"] <= part["to"] + STEP:
				from = minf(from, step[3])
				to = maxf(to, step[3])
				ford["wade"] = maxf(ford["wade"], here["depth"])
	ford["across"] = maxf(to - from, 0.0)


## spans는 [구간 id, 처음, 끝]의 목록이다. outline은 왼쪽 물가를 내려갔다가 오른쪽 물가로 돌아오는 다각형이다.
func _zone(id: String, title: String, kind: String, spans: Array) -> Dictionary:
	var parts: Array[Dictionary] = []
	var deepest: Cut = null
	var wide := 0.0
	for span: Array in spans:
		var lefts := PackedVector2Array()
		var rights := PackedVector2Array()
		for cut: Cut in _cuts[span[0]]:
			if cut.run < span[1] - 0.01 or cut.run > span[2] + 0.01:
				continue
			lefts.append(cut.spot(cut.shore.y))
			rights.append(cut.spot(cut.shore.x))
			wide = maxf(wide, cut.shore.y - cut.shore.x)
			if deepest == null or cut.up - cut.bed > deepest.up - deepest.bed:
				deepest = cut
		rights.reverse()
		parts.append({"reach": span[0], "from": span[1], "to": span[2], "outline": lefts + rights})
	var low := deepest.low()
	return {"id": id, "name": title, "kind": kind, "parts": parts, "depth": deepest.up - deepest.bed, "width": wide, "center": Vector3(low.x, deepest.up, low.y)}


## 프루드 수. 1을 넘으면 물살이 물결보다 빨라 수면이 부서진다.
static func _froude(cut: Cut) -> float:
	return cut.flow / cut.area / sqrt(9.81 * cut.area / (cut.shore.y - cut.shore.x))


# 내보내기 -------------------------------------------------------------------

func _lay_sections(id: String) -> void:
	var cuts: Array = _cuts[id]
	var out: Array[Dictionary] = []
	for n: int in cuts.size():
		var cut: Cut = cuts[n]
		var a: Cut = cuts[maxi(n - 1, 0)]
		var b: Cut = cuts[mini(n + 1, cuts.size() - 1)]
		var fall := (a.up - b.up) / maxf(b.run - a.run, 0.01)
		var left := cut.spot(cut.shore.y)
		var right := cut.spot(cut.shore.x)
		var mid := (left + right) * 0.5
		var low := cut.low()
		out.append({"reach": id, "run": cut.run, "center": Vector3(mid.x, cut.up, mid.y), "bed": Vector3(low.x, cut.bed, low.y),
			"axis": Vector3(cut.axis.x, _ground.height(cut.axis.x, cut.axis.y), cut.axis.y),
			"left": Vector3(left.x, minf(cut.up, cut.level(cut.shore.y)), left.y), "right": Vector3(right.x, minf(cut.up, cut.level(cut.shore.x)), right.y),
			"surface": cut.up, "depth": cut.up - cut.bed, "width": cut.shore.y - cut.shore.x, "slope": fall,
			"dir": Vector3(cut.way.x, -fall, cut.way.y).normalized(), "flow": cut.flow, "speed": cut.flow / maxf(cut.area, 0.001),
			"froude": _froude(cut), "kind": _kind(id, cut)})
		out[-1].make_read_only()
	out.make_read_only()
	_sections[id] = out
	_rows.append_array(out)


## 이름 있는 자리면 그 갈래, 아니면 유량으로 나눈 갈래다. rill 실개천, brook 발목 깊이의 냇물, main 계곡 물길.
## 겹치면 _zones에 먼저 적은 쪽(소, 여울, 합류의 순서)이다. riffle은 수면의 상태라 갈래로 치지 않는다.
func _kind(id: String, cut: Cut) -> String:
	for zone: Dictionary in _zones:
		for part: Dictionary in zone["parts"]:
			if zone["kind"] != "riffle" and part["reach"] == id and cut.run >= part["from"] - 0.01 and cut.run <= part["to"] + 0.01:
				return zone["kind"]
	return "rill" if cut.flow < SMALL else ("brook" if cut.flow < LARGE else "main")


static func _between(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := (a if t < 0.5 else b).duplicate()
	for key: String in ["run", "center", "bed", "axis", "left", "right", "surface", "depth", "width", "slope", "dir", "flow", "speed", "froude"]:
		out[key] = lerp(a[key], b[key], t)
	out["dir"] = out["dir"].normalized()
	return out


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# 폭포 ----------------------------------------------------------------------

func _lay_falls(floors: Dictionary) -> void:
	for fall: Dictionary in _plan["falls"]:
		var top: Dictionary = _sections[fall["from"]][-1]
		var foot: Dictionary = _sections[fall["to"]][0]
		var axis: float = _axis(fall, floors)[0]
		var line := _face(fall, top, foot, axis) if fall["wall"] != "" else _slide(top, foot)
		var length := 0.0
		for n: int in line.size():
			if n > 0:
				length += line[n - 1]["pos"].distance_to(line[n]["pos"])
			line[n]["run"] = length
		_falls.append({"id": fall["id"], "name": fall["name"], "from": fall["from"], "to": fall["to"], "wall": fall["wall"], "pool": fall["pool"],
			"axis": axis, "length": length, "top": line[0]["pos"], "foot": line[-1]["pos"], "drop": top["surface"] - line[-1]["pos"].y, "width": top["width"], "line": line})
		var box := Rect2(_flat(line[0]["pos"]), Vector2.ZERO)
		for spot: Dictionary in line:
			box = box.expand(_flat(spot["pos"]))
		_boxes.append(box.grow(top["width"] * 0.5))


## 폭포가 벽 선을 지나는 자리. [벽 선을 따라간 거리, 그 점]. 위 물길의 끝과 아래 물길의 처음을 이은 선이 벽과 만나는 데다.
## 벽이 없는 턱이면 위 물길의 끝이다.
func _axis(fall: Dictionary, floors: Dictionary) -> Array:
	var from: Array = floors[fall["from"]]["pts"][-1]
	var to: Array = floors[fall["to"]]["pts"][0]
	if fall["wall"] == "":
		return [0.0, Vector2(from[0], from[2])]
	var line: Array = _wall_rows[fall["wall"]]["line"]
	var u := 0.0
	for n: int in line.size() - 1:
		var a := Vector2(line[n][0], line[n][1])
		var b := Vector2(line[n + 1][0], line[n + 1][1])
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(from[0], from[2]), Vector2(to[0], to[2]), a, b)
		if hit != null:
			return [u + a.distance_to(hit), hit]
		u += a.distance_to(b)
	push_error("water: %s의 두 물길 사이에 벽 %s가 없다" % [fall["id"], fall["wall"]])
	return [0.0, Vector2(to[0], to[2])]


## p 위를 n번째 폭포가 지나면 at()이 줄 값, 아니면 빈 것.
func _falling(n: int, p: Vector2) -> Dictionary:
	if not _boxes[n].has_point(p):
		return {}
	var fall := _falls[n]
	var last: Dictionary = _sections[fall["from"]][-1]
	for k: int in range(1, fall["line"].size()):
		var a: Vector3 = fall["line"][k - 1]["pos"]
		var b: Vector3 = fall["line"][k]["pos"]
		var q := Geometry2D.get_closest_point_to_segment(p, _flat(a), _flat(b))
		var gap: float = p.distance_to(q) - fall["width"] * 0.5
		if gap <= 0.0 and _flat(a).distance_to(_flat(b)) > 0.05:
			var up := lerpf(a.y, b.y, q.distance_to(_flat(a)) / _flat(a).distance_to(_flat(b)))
			return {"wet": true, "reach": fall["from"], "run": last["run"], "side": 0.0, "surface": up, "ground": _ground.height(p.x, p.y), "depth": LEAST, "fall": fall["id"],
				"dir": (b - a).normalized(), "speed": last["speed"], "kind": "fall", "shore": gap}
	return {}


## 벽이 없는 턱. 두 물길의 끝을 잇는 지면 위를 점점 얇아지며 미끄러진다.
func _slide(top: Dictionary, foot: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var count := ceili(_flat(top["bed"]).distance_to(_flat(foot["bed"])) / 0.5)
	for k: int in count + 1:
		var p := _flat(top["bed"]).lerp(_flat(foot["bed"]), float(k) / count)
		var y: float = _ground.height(p.x, p.y) + lerpf(top["depth"], LEAST, float(k) / count)
		out.append({"pos": Vector3(p.x, maxf(y, foot["surface"]), p.y), "free": false, "wet": []})
	return out


## 벽을 타는 폭포. 물길이 끝난 자리에서 벼랑 끝까지, 젖은 면, 그 사이의 허공을 차례로 지나 아래 물에 닿는다.
## wet은 그 높이에서 젖은 면의 두 끝이다. 벽을 마주 보고 왼쪽부터 적는다. 물줄기의 폭이 아니라 손이 안 붙는 바위의 폭이다.
func _face(fall: Dictionary, top: Dictionary, foot: Dictionary, axis: float) -> Array[Dictionary]:
	var wall: RefCounted = _walls[fall["wall"]]
	# 굽이에서 단면이 겹치면 가운데 수면이 단면 설계값과 조금 다르다.
	var lip: Vector3 = top["center"]
	var inlet := _cover(_flat(lip))
	if not inlet.is_empty():
		lip.y = inlet[0]
	var out: Array[Dictionary] = [{"pos": lip, "free": false, "wet": []}]
	var y: float = lip.y
	while y > foot["surface"]:
		var span := _span(_wall_rows[fall["wall"]]["slick"], y, axis)
		if span != Vector2.INF:
			out.append({"pos": wall.point(axis, y), "free": false, "wet": [wall.point(span.x, y), wall.point(span.y, y)]})
		else:
			out.append({"pos": wall.point(axis, y), "free": true, "wet": []})
		y -= 1.0
	# 기울어진 벽의 발치가 첫 단면보다 상류에 있으면 at()은 머리 위의 물을 먼저 만난다.
	# 실제 소 안에서 닿는 첫 위치를 찾는다. 급경사에서도 낙수와 수면은 같은 점을 공유한다.
	var toe: Vector3 = wall.point(axis, foot["surface"])
	var low: Vector3 = foot["center"]
	var steps := maxi(1, ceili(toe.distance_to(low) / 0.05))
	for n: int in steps + 1:
		var pos := toe.lerp(low, float(n) / steps)
		var pool := _cover(_flat(pos))
		if pool.is_empty() or pool[0] <= _ground.height(pos.x, pos.z) or _rows[pool[1]]["reach"] != foot["reach"]:
			continue
		pos.y = pool[0]
		out.append({"pos": pos, "free": false, "wet": []})
		return out
	push_error("water: %s의 발치에 이어진 소가 없다" % fall["id"])
	out.append({"pos": low, "free": false, "wet": []})
	return out


## 높이 y에서 axis가 지나는 젖은 면의 [왼쪽 끝, 오른쪽 끝]. 마른 띠면 INF다.
static func _span(slicks: Array, y: float, axis: float) -> Vector2:
	for slick: Dictionary in slicks:
		var poly: PackedVector2Array = PackedVector2Array(slick["poly"])
		var us: Array[float] = []
		for n: int in poly.size():
			var a := poly[n - 1]
			var b := poly[n]
			if (a.y > y) != (b.y > y):
				us.append(lerpf(a.x, b.x, (y - a.y) / (b.y - a.y)))
		us.sort()
		for n: int in range(0, us.size(), 2):
			if us[n] <= axis and axis <= us[n + 1]:
				return Vector2(us[n], us[n + 1])
	return Vector2.INF
