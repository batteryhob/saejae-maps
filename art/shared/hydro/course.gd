extends RefCounted
## 단면을 이은 물길의 그물. 수면의 높이는 water.gd가 준 그대로 쓴다. 물가는 적힌 폭에서 자르지 않고, 그 수면이 실제 지면에 닿는 데까지 가서
## 땅속으로 묻는다. 그래서 단면과 단면을 이은 곧은 변이 물가로 드러나지 않는다.

const Film := preload("res://art/shared/hydro/film.gd")

const STRIDE := 0.5  # 하류로 줄의 간격
const LANES: Array[float] = [0.2, 0.4, 0.58, 0.74, 0.87, 0.96, 1.0]  # 가운데에서 물가까지. 물가로 갈수록 촘촘하다
const BANDS := 16  # 양쪽의 LANES와 땅에 묻은 줄
const SHORE := 0.96  # 물가의 UV.x. 묻은 줄이 1이다
const ROUND := 6  # 단면의 물가가 들쭉날쭉한 각을 고르는 횟수
const PROBE := 0.12  # 실제 물가를 찾는 걸음
const OVER := 0.84  # 단면의 물가 밖으로 찾아 나가는 한계
const FILMY := 0.02  # 이보다 얕은 물은 눈에 띄지 않는다
const FAN := 0.8  # 눈에 띄지 않는 물이 이보다 넓게 퍼진 쪽은 물이 차 있는 데까지만 그린다
const FLARE := 0.3  # 그때 한 줄 내려가는 동안 물가가 벌어지는 한계
const HANDOFF := 1.6  # 입술로 가는 목에 넘겨주는 끝자락. 벼랑 위의 판판한 데서는 단면의 폭과 가운데가 0.1 m마다 튄다
const TUCK := 0.25  # 둑 속으로 묻는 폭
const SKIRT := 0.25  # 막아 주는 둑이 없는 쪽에서 물막이 땅까지 내려앉는 폭. water.at()이 젖은 것으로 치는 폭과 같다
const CREST := 0.03  # 모래턱을 넘는 물의 두께
const CREEP := 0.006  # 굽이의 안쪽에 몰린 줄이 한 줄마다 나아가는 거리
const MEET := 1.3  # 지류의 붓질이 본류의 물에 풀리는 거리

## 그물의 한 줄. 두 점씩 적은 것은 [왼쪽, 오른쪽]이다.
class Row:
	var mid: Vector2
	var bank: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # 단면에서 온 물가
	var shore: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # 실제 지면에 닿는 물가
	var tuck: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var rim: Array[float] = [0.0, 0.0]  # 묻은 점의 높이
	var wide: Array[float] = [0.0, 0.0]  # 각을 고르기 전의 단면이 닿던 거리
	var open: Array[bool] = [false, false]  # 막아 주는 둑이 없는 쪽
	var up: float
	var run: float
	var speed: float
	var white: float  # 물살이 부서지는 몫
	var first: int  # 그린 줄의 첫 꼭짓점. 목이 마지막 줄을 그대로 이어 쓴다
	var fade := 0.0
	var under := false  # 낙수를 받는 구간의 앞을 바위 밑까지 이은 줄
	var shut := false  # 그 끝줄. 바닥이 수면까지 올라와 물속이 여기서 닫힌다

	## by만큼 옮기고 폭을 wide배로 줄인 줄. gone은 지울 몫이다.
	func moved(by: Vector2, wide: float, gone: float) -> Row:
		var out := Row.new()
		out.mid = mid + by
		for k: int in 2:
			out.shore[k] = out.mid + (shore[k] - mid) * wide
			out.tuck[k] = out.mid + (tuck[k] - mid) * wide
			out.rim[k] = rim[k]
			out.open[k] = open[k]
		out.up = up
		out.run = run + by.length()
		out.speed = speed
		out.white = white
		out.fade = gone
		return out

