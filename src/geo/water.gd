extends RefCounted
## 물길의 계획 수면과 수심. maps/<맵>_water.gd의 계획, stream 바닥, 실제 지면에서 셈한다. 읽기만 하며 충돌, 판정, 표현을 만들지 않는다.
## 게임 규칙은 물을 모른다. 돌려주는 값과 쓰는 법은 docs/hydro/api.md에 있다.
##
## 수면은 하류에서 거슬러 오르며 정한다. 단면마다 계획 유량이 흐르는 데 드는 수심을 골바닥에 더하고, 하류의 수면보다 낮으면 하류를 따른다.
## 그래서 수면은 어디서나 하류로 낮아지고, 소는 하류의 목이 붙드는 높이까지 찬다.

const Ground := preload("res://src/geo/ground.gd")

const STEP := 1.0  # 단면의 간격
const FINE := 0.25  # 단면을 가로질러 지면을 읽는 간격
const BRIM := 3.0  # 적은 폭 밖으로 물가를 찾는 거리. 격자 한 칸(1.5 m)에 걸쳐 서는 소의 바위벽까지 닿고, 굽이 안쪽에서 아래쪽 물길에는 닿지 않는다
const ROUGH := 0.06  # 매닝 조도계수. 자갈과 바위가 깔린 산골 물
const LOOK := 6.0  # 골바닥의 기울기를 재는 거리
const GRADE := Vector2(0.004, 0.6)  # 그 기울기의 한계
const LEAST := 0.04  # 가장 얕은 수심. 소로 떨어지는 짧은 비탈에서도 물이 이어진다
const TILT := 0.002  # 고인 수면이 하류로 낮아지는 기울기
const HELD := 0.03  # 흐르는 데 드는 수심보다 이만큼 깊으면 하류의 목이 붙든 물이다
const WHITE := 1.0  # 프루드 수가 이보다 큰 자리가 3 m 넘게 이어지면 물살이 부서지는 여울목이다
const SMALL := 0.07  # 유량이 이보다 적으면 실개천
const LARGE := 0.2  # 이보다 많으면 계곡 물길. 그 사이는 발목 깊이의 냇물
const NEAR := 9.0  # at()이 물을 찾는 거리
const BIN := 8.0

var _ground: RefCounted
var _bounds: Rect2
var _walls := {}  # 벽 id → wall.gd
var _wall_rows := {}  # 벽 id → 데이터 행
var _plan := {}
var _reaches := {}  # 구간 id → reach()가 주는 것
var _ends := {}  # 구간 id → [첫 단면에서 물이 시작하는가, 끝 단면에서 그치는가]
var _cuts := {}  # 구간 id → Cut의 배열
var _sections := {}  # 구간 id → sections()가 주는 것
var _falls: Array[Dictionary] = []
var _boxes: Array[Rect2] = []  # 폭포마다 위에서 본 둘레
var _zones: Array[Dictionary] = []
var _pairs: Array[Array] = []  # 이웃한 두 단면. [구간 id, 앞 단면의 번호]
var _bins := {}  # Vector2i 칸 → 그 칸에서 NEAR 안에 드는 _pairs의 번호


## 물길을 가로지른 단면. side는 적은 중심선에서 하류를 보고 왼쪽으로 잰 거리다.
class Cut:
	var at: Vector2
	var way: Vector2  # 하류 쪽
	var run: float
	var rim: Vector2  # 물길로 치는 side의 [오른쪽 끝, 왼쪽 끝]
	var from: float  # 첫 표본의 side
	var ys := PackedFloat32Array()  # FINE 간격의 지면
	var seat := 0  # 가장 낮은 표본
	var bed := INF
	var flow := 0.0
	var thin := 0.0  # 유량이 흐르는 데 드는 수심
	var up := -INF  # 계획 수면
	var shore := Vector2.ZERO  # 물가의 side. [오른쪽, 왼쪽]
	var area := 0.0

	func spot(side: float) -> Vector2:
		return at + Vector2(way.y, -way.x) * side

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

	## 수면이 y일 때 물의 [넓이, 바닥에 닿는 길이].
	func fill(y: float) -> Vector2:
		var ends := brink(y)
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
		_cuts[id] = _slice(id, floors)
		_reaches[id]["length"] = _cuts[id][-1].run
	for river: Dictionary in plan["rivers"]:
		if river["into"] != "":
			_reaches[river["reaches"][-1]]["meets"] = _nearest(river["into"], _cuts[river["reaches"][-1]][-1].at).run
	for id: String in _reaches:
		_fill(id)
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


