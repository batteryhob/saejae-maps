extends RefCounted
## 산을 세운 뒤 길로 깎은 높이 격자. 데이터만 읽고 장면, 표현, 진행 상태는 모른다.
##
## 산   = base_y와 능선들의 부드러운 최댓값 + 요철
## 지면 = 산을 floor마다의 범위 [y - d, y + d]로 자른 값. d = 가장자리에서 벗어난 거리 * tan(사면)
## 두 범위가 어긋나면 d의 비율로 잇는다. 사면각이 같으면 계약서의 거리 비율과 같고,
## 사면각이 달라도 어긋나기 시작하는 자리에서 높이가 튀지 않는다.

const CELL := 1.5
const CHUNK := 32  # 충돌 구획 한 변의 칸 수. 48 m
const TILE := 12  # 계산에 쓸 능선과 길을 추리는 구획 한 변의 칸 수. 18 m
const RIDGE_STEP := 8.0
const FLOOR_STEP := 2.5
const STRIP := 24  # 길 한 조각의 선분 수. 조각마다 고도 범위가 좁아 먼 층을 일찍 버린다
const TOE := CELL * 0.5  # 사면은 가장자리보다 반 칸 밖에서 솟는다. 격자에 잘린 뒤에도 평균 폭이 선언한 폭과 같다
const VALLEY := 10.0  # 능선끼리 만나는 골을 둥글리는 높이차
const RIB_FULL := 18.0  # 능선에서 이만큼 내려오면 산갈비의 깊이가 다 드러난다
const CUT_FULL := 6.0  # 깎인 사면의 갈비가 다 드러나는 거리
const BACK := 5.0  # 벽선 뒤의 경계. 앞은 발치 고도, 뒤는 꼭대기 고도
const TOP_END := 11.0
const BAND_TAN := 3.7320508  # tan 75도
const SHADOW := 6.0  # 벽 끝에서 이만큼 비켜야 경계 너머의 floor가 온전히 영향을 준다

var origin := Vector2.ZERO
var cell: float = CELL
var size := Vector2i.ZERO
var heights := PackedFloat32Array()

var _base: float = 0.0
var _rough: float = 0.0
var _waves: FastNoiseLite

# 능선. 표본점마다 한 칸이고 _r_seg에는 다음 점과 이어지는 칸만 있다.
var _r_seg := PackedInt32Array()
var _r_of := PackedInt32Array()
var _r_at := PackedVector2Array()
var _r_ab := PackedVector2Array()
var _r_left := PackedVector2Array()
var _r_inv := PackedFloat32Array()
var _r_y := PackedFloat32Array()
var _r_tl := PackedFloat32Array()
var _r_tr := PackedFloat32Array()
var _r_gl := PackedFloat32Array()
var _r_gr := PackedFloat32Array()
var _r_steep: float = 1.0  # 가장 가파른 곳의 tan. 구획 안에서 높이가 변할 수 있는 폭을 어림한다

# pad가 아닌 floor. 배열 규칙은 능선과 같고 길 조각은 _places의 Strip이 가리킨다.
var _f_end := PackedByteArray()  # 1은 길의 첫 점, 2는 마지막 점
var _f_at := PackedVector2Array()
var _f_ab := PackedVector2Array()
var _f_way := PackedVector2Array()  # 표본점에서 길이 나아가는 방향. 앞뒤 선분의 한가운데라 이웃한 선분이 같은 법선을 쓴다
var _f_left := PackedVector2Array()
var _f_inv := PackedFloat32Array()
var _f_y := PackedFloat32Array()
var _f_wl := PackedFloat32Array()
var _f_wr := PackedFloat32Array()
var _f_tl := PackedFloat32Array()
var _f_tr := PackedFloat32Array()
var _f_gl := PackedFloat32Array()
var _f_gr := PackedFloat32Array()

var _places: Array[Place] = []  # 지면을 깎거나 돋우는 자리 전부
var _bands: Array[Band] = []  # 그중 벽. 층 사이를 가리는 경계로도 쓴다
var _rows: Array[PackedFloat32Array] = []
var _lock := Mutex.new()


## 지면의 높이를 정하는 자리 하나. 멀리서도 확인할 수 있는 어림값을 담는다.
class Place:
	var id: String
	var box: Rect2
	var wide: float = 0.0  # box 밖으로 나가는 폭
	var flat: float = INF  # 가장 완만한 사면의 tan
	var low: float = INF
	var high: float = -INF

	func reach_to(y: float) -> void:
		low = minf(low, y)
		high = maxf(high, y)

	## box에서 gap만큼 떨어지면 [from, to] 안의 지면을 더는 바꾸지 못하는가.
	func idle(gap: float, from: float, to: float) -> bool:
		var d: float = (gap - wide) * flat
		return high - d <= from and low + d >= to