var through := PackedStringArray()  # 물길을 끊지 않고 비탈로 이어 놓을 낙차의 id. lay()를 부르기 전에 적는다
var names := PackedStringArray()  # 그린 구간
var heads := PackedStringArray()  # 띠마다 첫 구간의 id
var ends := {}  # 낙차로 끝나는 구간 id → 그 띠의 마지막 줄. 입술로 가는 목이 이어 받는다
var _starts := {}  # 구간 id → 단면의 run에 더할 거리
var _rows := {}  # 구간 id → 그 구간이 든 띠의 줄들
var _ground: RefCounted
var _bounds: Rect2
var _film: Film


func lay(water: RefCounted, ground: RefCounted, bounds: Rect2, film: Film) -> void:
	_ground = ground
	_bounds = bounds
	_film = film
	var drops := {}
	var fed := {}
	var slopes := {}
	for fall: Dictionary in water.falls():
		if fall["id"] in through:
			slopes[fall["from"]] = fall
			continue
		drops[fall["from"]] = true
		fed[fall["to"]] = true
	var strips: Array[Dictionary] = []
	for river: Dictionary in water.rivers():
		var ids: Array = river["reaches"]
		var start := 0.0
		var cuts: Array[Dictionary] = []
		var runs := PackedFloat64Array()
		var held: Array[String] = []
		for id: String in ids:
			var sections: Array = water.sections(id)
			_starts[id] = start - sections[0]["run"]
			for n: int in sections.size():
				if n > 0 or cuts.is_empty():  # 이음매의 단면은 앞 구간의 끝 단면과 하나다
					cuts.append(sections[n])
					runs.append(_starts[id] + sections[n]["run"])
			if slopes.has(id):
				for cut: Dictionary in _slope(water, slopes[id]):
					cuts.append(cut)
					runs.append(runs[-1] + _flat(cuts[-2]["center"]).distance_to(_flat(cut["center"])))
			start = runs[-1]
			names.append(id)
			held.append(id)
			if not drops.has(id) and id != ids[-1]:
				continue
			var rows := _resample(cuts, runs)
			if drops.has(id):
				while rows.size() > 4 and rows[-1].run > start - HANDOFF:
					rows.pop_back()
				ends[id] = rows[-1]
			heads.append(held[0])
			for key: String in held:
				_rows[key] = rows
			var tail := "fall" if drops.has(id) else ("join" if river["into"] != "" else _brink(cuts[-1], bounds))
			strips.append({"rows": rows, "head": "fall" if fed.has(held[0]) else _brink(cuts[0], bounds), "tail": tail,
				"into": river["into"], "meets": water.reach(id)["meets"]})
			cuts = []
			runs = PackedFloat64Array()
			held = []
	for strip: Dictionary in strips:
		_close(strip)
		_emit(strip)


## 낙수를 받는 구간의 첫 줄들. 바위 밑으로 이은 줄은 뺀다.
func head(id: String) -> Array[Row]:
	var rows: Array[Row] = _rows[id]
	var first := 0
	while rows[first].under:
		first += 1
	return rows.slice(first, first + 3)