## (x, z)의 물. 9 m 안에 물이 없으면 빈 것이다. 마른 자리에서는 가장 가까운 물의 값이고 depth가 0이다.
## 폭포가 지나는 자리면 kind가 fall이고 높이는 falls()의 line에서 읽은 것이다.
func at(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var ground: float = _ground.height(x, z)
	var best := {}
	var score := INF
	var shore := INF
	for k: int in _bins.get(Vector2i((p / BIN).floor()), []):
		var id: String = _pairs[k][0]
		var n: int = _pairs[k][1]
		var a: Cut = _cuts[id][n]
		var b: Cut = _cuts[id][n + 1]
		var one: Dictionary = _sections[id][n]
		var two: Dictionary = _sections[id][n + 1]
		for bank: String in ["left", "right"]:
			var q := Geometry2D.get_closest_point_to_segment(p, _flat(one[bank]), _flat(two[bank]))
			shore = minf(shore, p.distance_to(q))
		var ab := b.at - a.at
		var along := (p - a.at).dot(ab) / ab.length_squared()
		var t := clampf(along, 0.0, 1.0)
		var v := p - a.at - ab * t
		var side := -v.length() * signf(ab.cross(v))
		var ends := a.shore.lerp(b.shore, t)
		var up := lerpf(a.up, b.up, t)
		var wet := ground < up and side > ends.x and side < ends.y and not _past(id, a.run, p)
		var far := v.length() + (0.0 if wet else NEAR)
		if far < score and v.length() <= NEAR:
			score = far
			best = {"wet": wet, "reach": id, "run": lerpf(a.run, b.run, t), "side": side, "surface": up, "ground": ground,
				"depth": up - ground if wet else 0.0, "dir": one["dir"].lerp(two["dir"], t).normalized(),
				"speed": lerpf(one["speed"], two["speed"], t), "kind": (one if t < 0.5 else two)["kind"]}
	if best.is_empty() or not best["wet"]:
		for n: int in _falls.size():
			var here := _falling(n, p)
			if not here.is_empty():
				return here
	if not best.is_empty():
		best["shore"] = -shore if best["wet"] else shore
	return best


## 폭포. top은 물길이 끝나는 자리, foot은 아래 물에 닿는 자리다. line은 그 사이에 물이 지나는 자리들이다.
func falls() -> Array[Dictionary]:
	return _falls


## 이름 있는 자리. kind를 주면 그것만 준다. 두 구간에 걸친 자리는 parts가 둘이다.
## pool 소, plunge 폭포 소, ford 길이 건너는 여울, join 합류, riffle 물살이 부서지는 여울목(id가 없다)
func zones(kind := "") -> Array[Dictionary]:
	return _zones.filter(func(zone: Dictionary) -> bool: return kind == "" or zone["kind"] == kind)


## p가 물이 시작하거나 그치는 끝을 지났는가. 이어지는 구간의 이음매에서는 지났다고 치지 않는다. run은 p에 가장 가까운 단면의 자리다.
func _past(id: String, run: float, p: Vector2) -> bool:
	var head: Cut = _cuts[id][0]
	var tail: Cut = _cuts[id][-1]
	if _ends[id][0] and run - head.run < NEAR and (p - head.at).dot(head.way) < 0.0:
		return true
	return _ends[id][1] and tail.run - run < NEAR and (p - tail.at).dot(tail.way) > 0.0


# 단면 ----------------------------------------------------------------------

## 구간마다 앞뒤 구간과 폭포를 적는다.
func _link() -> void:
	for river: Dictionary in _plan["rivers"]:
		var ids: Array = river["reaches"]
		for n: int in ids.size():
			_reaches[ids[n]] = {"id": ids[n], "river": river["id"], "up": [], "down": ids[n + 1] if n + 1 < ids.size() else river["into"],
				"fall": "", "meets": 0.0, "length": 0.0}
	for id: String in _reaches:
		if _reaches[id]["down"] != "":
			_reaches[_reaches[id]["down"]]["up"].append(id)
	for fall: Dictionary in _plan["falls"]:
		_reaches[fall["from"]]["fall"] = fall["id"]
	for id: String in _reaches:
		var above: Array = _reaches[id]["up"].filter(func(up: String) -> bool: return _reaches[up]["river"] == _reaches[id]["river"] and _reaches[up]["fall"] == "")
		_ends[id] = [above.is_empty(), _reaches[id]["fall"] != "" or _reaches[id]["down"] == ""]


## 구간의 중심선. 떨어진 물을 받는 구간은 벼랑이나 턱의 발치에서 시작하고(그동안 run은 음수다), 받아 줄 물이 없으면 맵 끝까지 간다.
func _trace(id: String, floors: Dictionary) -> Array[PackedFloat32Array]:
	var out := Ground.trace(floors[id]["pts"], STEP)
	for fall: Dictionary in _plan["falls"]:
		if fall["to"] == id:
			var first := out[0]
			var from := Vector2(first[0], first[2])
			var foot: Vector2 = _axis(fall, floors)[1]
			for k: int in range(1, ceili(from.distance_to(foot) / STEP) + 1):
				var p := from.move_toward(foot, k * STEP)
				if _ground.height(p.x, p.y) > _ground.height(from.x, from.y) + 0.1:  # 턱의 비탈이다
					break
				out.push_front(_moved(first, p, -from.distance_to(p)))
	if _reaches[id]["down"] == "":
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


func _slice(id: String, floors: Dictionary) -> Array:
	var deeps: Array[PackedFloat32Array] = []
	for pool: Dictionary in _plan["pools"]:
		if pool["on"] == id:
			deeps.append_array(Ground.trace(floors[pool["id"]]["pts"], 0.5))
	var rows := _trace(id, floors)
	var out: Array = []
	for n: int in rows.size():
		var a := rows[maxi(n - 1, 0)]
		var b := rows[mini(n + 1, rows.size() - 1)]
		var cut := Cut.new()
		cut.at = Vector2(rows[n][0], rows[n][2])
		cut.way = Vector2(b[0] - a[0], b[2] - a[2]).normalized()
		cut.run = rows[n][3]
		cut.rim = Vector2(-rows[n][5], rows[n][4])
		for deep: PackedFloat32Array in deeps:  # 소는 물길보다 넓다
			var v := Vector2(deep[0], deep[2]) - cut.at
			if absf(v.dot(cut.way)) < 0.6 and v.length() < NEAR:
				var side := v.dot(Vector2(cut.way.y, -cut.way.x))
				cut.rim = Vector2(minf(cut.rim.x, side - deep[5]), maxf(cut.rim.y, side + deep[4]))
		var first := floori((cut.rim.x - BRIM) / FINE)
		var last := ceili((cut.rim.y + BRIM) / FINE)
		cut.from = first * FINE
		for k: int in range(first, last + 1):
			var p := cut.spot(k * FINE).clamp(_bounds.position, _bounds.end)
			var y: float = _ground.height(p.x, p.y)
			if y < cut.bed and k * FINE >= cut.rim.x - 0.001 and k * FINE <= cut.rim.y + 0.001:
				cut.bed = y
				cut.seat = cut.ys.size()
			cut.ys.append(y)
		out.append(cut)
	return out


func _nearest(id: String, p: Vector2) -> Cut:
	var out: Cut = _cuts[id][0]
	for cut: Cut in _cuts[id]:
		if cut.at.distance_squared_to(p) < out.at.distance_squared_to(p):
			out = cut
	return out


## 물을 받는 구간부터 정하고, 그 수면에서 거슬러 오른다. 폭포의 위쪽은 아래쪽과 이어지지 않는다.
func _fill(id: String) -> void:
	var cuts: Array = _cuts[id]
	if cuts[-1].up > -INF:
		return
	var up := -INF
	var down: String = _reaches[id]["down"]
	if down != "" and _reaches[id]["fall"] == "":
		_fill(down)
		up = _nearest(down, cuts[-1].at).up
	for n: int in range(cuts.size() - 1, -1, -1):
		var cut: Cut = cuts[n]
		cut.flow = _flow(id, cut.run)
		cut.thin = _thin(cut, _grade(cuts, n))
		if n + 1 < cuts.size():
			up += TILT * (cuts[n + 1].run - cut.run)
		up = maxf(up, cut.bed + cut.thin)
		cut.up = up
		cut.shore = cut.brink(up)
		cut.area = cut.fill(up).x


func _flow(id: String, run: float) -> float:
	var ends: Array = _plan["flows"][id]
	var out := lerpf(ends[0], ends[1], maxf(run, 0.0) / _reaches[id]["length"])
	for other: String in _reaches[id]["up"]:
		if _reaches[other]["river"] != _reaches[id]["river"] and run >= _reaches[other]["meets"]:
			out += _flow(other, _reaches[other]["length"])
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
		var water := cut.fill(cut.bed + mid)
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
		for k: int in _bins.get(Vector2i((p / BIN).floor()), []):
			if _pairs[k][0] != on:
				continue
			for m: int in [_pairs[k][1], _pairs[k][1] + 1]:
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
	var low := deepest.spot(deepest.from + deepest.seat * FINE)
	return {"id": id, "name": title, "kind": kind, "parts": parts, "depth": deepest.up - deepest.bed, "width": wide, "center": Vector3(low.x, deepest.up, low.y)}


## 프루드 수. 1을 넘으면 물살이 물결보다 빨라 수면이 부서진다.
static func _froude(cut: Cut) -> float:
	return cut.flow / cut.area / sqrt(9.81 * cut.area / (cut.shore.y - cut.shore.x))


# 내보내기 -------------------------------------------------------------------

func _lay_sections(id: String) -> void:
	var cuts: Array = _cuts[id]
	var out: Array[Dictionary] = []
	var left := Vector2.INF
	var right := Vector2.INF
	for n: int in cuts.size():
		var cut: Cut = cuts[n]
		var a: Cut = cuts[maxi(n - 1, 0)]
		var b: Cut = cuts[mini(n + 1, cuts.size() - 1)]
		var fall := (a.up - b.up) / maxf(b.run - a.run, 0.01)
		# 급한 굽이의 안쪽에서는 이웃한 단면이 엇갈린다. 물가가 거슬러 가면 앞 자리에 머물러 면이 접히지 않게 한다
		left = _onward(left, cut.spot(cut.shore.y), cut.way)
		right = _onward(right, cut.spot(cut.shore.x), cut.way)
		var low := cut.spot(cut.from + cut.seat * FINE)
		out.append({"reach": id, "run": cut.run, "center": Vector3(cut.at.x, cut.up, cut.at.y), "bed": Vector3(low.x, cut.bed, low.y),
			"left": Vector3(left.x, minf(cut.up, cut.level(cut.shore.y)), left.y), "right": Vector3(right.x, minf(cut.up, cut.level(cut.shore.x)), right.y),
			"surface": cut.up, "depth": cut.up - cut.bed, "width": cut.shore.y - cut.shore.x, "slope": fall,
			"dir": Vector3(cut.way.x, -fall, cut.way.y).normalized(), "flow": cut.flow, "speed": cut.flow / maxf(cut.area, 0.001),
			"froude": _froude(cut), "kind": _kind(id, cut)})
		out[-1].make_read_only()
	out.make_read_only()
	_sections[id] = out


static func _onward(before: Vector2, now: Vector2, way: Vector2) -> Vector2:
	return before if before.is_finite() and (now - before).dot(way) < 0.0 else now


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
	for key: String in ["run", "center", "bed", "left", "right", "surface", "depth", "width", "slope", "dir", "flow", "speed", "froude"]:
		out[key] = lerp(a[key], b[key], t)
	out["dir"] = out["dir"].normalized()
	return out


func _index() -> void:
	for id: String in _reaches:
		var cuts: Array = _cuts[id]
		for n: int in cuts.size() - 1:
			var box := Rect2(cuts[n].at, Vector2.ZERO).expand(cuts[n + 1].at).grow(NEAR)
			var low := Vector2i((box.position / BIN).floor())
			var high := Vector2i((box.end / BIN).floor())
			for iz: int in range(low.y, high.y + 1):
				for ix: int in range(low.x, high.x + 1):
					_bins.get_or_add(Vector2i(ix, iz), []).append(_pairs.size())
			_pairs.append([id, n])


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# 폭포 ----------------------------------------------------------------------

func _lay_falls(floors: Dictionary) -> void:
	for fall: Dictionary in _plan["falls"]:
		var top: Dictionary = _sections[fall["from"]][-1]
		var foot: Dictionary = _sections[fall["to"]][0]
		var line := _face(fall, top, foot, _axis(fall, floors)[0]) if fall["wall"] != "" else _slide(top, foot)
		_falls.append({"id": fall["id"], "name": fall["name"], "from": fall["from"], "to": fall["to"], "wall": fall["wall"], "pool": fall["pool"],
			"top": top["center"], "foot": line[-1]["pos"], "drop": top["surface"] - line[-1]["pos"].y, "width": top["width"], "line": line})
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
			return {"wet": true, "reach": fall["from"], "run": last["run"], "side": 0.0, "surface": up, "ground": up - LEAST, "depth": LEAST,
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
	var out: Array[Dictionary] = [{"pos": top["center"], "free": false, "wet": []}]
	var y: float = top["surface"]
	while y > foot["surface"]:
		var span := _span(_wall_rows[fall["wall"]]["slick"], y, axis)
		if span != Vector2.INF:
			out.append({"pos": wall.point(axis, y), "free": false, "wet": [wall.point(span.x, y), wall.point(span.y, y)]})
		else:
			out.append({"pos": wall.point(axis, y), "free": true, "wet": []})
		y -= 1.0
	out.append({"pos": wall.point(axis, foot["surface"]), "free": false, "wet": []})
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