## 길 하나가 표본 배열에서 차지하는 구간.
class Strip extends Place:
	var first: int
	var last: int


## 다각형 바닥. 변마다 양 끝 꼭짓점의 사면각을 이어 쓴다.
class Pad extends Place:
	var poly := PackedVector2Array()
	var slope := PackedFloat32Array()
	var run := PackedFloat32Array()  # 첫 꼭짓점부터의 둘레 길이
	var mid := Vector2.ZERO
	var y: float
	var tilt := Vector2.ZERO
	var key: float

	func level(p: Vector2) -> float:
		return y + tilt.dot(p - mid)


## 벽선이 지면에 남기는 두 띠. 벽면 자체는 wall.gd가 만든다.
class Band extends Place:
	var line := PackedVector2Array()  # 벽을 마주 보고 왼쪽에서 오른쪽
	var foot := PackedFloat32Array()
	var top := PackedFloat32Array()
	var run := PackedFloat32Array()
	var cut := PackedVector2Array()  # 벽선을 BACK만큼 뒤로 물린 경계
	var apron: float

	## 벽선에서 본 위치. [뒤로 물러난 거리, 양 끝을 벗어난 거리, 가까운 끝까지의 거리, 발치, 꼭대기, 벽선 위 x, z]
	func locate(p: Vector2) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		var best: float = INF
		for i: int in line.size() - 1:
			var ab := line[i + 1] - line[i]
			var ap := p - line[i]
			var long: float = ab.length()
			var along: float = ap.dot(ab) / long
			var t: float = clampf(along / long, 0.0, 1.0)
			var q := line[i] + ab * t
			var far: float = p.distance_to(q)
			if far >= best:
				continue
			best = far
			var behind: float = ap.cross(ab) / long
			var over: float = 0.0
			if i == 0 and along < 0.0:
				over = -along
			elif i == line.size() - 2 and along > long:
				over = along - long
			else:
				behind = far if behind > 0.0 else -far
			var u: float = run[i] + long * t
			out = PackedFloat32Array([behind, over, minf(u, run[-1] - u),
				lerpf(foot[i], foot[i + 1], t), lerpf(top[i], top[i + 1], t), q.x, q.y])
		return out

	## p가 띠 안인데 y가 경계 반대편 층에 더 가까운가. 위층 길이 아래층 바닥을 덮지 않게 한다.
	func denies(p: Vector2, y_at: float) -> bool:
		var spot := locate(p)
		if spot[1] > 0.0 or spot[0] < -apron or spot[0] > TOP_END:
			return false
		return (y_at > (spot[3] + spot[4]) * 0.5) == (spot[0] <= BACK)


## 한 점에 걸린 요구. 구획마다 하나를 만들고 점마다 비워 다시 쓴다.
class Pull:
	var low: float = -INF  # 이 구획의 지면이 가질 수 있는 범위. 이 범위를 모두 허용하는 요구는 버린다
	var high: float = INF
	var sum: float = 0.0
	var weight: float = 0.0
	var deep: float = 0.0  # 가장 깊이 들어간 거리. TOE를 넘으면 선언한 폭 안이다
	var ys := PackedFloat32Array()
	var ds := PackedFloat32Array()

	func clear() -> void:
		sum = 0.0
		weight = 0.0
		deep = 0.0
		ys.clear()
		ds.clear()

	## 겹친 floor는 안으로 들어간 깊이에 비례해 섞는다. share가 0이면 경계에 가린 것이다.
	func inside(y: float, depth: float, share: float) -> void:
		if share <= 0.0:
			return
		sum += y * depth * share
		weight += depth * share
		deep = maxf(deep, depth)

	func matters(y: float, d: float) -> bool:
		return y - d > low or y + d < high

	func outside(y: float, d: float) -> void:
		ys.append(y)
		ds.append(maxf(d, 0.001))

	## 산의 높이를 요구에 맞춰 자른다. 요구가 어긋나면 가장 심하게 어긋난 두 곳을 d의 비율로 잇는다.
	func settle(mountain: float) -> float:
		if weight > 0.0:
			return sum / weight
		var from: float = -INF
		var to: float = INF
		for n: int in ys.size():
			from = maxf(from, ys[n] - ds[n])
			to = minf(to, ys[n] + ds[n])
		if from <= to:
			return clampf(mountain, from, to)
		var worst: float = 0.0
		var y: float = mountain
		for a: int in ys.size():
			for b: int in a:
				var strain: float = absf(ys[a] - ys[b]) / (ds[a] + ds[b])
				if strain > worst:
					worst = strain
					y = (ys[a] * ds[b] + ys[b] * ds[a]) / (ds[a] + ds[b])
		return y