## 벽이 없는 낮은 턱을 물길의 단면으로 바꾼다. 물은 두 물길의 끝을 이은 지면을 타고, 폭은 위의 폭에서 아래의 폭으로 바뀐다.
static func _slope(water: RefCounted, fall: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var top: Dictionary = water.sections(fall["from"])[-1]
	var foot: Dictionary = water.sections(fall["to"])[0]
	var line: Array = fall["line"]
	for n: int in range(1, line.size() - 1):
		var t := float(n) / (line.size() - 1)
		var pos: Vector3 = line[n]["pos"]
		var ends: Vector3 = top["center"].lerp(foot["center"], t)
		var mid := _flat(ends).lerp(_flat(pos), smoothstep(0.0, 0.3, minf(t, 1.0 - t)))
		var way: Vector2 = _flat(foot["center"]) - _flat(top["center"])
		var half := Vector2(way.y, -way.x).normalized() * lerpf(top["width"], foot["width"], t) * 0.5
		if half.dot(_flat(top["left"]) - _flat(top["right"])) < 0.0:
			half = -half
		var a := mid + half
		var b := mid - half
		var up := minf(pos.y, top["surface"])
		out.append({"center": Vector3(mid.x, up, mid.y), "left": Vector3(a.x, up, a.y), "right": Vector3(b.x, up, b.y),
			"surface": up, "speed": 1.7 + 0.5 * sin(t * PI), "froude": 2.0, "slope": 0.4})
	out.append(foot)
	return out


## 물이 맵의 끝에서 그치는가, 땅속에서 나거나 스미는가.
static func _brink(cut: Dictionary, bounds: Rect2) -> String:
	return "soil" if bounds.grow(-1.5).has_point(_flat(cut["center"])) else "map"


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## 지면은 맵의 테두리 밖에서 점마다 처음부터 다시 셈한다. 테두리에서 그친다.
func _height(p: Vector2) -> float:
	p = p.clamp(_bounds.position, _bounds.end)
	return _ground.height(p.x, p.y)


## 단면은 0.1 m에서 1 m까지 제멋대로 떨어져 있고 물가가 한 번에 1 m 넘게 튀기도 한다. 고른 간격으로 다시 뽑고 물가의 각을 고른 다음 지면에 맞춘다.
func _resample(cuts: Array[Dictionary], runs: PackedFloat64Array) -> Array[Row]:
	var out: Array[Row] = []
	var long := runs[-1] - runs[0]
	var count := maxi(2, ceili(long / STRIDE))
	var n := 0
	for k: int in count + 1:
		var at := runs[0] + long * k / count
		while n < cuts.size() - 2 and runs[n + 1] < at:
			n += 1
		var a := cuts[n]
		var b := cuts[n + 1]
		var t := clampf((at - runs[n]) / maxf(runs[n + 1] - runs[n], 1e-4), 0.0, 1.0)
		var row := Row.new()
		row.bank[0] = _flat(a["left"]).lerp(_flat(b["left"]), t)
		row.bank[1] = _flat(a["right"]).lerp(_flat(b["right"]), t)
		row.up = lerpf(a["surface"], b["surface"], t)
		row.run = at
		row.speed = lerpf(a["speed"], b["speed"], t)
		var froude := lerpf(a["froude"], b["froude"], t)
		var slope := lerpf(a["slope"], b["slope"], t)
		row.white = clampf(0.75 * smoothstep(0.95, 1.9, froude) + 0.75 * smoothstep(0.09, 0.34, slope), 0.0, 1.0)
		out.append(row)
	for row: Row in out:
		var mid := (row.bank[0] + row.bank[1]) * 0.5
		for side: int in 2:
			row.wide[side] = mid.distance_to(row.bank[side])
	for turn: int in ROUND:
		for side: int in 2:
			var before := out[0].bank[side]
			for k: int in range(1, count):
				var here := out[k].bank[side]
				out[k].bank[side] = before * 0.25 + here * 0.5 + out[k + 1].bank[side] * 0.25
				before = here
	for row: Row in out:
		row.mid = (row.bank[0] + row.bank[1]) * 0.5
		for side: int in 2:
			_touch(row, side)
	for side: int in 2:
		_trim(out, side)
	# 굽이의 안쪽에서 줄이 서로 넘어가 면이 접히지 않게 한다. 한 점에 모으면 넓이가 없는 삼각형이 남으므로 조금씩 나아간다.
	for k: int in range(1, count + 1):
		var way := (out[mini(k + 1, count)].mid - out[k - 1].mid).normalized()
		for side: int in 2:
			if (out[k].shore[side] - out[k - 1].shore[side]).dot(way) < CREEP:
				out[k].shore[side] = out[k - 1].shore[side] + way * CREEP
			if (out[k].tuck[side] - out[k - 1].tuck[side]).dot(way) < CREEP:
				out[k].tuck[side] = out[k - 1].tuck[side] + way * CREEP
				out[k].rim[side] = minf(out[k].rim[side], out[k - 1].rim[side])
	return out


## 가운데에서 side 쪽으로 수면이 실제 지면에 닿는 자리.
func _touch(row: Row, side: int) -> void:
	var way := row.mid.direction_to(row.bank[side])
	var far := row.mid.distance_to(row.bank[side])
	var wet := far
	var dry := INF
	if _height(row.mid + way * far) >= row.up:
		while wet > PROBE * 2.0 and _height(row.mid + way * wet) >= row.up:
			dry = wet
			wet -= PROBE
	else:
		var most := maxf(far, row.wide[side]) + OVER
		while wet < most:
			if _height(row.mid + way * (wet + PROBE)) >= row.up:
				dry = wet + PROBE
				break
			wet += PROBE
	if dry == INF:  # 둑이 없는 쪽. 적힌 폭에서 얇아지며 땅에 내려앉는다
		far = maxf(far, row.wide[side])
		row.open[side] = true
		row.shore[side] = row.mid + way * far
		row.tuck[side] = row.mid + way * (far + SKIRT)
		row.rim[side] = minf(row.up, _height(row.tuck[side])) - 0.02
		return
	for n: int in 4:
		var at := (wet + dry) * 0.5
		if _height(row.mid + way * at) < row.up:
			wet = at
		else:
			dry = at
	row.shore[side] = row.mid + way * dry
	var tuck := dry + TUCK
	while tuck > dry + 0.06 and _height(row.mid + way * tuck) < row.up:  # 낮은 둑의 뒤로 새지 않는다
		tuck -= 0.05
	row.tuck[side] = row.mid + way * tuck
	row.rim[side] = minf(row.up, _height(row.tuck[side]))


## 판판한 데서는 1 cm 물이 단면 하나에서 몇 미터씩 퍼진다. 그런 줄은 물이 차 있는 데까지로 줄이고 앞뒤의 물가와 부드럽게 잇는다.
func _trim(rows: Array[Row], side: int) -> void:
	var spread := PackedFloat32Array()  # 줄인 물가까지의 거리. 그대로 둘 줄은 0이다
	for row: Row in rows:
		var arm := row.shore[side] - row.mid
		var long := arm.length()
		var full := filled(row, side)
		spread.append(full + 0.3 if not row.open[side] and long - full > FAN else 0.0)
	for turn: int in 2:
		for n: int in rows.size() - 1:
			var k := n + 1 if turn == 0 else rows.size() - 2 - n
			var by := k - 1 if turn == 0 else k + 1
			if spread[k] > 0.0:
				var near := spread[by] if spread[by] > 0.0 else rows[by].mid.distance_to(rows[by].shore[side])
				spread[k] = minf(spread[k], near + FLARE)
	for k: int in rows.size():
		if spread[k] > 0.0:
			var way := rows[k].mid.direction_to(rows[k].shore[side])
			rows[k].open[side] = true
			rows[k].shore[side] = rows[k].mid + way * spread[k]
			rows[k].tuck[side] = rows[k].mid + way * (spread[k] + SKIRT)
			rows[k].rim[side] = minf(rows[k].up, _height(rows[k].tuck[side])) - 0.02


## 줄의 가운데에서 한쪽으로 눈에 띄게 물이 차 있는 데까지의 거리.
func filled(row: Row, side: int) -> float:
	var arm := row.shore[side] - row.mid
	var long := arm.length()
	var far := 0.0
	var gap := 0.0
	var at := 0.0
	while at < long and gap < 0.45:
		at += 0.15
		if row.up - _height(row.mid + arm * (at / long)) >= FILMY:
			far = at
			gap = 0.0
		else:
			gap += 0.15
	return minf(far, long)


## 띠의 두 끝. 낙수를 받는 쪽은 바위 밑까지 잇고, 땅에서 나거나 스미는 끝은 좁아지며 지워지고, 지류는 본류의 물에 풀린다.
func _close(strip: Dictionary) -> void:
	var rows: Array[Row] = strip["rows"]
	for tail: bool in [false, true]:
		var end := rows[-1 if tail else 0]
		var way := (end.mid - rows[-2 if tail else 1].mid).normalized()
		var more: Array[Row] = []
		match strip["tail" if tail else "head"]:
			"fall":
				if not tail:
					more = [end.moved(way * 0.45, 1.0, 0.0), end.moved(way * 0.9, 1.0, 0.0)]
					more[0].under = true
					more[1].under = true
					more[1].shut = true
			"soil":
				more = [end.moved(way * 0.3, 0.86, 0.35), end.moved(way * 0.6, 0.6, 0.7), end.moved(way * 0.85, 0.25, 1.0)]
		if tail:
			rows.append_array(more)
		else:
			for row: Row in more:
				row.run = end.run - row.mid.distance_to(end.mid)
				rows.push_front(row)


func _emit(strip: Dictionary) -> void:
	var rows: Array[Row] = strip["rows"]
	var main: Array[Row] = []
	var from := 0
	if strip["tail"] == "join":
		main = _rows[strip["into"]]
		var meets: float = _starts[strip["into"]] + strip["meets"]
		while from < main.size() - 2 and main[from].run < meets - 14.0:
			from += 1
	for n: int in rows.size():
		var row := rows[n]
		var other: Array[Row] = []
		if not main.is_empty() and rows[-1].run - row.run < 9.0:
			other = main.slice(from, mini(from + 56, main.size()))
		var half := Vector2(row.mid.distance_to(row.shore[0]), row.mid.distance_to(row.shore[1]))
		row.first = _film.points.size()
		_spot(row, row.tuck[0], row.rim[0], -1.0, half.x, other)
		for i: int in range(LANES.size() - 1, -1, -1):
			_spot(row, row.mid.lerp(row.shore[0], LANES[i]), row.up, -SHORE * LANES[i], half.x, other)
		_spot(row, row.mid, row.up, 0.0, (half.x + half.y) * 0.5, other)
		for i: int in LANES.size():
			_spot(row, row.mid.lerp(row.shore[1], LANES[i]), row.up, SHORE * LANES[i], half.y, other)
		_spot(row, row.tuck[1], row.rim[1], 1.0, half.y, other)
		if n > 0:
			_film.row(BANDS)


func _spot(row: Row, p: Vector2, y: float, u: float, half: float, other: Array[Row]) -> void:
	var fade := row.fade
	if row.open[0 if u < 0.0 else 1]:
		fade = maxf(fade, smoothstep(0.70, 0.98, absf(u)))
	var land := _height(p)
	# 고르게 편 가운데가 실제 물골을 조금 벗어나 낮은 모래턱에 걸린다. 그 위로도 물이 얇게 넘어 흐름이 끊기지 않는다.
	if absf(u) < 0.5 and row.up - land < CREST and row.up - land > -0.12:
		y = land + CREST
	var depth := 0.0 if row.shut else (y - land if y > row.up else row.up - land)
	if not other.is_empty():
		var cover := _under(p, other)
		if cover.x > 0.0:
			fade = maxf(fade, smoothstep(0.1, MEET, cover.x))
			y = lerpf(y, cover.y + 0.012, fade)
	_film.point(Vector3(p.x, y, p.y), Vector2(u, row.run), Vector2(depth, row.speed),
		Vector4(half, row.white, 0.0, fade))


## 본류의 물가에서 안으로 들어온 거리와 그 자리의 수면. 물 밖이면 음수다.
static func _under(p: Vector2, rows: Array[Row]) -> Vector2:
	var out := Vector2(-1.0, 0.0)
	for n: int in rows.size() - 1:
		var a := rows[n]
		var b := rows[n + 1]
		var way := b.mid - a.mid
		var t := (p - a.mid).dot(way) / maxf(way.length_squared(), 1e-6)
		if t < -0.05 or t > 1.05:
			continue
		t = clampf(t, 0.0, 1.0)
		var mid := a.mid.lerp(b.mid, t)
		var off := p - mid
		for side: int in 2:
			var arm := a.shore[side].lerp(b.shore[side], t) - mid
			var far := off.dot(arm.normalized())
			if far >= 0.0 and arm.length() - far > out.x:
				out = Vector2(arm.length() - far, lerpf(a.up, b.up, t))
	return out