func setup(data: Dictionary) -> void:
	var bounds: Rect2 = data["bounds"]
	origin = bounds.position
	size = Vector2i((bounds.size / CELL).ceil()) + Vector2i.ONE
	_base = float(data["base_y"])
	_rough = float(data["rough"])
	_waves = FastNoiseLite.new()
	_waves.seed = hash(data["map"]) % 10007
	_waves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_waves.fractal_type = FastNoiseLite.FRACTAL_NONE
	_waves.frequency = 1.0
	var key: int = 0
	for ridge: Dictionary in data["ridges"]:
		_add_ridge(trace(ridge["pts"], RIDGE_STEP), key)
		key += 1
	for floor_row: Dictionary in data["floors"]:
		if floor_row["kind"] == "pad":
			_add_pad(floor_row, key)
		else:
			_add_strip(floor_row["id"], trace(floor_row["pts"], FLOOR_STEP), key)
		key += 1
	for wall: Dictionary in data["walls"]:
		_add_band(wall)
	_compute()


## 제어점을 지나는 Catmull-Rom 곡선을 약 step 간격으로 편다. 한 행은 [x, y, z, 누적 길이, 나머지 열...].
## 간격이 고르지 않아도 고리가 생기지 않는 centripetal 매개화를 쓴다.
## 고도와 폭과 각도는 두 제어점 사이에서 길이에 비례하므로 그 사이의 경사가 일정하다.
static func trace(pts: Array, step: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	var total: float = 0.0
	for i: int in pts.size() - 1:
		var from: Array = pts[i]
		var to: Array = pts[i + 1]
		var a := Vector2(float(from[0]), float(from[2]))
		var b := Vector2(float(to[0]), float(to[2]))
		var pre := a * 2.0 - b
		var post := b * 2.0 - a
		if i > 0:
			pre = Vector2(float(pts[i - 1][0]), float(pts[i - 1][2]))
		if i + 2 < pts.size():
			post = Vector2(float(pts[i + 2][0]), float(pts[i + 2][2]))
		var knot_b: float = sqrt(a.distance_to(b))
		var knot_pre: float = -sqrt(pre.distance_to(a))
		var knot_post: float = knot_b + sqrt(b.distance_to(post))
		var count: int = maxi(1, ceili(a.distance_to(b) / step))
		var curve := PackedVector2Array([a])
		var run := PackedFloat32Array([0.0])
		for k: int in range(1, count + 1):
			var q := a.cubic_interpolate_in_time(b, pre, post, float(k) / count, knot_b, knot_pre, knot_post)
			run.append(run[k - 1] + curve[k - 1].distance_to(q))
			curve.append(q)
		for k: int in range(mini(i, 1), count + 1):
			var w: float = run[k] / maxf(run[count], 0.001)
			var row := PackedFloat32Array([
				curve[k].x, lerpf(float(from[1]), float(to[1]), w), curve[k].y, total + run[k]])
			for c: int in range(3, from.size()):
				row.append(lerpf(float(from[c]), float(to[c]), w))
			out.append(row)
		total += run[count]
	return out


func _add_ridge(rows: Array[PackedFloat32Array], key: int) -> void:
	for n: int in rows.size():
		var row := rows[n]
		var at := Vector2(row[0], row[2])
		var ab := Vector2.ZERO
		var grade: float = 0.0  # 능선 자체의 오르내림
		if n + 1 < rows.size():
			ab = Vector2(rows[n + 1][0], rows[n + 1][2]) - at
			grade = (rows[n + 1][1] - row[1]) / maxf(ab.length(), 0.01)
			_r_seg.append(_r_at.size())
		_r_of.append(key)
		_r_at.append(at)
		_r_ab.append(ab)
		_r_left.append(Vector2(ab.y, -ab.x).normalized())
		_r_inv.append(1.0 / maxf(ab.length_squared(), 0.0001))
		_r_y.append(row[1])
		_r_tl.append(tan(deg_to_rad(row[4])))
		_r_tr.append(tan(deg_to_rad(row[5])))
		_r_gl.append(_rib(row[3], key * 2) * _rough * 1.2)
		_r_gr.append(_rib(row[3], key * 2 + 1) * _rough * 1.2)
		_r_steep = maxf(_r_steep, Vector2(maxf(_r_tl[-1], _r_tr[-1]), grade).length())


func _add_strip(id: String, rows: Array[PackedFloat32Array], key: int) -> void:
	var start: int = _f_at.size()
	var before := Vector2.ZERO
	for n: int in rows.size():
		var row := rows[n]
		var at := Vector2(row[0], row[2])
		var ab := Vector2.ZERO
		if n + 1 < rows.size():
			ab = Vector2(rows[n + 1][0], rows[n + 1][2]) - at
		_f_end.append(1 if n == 0 else (2 if n + 1 == rows.size() else 0))
		_f_at.append(at)
		_f_ab.append(ab)
		_f_way.append((before + ab.normalized()).normalized())
		before = ab.normalized()
		_f_left.append(Vector2(ab.y, -ab.x).normalized())
		_f_inv.append(1.0 / maxf(ab.length_squared(), 0.0001))
		_f_y.append(row[1])
		_f_wl.append(row[4])
		_f_wr.append(row[5])
		_f_tl.append(tan(deg_to_rad(row[6])))
		_f_tr.append(tan(deg_to_rad(row[7])))
		_f_gl.append(_rib(row[3], key * 2) * _rough * 0.5)
		_f_gr.append(_rib(row[3], key * 2 + 1) * _rough * 0.5)
	for first: int in range(start, _f_at.size() - 1, STRIP):
		var strip := Strip.new()
		strip.id = id
		strip.first = first
		strip.last = mini(first + STRIP, _f_at.size() - 1)
		strip.box = Rect2(_f_at[first], Vector2.ZERO)
		for i: int in range(first, strip.last + 1):
			strip.box = strip.box.expand(_f_at[i])
			strip.wide = maxf(strip.wide, maxf(_f_wl[i], _f_wr[i]) + TOE + _rough * 0.5)
			strip.flat = minf(strip.flat, minf(_f_tl[i], _f_tr[i]))
			strip.reach_to(_f_y[i])
		_places.append(strip)


func _add_pad(row: Dictionary, key: int) -> void:
	var pad := Pad.new()
	pad.id = row["id"]
	pad.y = float(row["y"])
	pad.tilt = row["tilt"]
	pad.key = key * 2
	pad.wide = TOE + _rough * 0.5
	var length: float = 0.0
	for corner: Array in row["poly"]:
		var at := Vector2(float(corner[0]), float(corner[1]))
		if not pad.poly.is_empty():
			length += pad.poly[-1].distance_to(at)
		pad.poly.append(at)
		pad.run.append(length)
		pad.slope.append(tan(deg_to_rad(float(corner[2]))))
		pad.flat = minf(pad.flat, pad.slope[-1])
		pad.mid += at
	pad.mid /= pad.poly.size()
	pad.box = Rect2(pad.poly[0], Vector2.ZERO)
	for at: Vector2 in pad.poly:
		pad.box = pad.box.expand(at)
		pad.reach_to(pad.level(at))
	_places.append(pad)


func _add_band(row: Dictionary) -> void:
	var band := Band.new()
	band.id = row["id"]
	band.apron = float(row["apron"])
	band.wide = maxf(band.apron, TOP_END) + TOE
	band.flat = BAND_TAN
	var length: float = 0.0
	for point: Array in row["line"]:
		var at := Vector2(float(point[0]), float(point[1]))
		if not band.line.is_empty():
			length += band.line[-1].distance_to(at)
		band.line.append(at)
		band.run.append(length)
		band.foot.append(float(point[2]))
		band.top.append(float(point[3]))
		band.reach_to(band.foot[-1])
		band.reach_to(band.top[-1])
	band.box = Rect2(band.line[0], Vector2.ZERO)
	for i: int in band.line.size():
		band.cut.append(band.line[i] + _behind(band.line, i) * BACK)
		band.box = band.box.expand(band.line[i]).expand(band.cut[i])
	_places.append(band)
	_bands.append(band)


## 벽선의 i번째 점에서 바위 쪽으로 1 m 물러날 때의 이동량. 꺾인 점에서는 두 선분 모두에서 1 m 떨어진다.
static func _behind(line: PackedVector2Array, i: int) -> Vector2:
	var before := line[i] - line[i - 1] if i > 0 else line[1] - line[0]
	var after := line[i + 1] - line[i] if i + 1 < line.size() else before
	var n0 := Vector2(before.y, -before.x).normalized()
	var n1 := Vector2(after.y, -after.x).normalized()
	var mid := (n0 + n1).normalized()
	return mid / maxf(mid.dot(n0), 0.5)


## 능선이나 길을 따라 변하는 0~1 값. 등고선 방향으로만 변해서 사면이 걷는 각도로 눕지 않는다.
func _rib(run: float, key: float) -> float:
	return clampf(0.5 + 0.6 * _waves.get_noise_2d(run / 17.0, key * 7.3), 0.0, 1.0)


func _compute() -> void:
	var count: int = ceili(float(size.y) / TILE)
	_rows.resize(count)
	var task: int = WorkerThreadPool.add_group_task(_compute_row, count, -1, true, "ground")
	WorkerThreadPool.wait_for_group_task_completion(task)
	heights = PackedFloat32Array()
	for row: PackedFloat32Array in _rows:
		heights.append_array(row)
	_rows.clear()


## 작업자 스레드에서 돈다. 공용 배열은 읽기만 하고 결과는 제 칸에만 넣는다.
func _compute_row(n: int) -> void:
	var top: int = n * TILE
	var deep: int = mini(TILE, size.y - top)
	var out := PackedFloat32Array()
	out.resize(size.x * deep)
	for left: int in range(0, size.x, TILE):
		var wide: int = mini(TILE, size.x - left)
		var part := _solve(origin + Vector2(left, top) * CELL, Vector2i(wide, deep))
		for j: int in deep:
			for i: int in wide:
				out[j * size.x + left + i] = part[j * wide + i]
	_lock.lock()
	_rows[n] = out
	_lock.unlock()


## from에서 CELL 간격으로 count만큼의 높이. 구획의 어느 점에도 영향이 없는 능선과 floor를 먼저 버린다.
func _solve(from: Vector2, count: Vector2i) -> PackedFloat32Array:
	var span := Vector2(count - Vector2i.ONE) * CELL
	var mid := from + span * 0.5
	var reach: float = span.length() * 0.5
	var sway: float = reach * _r_steep + _rough * 2.0 + VALLEY
	var best: float = _base
	var tops := PackedFloat32Array()
	for i: int in _r_seg:
		tops.append(_flank(mid, i))
		best = maxf(best, tops[-1])
	var peaks := PackedInt32Array()
	for n: int in _r_seg.size():
		if tops[n] + sway * 2.0 >= best:
			peaks.append(_r_seg[n])

	var pull := Pull.new()
	pull.low = best - sway
	pull.high = best + sway
	var found: Array[Place] = []
	var grew: bool = true
	while grew:  # 찾은 floor가 고도 범위를 넓히면 그 범위에서 다시 찾는다
		grew = false
		for place: Place in _places:
			if found.has(place) or place.idle(_gap(place.box, mid) - reach, pull.low, pull.high):
				continue
			found.append(place)
			pull.low = minf(pull.low, place.low)
			pull.high = maxf(pull.high, place.high)
			grew = true
	var steps := PackedInt32Array()
	var pads: Array[Pad] = []
	var bands: Array[Band] = []
	var sight: float = 0.0
	for place: Place in found:
		sight = maxf(sight, (pull.high - pull.low) / place.flat + place.wide + SHADOW)
		if place is Strip:
			steps.append_array(_gather(place as Strip, mid, reach, pull))
		elif place is Pad:
			pads.append(place as Pad)
		else:
			bands.append(place as Band)
	var cuts: Array[Band] = []
	for band: Band in _bands:
		if _gap(band.box, mid) - reach < sight:
			cuts.append(band)

	var out := PackedFloat32Array()
	out.resize(count.x * count.y)
	for j: int in count.y:
		for i: int in count.x:
			var p := from + Vector2(i, j) * CELL
			pull.clear()
			for band: Band in bands:
				_pull_band(p, band, cuts, pull)
			for pad: Pad in pads:
				_pull_pad(p, pad, cuts, pull)
			_pull_steps(p, steps, cuts, pull)
			out[j * count.x + i] = pull.settle(_mountain(p, peaks) if pull.weight <= 0.0 else 0.0)
	return out


## 능선 조각 하나가 p에 만드는 높이. 왼쪽과 오른쪽 경사는 능선 끝을 돌아가며 이어진다.
func _flank(p: Vector2, i: int) -> float:
	var ab := _r_ab[i]
	var ap := p - _r_at[i]
	var t: float = clampf(ap.dot(ab) * _r_inv[i], 0.0, 1.0)
	var v := ap - ab * t
	var far: float = v.length()
	var left: float = 0.5 + 0.5 * v.dot(_r_left[i]) / maxf(far, 0.001)
	var fall: float = lerpf(lerpf(_r_tr[i], _r_tr[i + 1], t), lerpf(_r_tl[i], _r_tl[i + 1], t), left)
	var rib: float = lerpf(lerpf(_r_gr[i], _r_gr[i + 1], t), lerpf(_r_gl[i], _r_gl[i + 1], t), left)
	return lerpf(_r_y[i], _r_y[i + 1], t) - far * fall - rib * minf(far / RIB_FULL, 1.0)


## 능선 하나 안에서는 가장 높은 조각을 쓴다. 가장 가까운 조각만 쓰면 굽은 능선 안쪽에서 높이가 끊긴다.
func _mountain(p: Vector2, peaks: PackedInt32Array) -> float:
	var high: float = _base
	var top: float = -INF
	var ridge: int = -1
	for i: int in peaks:
		if _r_of[i] != ridge:
			high = _smooth_max(high, top)
			top = -INF
			ridge = _r_of[i]
		top = maxf(top, _flank(p, i))
	high = _smooth_max(high, top)
	return high + _waves.get_noise_2d(p.x / 38.0, p.y / 38.0) * _rough * 0.4


static func _smooth_max(a: float, b: float) -> float:
	var near: float = maxf(VALLEY - absf(a - b), 0.0) / VALLEY
	return maxf(a, b) + near * near * VALLEY * 0.25


static func _gap(box: Rect2, p: Vector2) -> float:
	return p.distance_to(p.clamp(box.position, box.end))


## 이 구획의 어느 점에서든 마주 볼 수 있는 길 선분만 고른다. 앞뒤 경계는 _pull_steps와 같은 표본점의 법선이다.
func _gather(strip: Strip, mid: Vector2, reach: float, pull: Pull) -> PackedInt32Array:
	var out := PackedInt32Array()
	var play: float = reach + 0.01  # 구획 모서리의 반올림 여유
	for i: int in range(strip.first, strip.last):
		var ap := mid - _f_at[i]
		if _f_end[i] != 1 and _f_end[i + 1] != 2:  # 길 끝은 돌아가는 둘레까지 맡으므로 늘 남긴다
			if ap.dot(_f_way[i]) < -play or (mid - _f_at[i + 1]).dot(_f_way[i + 1]) > play:
				continue
		var ab := _f_ab[i]
		var far: float = ap.distance_to(ab * clampf(ap.dot(ab) * _f_inv[i], 0.0, 1.0))
		var d: float = (far - reach - strip.wide) * strip.flat
		if maxf(_f_y[i], _f_y[i + 1]) - d > pull.low or minf(_f_y[i], _f_y[i + 1]) + d < pull.high:
			out.append(i)
	return out


## 길에서 p를 마주 보는 자리마다 요구를 하나씩 건다. 스위치백이면 위아래 다리가 따로 잡힌다.
## 선분마다 수선을 내리면 굽은 길 바깥에서 t가 선분 앞에서는 달리고 꼭짓점의 쐐기에서는 멈춘다. 그 사이 바뀐
## 사면각에 거리가 곱해져 먼 비탈에 계단이 선다. 그래서 두 표본점의 법선 사이를 고르게 나눠 t를 정한다.
func _pull_steps(p: Vector2, steps: PackedInt32Array, cuts: Array[Band], pull: Pull) -> void:
	for i: int in steps:
		var ap := p - _f_at[i]
		var from: float = ap.dot(_f_way[i])  # 앞 법선을 지나온 거리. 앞 선분의 to와 같은 식이라 틈도 겹침도 없다
		var to: float = (p - _f_at[i + 1]).dot(_f_way[i + 1])
		var beside: bool = from >= 0.0 and to < 0.0
		var t: float = 0.0
		if beside:
			t = from / (from - to)
		elif to >= 0.0 and _f_end[i + 1] == 2:
			t = 1.0
		elif from >= 0.0 or _f_end[i] != 1:
			continue
		var v := ap - _f_ab[i] * t
		var far: float = v.length()
		var left: float = 0.5 + 0.5 * v.dot(_f_left[i]) / maxf(far, 0.001)
		if beside:
			left = roundf(left)  # 양쪽 값은 길 끝을 돌아가는 동안에만 섞는다
		var y: float = lerpf(_f_y[i], _f_y[i + 1], t)
		var out: float = far - TOE - lerpf(
			lerpf(_f_wr[i], _f_wr[i + 1], t), lerpf(_f_wl[i], _f_wl[i + 1], t), left)
		if out < 0.0:
			pull.inside(y, -out, _seen(p, p - v, y, cuts, null))
			continue
		if pull.weight > 0.0:
			continue
		var fall: float = lerpf(lerpf(_f_tr[i], _f_tr[i + 1], t), lerpf(_f_tl[i], _f_tl[i + 1], t), left)
		var rib: float = lerpf(lerpf(_f_gr[i], _f_gr[i + 1], t), lerpf(_f_gl[i], _f_gl[i + 1], t), left)
		_push(p, p - v, y, _face(out, rib, fall), cuts, null, pull)


func _pull_pad(p: Vector2, pad: Pad, cuts: Array[Band], pull: Pull) -> void:
	var far: float = INF
	var q := p
	var fall: float = 0.0
	var run: float = 0.0
	for i: int in pad.poly.size():
		var j: int = (i + 1) % pad.poly.size()
		var near := Geometry2D.get_closest_point_to_segment(p, pad.poly[i], pad.poly[j])
		if p.distance_to(near) >= far:
			continue
		far = p.distance_to(near)
		q = near
		var along: float = pad.poly[i].distance_to(near)
		fall = lerpf(pad.slope[i], pad.slope[j], along / maxf(pad.poly[i].distance_to(pad.poly[j]), 0.001))
		run = pad.run[i] + along
	var within: bool = Geometry2D.is_point_in_polygon(p, pad.poly)
	var y: float = pad.level(p if within else q)
	if within or far < TOE:
		for band: Band in cuts:
			if band.denies(p, y):
				return
		pull.inside(y, TOE + (far if within else -far), 1.0)
	elif pull.weight <= 0.0:
		_push(p, q, y, _face(far - TOE, _rib(run, pad.key) * _rough * 0.5, fall), cuts, null, pull)


## 벽선 구간 안에서는 경계가 발치 띠와 꼭대기 띠를 완전히 가른다.
## 양 끝 바깥에는 경계가 없으므로 벽선에서 뒤로 10 m 사이에서만 두 띠를 사면으로 잇는다.
func _pull_band(p: Vector2, band: Band, cuts: Array[Band], pull: Pull) -> void:
	var spot := band.locate(p)
	var behind: float = spot[0]
	var over: float = spot[1]
	var q := Vector2(spot[5], spot[6])
	for tier: int in 2:
		var share: float = clampf(2.0 - behind / BACK if tier == 0 else behind / BACK, 0.0, 1.0)
		if over <= 0.0:
			share = 1.0 if (behind <= BACK) == (tier == 0) else 0.0
		if share <= 0.0:
			continue
		var y: float = spot[3 + tier]
		var from: float = -band.apron if tier == 0 else BACK
		var to: float = BACK if tier == 0 else TOP_END
		var side: float = maxf(0.0, maxf(from - behind, behind - to))
		var out: float = Vector2(over, side).length() - TOE
		if out < 0.0:
			var rim: float = behind - from if tier == 0 else to - behind
			var depth: float = maxf(0.0, minf(spot[2], rim)) - out
			pull.inside(y, depth, _seen(p, q, y, cuts, band) * 4.0)  # 벽과 맞닿는 자리라 겹친 floor보다 우선한다
		elif pull.weight <= 0.0:
			_push(p, q, y, out * BAND_TAN / share, cuts, band, pull)


## 턱에서 out만큼 떨어진 사면이 floor에서 벗어날 수 있는 높이.
static func _face(out: float, rib: float, fall: float) -> float:
	return (out - rib * minf(out / CUT_FULL, 1.0)) * fall


func _push(p: Vector2, q: Vector2, y: float, d: float, cuts: Array[Band], own: Band, pull: Pull) -> void:
	if not pull.matters(y, d):
		return
	var seen: float = _seen(p, q, y, cuts, own)
	if seen > 0.0:
		pull.outside(y, d / seen)


## 벽 뒤 경계에 가린 floor는 0, 경계 끝에서 SHADOW 넘게 비켜 보이면 1.
## 위층 길이 벽 앞을 돋우거나 아래층 길이 벽 뒤를 깎지 못하게 한다.
static func _seen(p: Vector2, q: Vector2, y: float, cuts: Array[Band], own: Band) -> float:
	var seen: float = 1.0
	var sight := Rect2(p, Vector2.ZERO).expand(q).grow(SHADOW)
	for band: Band in cuts:
		if band == own or not sight.intersects(band.box):
			continue
		if band.denies(q, y):
			return 0.0
		var cut := band.cut
		for k: int in cut.size() - 1:
			if Geometry2D.segment_intersects_segment(p, q, cut[k], cut[k + 1]) != null:
				return 0.0
		for end: Vector2 in [cut[0], cut[-1]]:
			var near := Geometry2D.get_closest_point_to_segment(end, p, q)
			seen = minf(seen, near.distance_to(end) / SHADOW)
	return seen


## 충돌 면의 높이. bounds 밖은 같은 규칙으로 그 점만 계산한다.
func height(x: float, z: float) -> float:
	var gx: float = (x - origin.x) / cell
	var gz: float = (z - origin.y) / cell
	if gx < 0.0 or gz < 0.0 or gx > size.x - 1 or gz > size.y - 1:
		return _solve(Vector2(x, z), Vector2i.ONE)[0]
	var ix: int = mini(int(gx), size.x - 2)
	var iz: int = mini(int(gz), size.y - 2)
	var fx: float = gx - ix
	var fz: float = gz - iz
	var at: int = iz * size.x + ix
	var a: float = heights[at]
	var b: float = heights[at + 1]
	var c: float = heights[at + size.x]
	var d: float = heights[at + size.x + 1]
	if absf(a - d) <= absf(b - c):
		if fx >= fz:
			return a + (b - a) * fx + (d - b) * fz
		return a + (d - c) * fx + (c - a) * fz
	if fx + fz <= 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


## 이 자리를 폭 안에 둔 floor의 id. 겹치면 더 깊이 들어간 쪽이다.
## floor가 없고 벽의 발치나 꼭대기 띠면 벽 id, 어느 쪽도 아니면 "".
func floor_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	var pull := Pull.new()
	var found: String = ""
	var deepest: float = TOE
	var wall: String = ""
	for place: Place in _places:
		if not place.box.grow(place.wide).has_point(p):
			continue
		pull.clear()
		if place is Band:
			_pull_band(p, place as Band, _bands, pull)
			if pull.deep >= TOE:
				wall = place.id
			continue
		if place is Pad:
			_pull_pad(p, place as Pad, _bands, pull)
		else:
			_pull_steps(p, _gather(place as Strip, p, 0.0, pull), _bands, pull)
		if pull.deep >= deepest:
			deepest = pull.deep
			found = place.id
	return found if found != "" else wall


## 빈 조각에 48 m 구획별 물체를 붙인다. 좌표는 맵 좌표 그대로다. 표현은 만들지 않는다.
func build(piece: Node3D) -> void:
	for iz: int in range(0, size.y - 1, CHUNK):
		for ix: int in range(0, size.x - 1, CHUNK):
			var from := Vector2i(ix, iz)
			var to := Vector2i(mini(ix + CHUNK, size.x - 1), mini(iz + CHUNK, size.y - 1))
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(_faces(from, to))
			var holder := CollisionShape3D.new()
			holder.name = "shape"
			holder.shape = shape
			var body := StaticBody3D.new()
			body.name = "ground_%d_%d" % [ix, iz]
			body.collision_layer = 1
			body.collision_mask = 0
			body.add_child(holder)
			piece.add_child(body)


## 칸마다 높이차가 작은 대각선으로 나눈다. height()와 같은 규칙이어야 한다.
## 위에서 보아 시계 방향이 앞면이다. 이웃한 구획은 같은 격자점을 쓰므로 틈이 없다.
func _faces(from: Vector2i, to: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize((to.x - from.x) * (to.y - from.y) * 6)
	var n: int = 0
	for iz: int in range(from.y, to.y):
		var z0: float = origin.y + iz * cell
		var z1: float = origin.y + (iz + 1) * cell
		for ix: int in range(from.x, to.x):
			var x0: float = origin.x + ix * cell
			var x1: float = origin.x + (ix + 1) * cell
			var at: int = iz * size.x + ix
			var a := Vector3(x0, heights[at], z0)
			var b := Vector3(x1, heights[at + 1], z0)
			var c := Vector3(x0, heights[at + size.x], z1)
			var d := Vector3(x1, heights[at + size.x + 1], z1)
			out[n] = a
			out[n + 1] = b
			if absf(a.y - d.y) <= absf(b.y - c.y):
				out[n + 2] = d
				out[n + 3] = a
				out[n + 4] = d
				out[n + 5] = c
			else:
				out[n + 2] = c
				out[n + 3] = b
				out[n + 4] = d
				out[n + 5] = c
			n += 6
	return out
