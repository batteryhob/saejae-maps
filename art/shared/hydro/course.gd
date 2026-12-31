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
const JOLT := 0.45  # 한 줄 내려가는 동안 한쪽 물가가 이보다 더 드나들면 번개처럼 꺾인 것이다
const SLANT := 0.6  # 꺾인 물가를 이을 때 한 줄에 벌어지는 폭
const SHOAL := 0.1  # 물가를 당기는 얕은 물. 더 깊은 물의 가장자리는 둑이 정한 것이라 당기면 물벽이 선다
const CHUTE := 0.08  # 벽이 없는 턱에서 물막에 보태는 두께. 4 cm까지 얇아진 물막은 바닥의 몇 cm에 폭이 반으로 줄었다 늘었다 한다
const TUCK := 0.25  # 둑 속으로 묻는 폭
const SKIRT := 0.25  # 막아 주는 둑이 없는 쪽에서 물막이 땅까지 내려앉는 폭. water.at()이 젖은 것으로 치는 폭과 같다
const CREST := 0.03  # 모래턱을 넘는 물의 두께
const CREEP := 0.006  # 굽이의 안쪽에 몰린 줄이 한 줄마다 나아가는 거리
const MEET := 1.3  # 지류의 붓질이 본류의 물에 풀리는 거리
const MELT := MEET + 0.2  # 여기까지 들어온 지류는 남김없이 풀렸다
const LAP := 1.1  # 어귀에서 본류를 지류 밑으로 더 까는 거리. 물가의 선(current.gdshaderinc의 waterline)이 그물의 변에서 물러서는 가장 큰 폭보다 길다
const EASE := 0.4  # 어귀의 모서리에서 한 줄마다 제 물가로 돌아가는 폭
const MOUTH := 14.0  # 합류점에서 본류의 위아래로 살피는 거리
const SPLAY := 0.2  # 어귀에서 1 m 나아가는 동안 지류의 물가가 벌어지는 폭
const SILL := 0.12  # 제 수면보다 이만큼 높은 턱까지는 위에서 온 물이 얇게 넘는다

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
	var sill: Array[float] = [-INF, -INF]  # 턱을 넘는 쪽에서 물이 오를 수 있는 높이
	var lap: Array[float] = [0.0, 0.0]  # 어귀에서 본류가 제 물가를 넘어 지류 밑으로 깔린 거리
	var over: Array[Row] = []  # 그 위에 놓인 지류의 줄들
	var past := 0.0  # 측량한 끝에서 본류의 물에 다 풀리는 줄까지 지류가 나아간 몫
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

var ledge := 6  # 끝자락 앞에서 튀는 줄을 살피는 줄 수. lay()를 부르기 전에 적는다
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
		var joins := PackedFloat64Array()  # 이 띠에서 두 물이 만나는 자리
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
			for other: String in water.reach(id)["up"]:
				if water.reach(other)["river"] != river["id"]:
					joins.append(_starts[id] + water.reach(other)["meets"])
			if not drops.has(id) and id != ids[-1]:
				continue
			var tail := "fall" if drops.has(id) else ("join" if river["into"] != "" else _brink(cuts[-1], bounds))
			if tail == "join":
				joins.append(runs[-1])
			var rows := _resample(cuts, runs, drops.has(id), joins)
			if drops.has(id):
				ends[id] = rows[-1]
			heads.append(held[0])
			for key: String in held:
				_rows[key] = rows
			strips.append({"rows": rows, "head": "fall" if fed.has(held[0]) else _brink(cuts[0], bounds), "tail": tail,
				"into": river["into"], "meets": water.reach(id)["meets"]})
			cuts = []
			runs = PackedFloat64Array()
			joins = PackedFloat64Array()
			held = []
	for strip: Dictionary in strips:
		_close(strip)
	for strip: Dictionary in strips:
		if strip["tail"] == "join":
			_join(strip)
	for strip: Dictionary in strips:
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
		var up := minf(pos.y + CHUTE, top["surface"])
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
## to_lip이면 낙차로 끝나는 띠라 끝자락을 목에 넘긴다. joins는 이 띠에서 두 물이 만나는 자리의 run이다.
func _resample(cuts: Array[Dictionary], runs: PackedFloat64Array, to_lip: bool, joins: PackedFloat64Array) -> Array[Row]:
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
	# 목에 넘길 줄은 다듬기 전의 물가로 고른다. 홀로 파인 줄은 _ease보다 먼저 메워야 앞뒤 물가가 그 홈에 맞춰 좁아지지 않는다.
	if to_lip:
		_hand_over(out)
	for side: int in 2:
		_trim(out, side)
		_spill(out, side)
		_ease(out, side, joins)
		_order(out, side)
	return out


## 굽이의 안쪽에서 줄이 서로 넘어가 면이 접히지 않게 한다. 한 점에 모으면 넓이가 없는 삼각형이 남으므로 조금씩 나아간다.
static func _order(rows: Array[Row], side: int) -> void:
	for k: int in range(1, rows.size()):
		var way := (rows[mini(k + 1, rows.size() - 1)].mid - rows[k - 1].mid).normalized()
		if (rows[k].shore[side] - rows[k - 1].shore[side]).dot(way) < CREEP:
			rows[k].shore[side] = rows[k - 1].shore[side] + way * CREEP
		if (rows[k].tuck[side] - rows[k - 1].tuck[side]).dot(way) < CREEP:
			rows[k].tuck[side] = rows[k - 1].tuck[side] + way * CREEP
			rows[k].rim[side] = minf(rows[k].rim[side], rows[k - 1].rim[side])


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
	_bury(row, side, way, dry)


## 가운데에서 far만큼 나간 자리를 물가로 삼고 그 바깥을 땅속으로 묻는다.
func _bury(row: Row, side: int, way: Vector2, far: float) -> void:
	row.shore[side] = row.mid + way * far
	var tuck := far + TUCK
	while tuck > far + 0.06 and _height(row.mid + way * tuck) < row.up:  # 낮은 둑의 뒤로 새지 않는다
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


## 한두 줄만 홀로 파인 물가를 메운다. 단면 하나가 얕은 턱에 걸리거나 얇은 물을 혼자 줄이면 물가가 쐐기로 베인다. 물은 윗줄의 높이로 내려와
## 그 턱을 넘으므로, 앞뒤 물가를 이은 데까지 그보다 낮은 땅을 얇게 덮는다. 더 높은 바위는 그대로 물 밖에 남는다.
func _spill(rows: Array[Row], side: int) -> void:
	var last := rows.size() - 1
	var arms := PackedFloat32Array()
	for row: Row in rows:
		arms.append(row.mid.distance_to(row.shore[side]))
	var wide := PackedFloat32Array()
	for k: int in rows.size():
		wide.append(maxf(arms[k], maxf(arms[maxi(k - 1, 0)], arms[mini(k + 1, last)])))
	for k: int in range(1, last):
		var goal := minf(wide[k], minf(wide[k - 1], wide[k + 1]))
		var row := rows[k]
		var over := minf(maxf(rows[k - 1].up, rows[k - 1].sill[side]), row.up + SILL)
		var way := row.mid.direction_to(row.shore[side])
		var far := arms[k]
		while far < goal and _height(row.mid + way * minf(far + 0.05, goal)) < over:
			far = minf(far + 0.05, goal)
		if far - arms[k] < PROBE:
			continue
		row.sill[side] = over
		row.open[side] = rows[k - 1].open[side] and rows[k + 1].open[side]
		_bury(row, side, way, far)


## 둑이 끝나고 너럭으로 나온 물은 얇게 퍼져 물가가 한 줄마다 튄다. 거기서 끊지 않고, 둑이 물을 가두는 줄을 목에 넘긴다. 튀기 바로 앞줄은
## 둑이 끝나는 모서리에 걸려 있으므로 함께 버린다.
func _hand_over(rows: Array[Row]) -> void:
	var lip := rows[-1].run
	while rows.size() > 4 and rows[-1].run > lip - HANDOFF:
		rows.pop_back()
	for n: int in range(maxi(rows.size() - ledge, 5), rows.size()):
		for side: int in 2:
			if absf(_arm(rows[n], side) - _arm(rows[n - 1], side)) > JOLT:
				rows.resize(n - 1)
				return


## 번개처럼 꺾인 물가를 잇는다. 얕은 물은 바닥의 몇 cm에 폭이 줄마다 튄다. 좁은 쪽의 폭은 두고 넓은 쪽을 SLANT만큼씩 줄여 맞춘 다음 모서리를
## 둥글린다. 어느 줄도 제 물가보다 넓히지 않으므로 물이 둑 밖으로 나가지 않는다. JOLT보다 덜 드나드는 물가와 깊은 물은 그대로 둔다.
## 합류점(joins)에서 MOUTH 안은 _join이 두 물을 잇는 자리라 당기지 않고 넘긴다.
func _ease(rows: Array[Row], side: int, joins: PackedFloat64Array) -> void:
	var last := rows.size() - 1
	var wide := PackedFloat32Array()
	var least := PackedFloat32Array()  # 여기까지만 당긴다
	for row: Row in rows:
		wide.append(_arm(row, side))
		var calm := false  # 합류점 둘레
		for join: float in joins:
			calm = calm or absf(row.run - join) <= MOUTH
		least.append(wide[-1] if calm else _shoal(row, side))
	var eased := wide.duplicate()
	for turn: int in 2:
		var held := false
		for n: int in last:
			var k := n + 1 if turn == 0 else last - 1 - n
			var by := k - 1 if turn == 0 else k + 1
			var most := eased[by] + (SLANT if held else 0.0)
			held = wide[k] > most if held else wide[k] - wide[by] > JOLT
			if held:
				eased[k] = clampf(most, least[k], eased[k])
	var bent := PackedByteArray()  # 당긴 줄과 그 앞뒤 두 줄
	bent.resize(rows.size())
	for k: int in rows.size():
		if eased[k] < wide[k]:
			for near: int in range(maxi(k - 2, 0), mini(k + 2, last) + 1):
				bent[near] = 1
	for turn: int in 2:
		var before := eased.duplicate()
		for k: int in range(1, last):
			if bent[k]:
				eased[k] = clampf(before[k - 1] * 0.25 + before[k] * 0.5 + before[k + 1] * 0.25, least[k], wide[k])
	for k: int in rows.size():
		if wide[k] - eased[k] > 0.01:
			var row := rows[k]
			var way := row.mid.direction_to(row.shore[side])
			row.shore[side] = row.mid + way * eased[k]
			row.tuck[side] = row.mid + way * (eased[k] + SKIRT)
			row.rim[side] = minf(row.up, _height(row.tuck[side])) - 0.02


## 물가에서 안으로 SHOAL보다 얕은 물이 이어지는 끝. 줄의 가운데에서 잰 거리다.
func _shoal(row: Row, side: int) -> float:
	var way := row.mid.direction_to(row.shore[side])
	var far := _arm(row, side)
	while far > PROBE and row.up - _height(row.mid + way * (far - PROBE)) < SHOAL:
		far -= PROBE
	return far


static func _arm(row: Row, side: int) -> float:
	return row.mid.distance_to(row.shore[side])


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


## 지류의 어귀. 측량한 지류는 물이 만나는 자리에서 그치고, 본류의 물가는 거기서 둑 없이 열린다. 저마다 제 끝을 지우면 그 사이로 땅이
## 드러나고 마지막 단면의 곧은 변이 남는다. 그래서 지류는 온 폭이 본류의 물에 풀리는 줄까지 흐르던 쪽으로 더 가고, 본류는 지류 밑으로
## 더 깔린다. 지류가 지워지는 자리에는 언제나 본류의 물이 차 있다.
func _join(strip: Dictionary) -> void:
	var rows: Array[Row] = strip["rows"]
	var main: Array[Row] = _rows[strip["into"]]
	var meets: float = _starts[strip["into"]] + strip["meets"]
	var from := 0
	while from < main.size() - 2 and main[from].run < meets - MOUTH:
		from += 1
	var near: Array[Row] = main.slice(from, mini(from + ceili(2.0 * MOUTH / STRIDE), main.size()))
	var above := rows[maxi(rows.size() - 11, 0)]  # 본류에 닿기 전의 지류
	var close := near[0]
	for row: Row in near:
		if row.mid.distance_squared_to(above.mid) < close.mid.distance_squared_to(above.mid):
			close = row
	var side := 0 if (above.mid - close.mid).dot(close.shore[0] - close.mid) > 0.0 else 1
	strip["near"] = near
	strip["side"] = side
	_reach(rows, near, side)
	_lay_under(near, side, rows.slice(-mini(rows.size(), ceili(MOUTH / STRIDE))))


## 끝줄의 세 점이 저마다 본류의 물에 다 풀릴 때까지 나아간다. 먼저 든 쪽은 조금만, 아직 둑에 있는 쪽은 많이 가므로 줄이 부채처럼 돌아
## 본류의 물가와 나란히 선다.
func _reach(rows: Array[Row], near: Array[Row], side: int) -> void:
	var end := rows[-1]
	var way := (end.mid - rows[maxi(rows.size() - 4, 0)].mid).normalized()
	var paths: Array[Vector2] = []
	var longest := 0.0
	for at: Vector2 in [end.shore[0], end.shore[1], end.mid]:
		var course := (way + end.mid.direction_to(at) * SPLAY).normalized()
		var far := 0.0
		while far < 6.0 and _within(at + course * far, near, side).x < MELT:
			far += 0.05
		longest = maxf(longest, far)
		paths.append(course * far)
	if longest == 0.0:
		return
	var count := ceili(longest / STRIDE)
	for path: int in 3:  # 이미 다 든 점도 조금은 나아가야 넓이가 없는 면이 남지 않는다
		if paths[path].length() < 0.05 * count:
			paths[path] = way * 0.05 * count
	for k: int in range(1, count + 1):
		var row := end.moved(paths[2] * k / count, 1.0, 0.0)
		for bank: int in 2:
			var shore := end.shore[bank] + paths[bank] * k / count
			_bury(row, bank, row.mid.direction_to(shore), row.mid.distance_to(shore))
		row.run = rows[-1].run + row.mid.distance_to(rows[-1].mid)
		row.past = float(k) / count
		rows.append(row)


## 지류의 그물이 덮은 데까지 본류의 물가를 그 밑으로 넓힌다. 어귀의 두 모서리에서는 두 물이 다 땅에 바로 닿아야 저마다 물러선 물가가
## 부딪쳐 부서지지 않는다.
func _lay_under(near: Array[Row], side: int, over: Array[Row]) -> void:
	var under := PackedFloat32Array()  # 지류가 덮은 거리
	for row: Row in near:
		var way := row.mid.direction_to(row.shore[side])
		var far := 0.0
		for n: int in ceili(LAP / 0.1):
			var at := _within(row.shore[side] + way * 0.1 * (n + 1), over, 0)
			if at.x > 0.0 and at.x < at.w:
				far = minf(0.1 * (n + 1), LAP)
			elif far > 0.0 or n >= 4:
				break
		under.append(far)
		if far > 0.0:
			row.over = over
	var inside: Array[PackedFloat32Array] = []
	for bank: int in 2:
		inside.append(PackedFloat32Array())
		for row: Row in over:
			inside[bank].append(LAP if _within(row.shore[bank], near, side).x > -0.15 else 0.0)
	_widen(near, side, under, under)
	var none := PackedFloat32Array()
	none.resize(over.size())
	for bank: int in 2:
		_widen(over, bank, none, inside[bank])


## 물가를 sure만큼 넓히고, 거기서 want까지는 땅이 수면보다 높은 동안만 둑 속으로 더 묻는다. want는 이웃한 줄로 갈 때마다 EASE씩 준다.
func _widen(rows: Array[Row], side: int, sure: PackedFloat32Array, want: PackedFloat32Array) -> void:
	var goal := want.duplicate()
	for n: int in range(1, goal.size()):
		goal[n] = maxf(goal[n], goal[n - 1] - EASE)
	for n: int in range(goal.size() - 2, -1, -1):
		goal[n] = maxf(goal[n], goal[n + 1] - EASE)
	for n: int in rows.size():
		var row := rows[n]
		var way := row.mid.direction_to(row.shore[side])
		var far := sure[n]
		while far < goal[n] and _height(row.shore[side] + way * minf(far + 0.05, goal[n])) >= row.up:
			far = minf(far + 0.05, goal[n])
		if far > row.lap[side]:
			row.lap[side] = far
			row.open[side] = row.open[side] and sure[n] == 0.0
			_bury(row, side, way, row.mid.distance_to(row.shore[side]) + far)
	_order(rows, side)


func _emit(strip: Dictionary) -> void:
	var rows: Array[Row] = strip["rows"]
	var none: Array[Row] = []
	for n: int in rows.size():
		var row := rows[n]
		var near: Array[Row] = strip["near"] if strip.has("near") and rows[-1].run - row.run < MOUTH else none
		var side: int = strip.get("side", 0)
		var half := Vector2(row.mid.distance_to(row.shore[0]), row.mid.distance_to(row.shore[1]))
		row.first = _film.points.size()
		_spot(row, row.tuck[0], row.rim[0], -1.0, half.x, near, side)
		for i: int in range(LANES.size() - 1, -1, -1):
			_spot(row, row.mid.lerp(row.shore[0], LANES[i]), row.up, -SHORE * LANES[i], half.x, near, side)
		_spot(row, row.mid, row.up, 0.0, (half.x + half.y) * 0.5, near, side)
		for i: int in LANES.size():
			_spot(row, row.mid.lerp(row.shore[1], LANES[i]), row.up, SHORE * LANES[i], half.y, near, side)
		_spot(row, row.tuck[1], row.rim[1], 1.0, half.y, near, side)
		if n > 0:
			_film.row(BANDS)


## near와 side는 이 줄이 드는 본류의 줄들과 그쪽 물가다. 본류에 들지 않는 줄은 비어 있다.
func _spot(row: Row, p: Vector2, y: float, u: float, half: float, near: Array[Row], side: int) -> void:
	var bank := 0 if u < 0.0 else 1
	var fade := row.fade
	if row.open[bank]:
		fade = maxf(fade, smoothstep(0.70, 0.98, absf(u)))
	var land := _height(p)
	# 고르게 편 가운데가 실제 물골을 조금 벗어나 낮은 모래턱에 걸린다. 그 위로도 물이 얇게 넘어 흐름이 끊기지 않는다.
	if absf(u) < 0.5 and row.up - land < CREST and row.up - land > -0.12:
		y = land + CREST
	elif absf(u) < 0.99 and land < row.sill[bank]:
		y = maxf(y, minf(land + CREST, row.sill[bank]))
	if not row.over.is_empty() and absf(u) * half / SHORE > half - row.lap[bank]:
		var above := _within(p, row.over, 0)
		if above.x > 0.0 and above.x < above.w:  # 지류보다 높으면 반쯤 지워진 본류가 지류를 가려 그 틈으로 땅이 비친다
			y = minf(y, above.z - 0.012)
	if not near.is_empty():
		var cover := _within(p, near, side)
		if cover.x > 0.0:
			fade = maxf(fade, smoothstep(0.1, MEET, cover.x) + 0.2 * smoothstep(MEET, MELT, cover.x))
		if cover.w > 0.0:
			var level := cover.z + 0.012  # 두 물이 겹치는 데서는 지류가 언제나 위다. 본류보다 낮으면 가려진 채 함께 지워진다
			y = lerpf(y, level, maxf(minf(fade, 1.0) if cover.x > 0.0 else 0.0, smoothstep(0.0, 0.6, row.past)))
			y = maxf(y, level - 0.15 * maxf(-cover.x, 0.0))
		if row.past > 0.0 and absf(u) < 0.99:
			y = maxf(y, land + CREST)
	var depth := 0.0 if row.shut else (y - land if y > row.up or row.past > 0.0 else row.up - land)
	_film.point(Vector3(p.x, y, p.y), Vector2(u, row.run), Vector2(depth, row.speed),
		Vector4(half, row.white, 0.0, fade))


## 줄들의 side 쪽 물가에서 안으로 들어온 거리(물 밖이면 음수), 그 물가를 더 깐 거리, 그 자리의 수면, 온 폭. 만나는 줄이 없으면 폭이 0이다.
## 건너편 물가로 갈수록 거리가 도로 줄지 않으므로 다 풀린 지류가 다시 나타나지 않는다.
static func _within(p: Vector2, rows: Array[Row], side: int) -> Vector4:
	var out := Vector4(-INF, 0.0, 0.0, 0.0)
	for n: int in rows.size() - 1:
		var a := rows[n]
		var b := rows[n + 1]
		var arm := a.shore[1 - side] - a.shore[side]
		var turn := b.shore[1 - side] - b.shore[side] - arm
		var step := b.shore[side] - a.shore[side]
		var off := p - a.shore[side]
		# 두 줄 사이에서 p를 지나는 가로줄. off - t·step이 arm + t·turn과 나란한 t를 찾는다.
		var x := -step.cross(turn)
		var y := off.cross(turn) - step.cross(arm)
		var z := off.cross(arm)
		var root := y * y - 4.0 * x * z
		if root < 0.0:
			continue
		var q := -0.5 * (y + (sqrt(root) if y >= 0.0 else -sqrt(root)))
		for t: float in [z / q if absf(q) > 1e-9 else INF, q / x if absf(x) > 1e-9 else INF]:
			if t < -0.0001 or t > 1.0001:
				continue
			var line := arm + turn * t
			var wide := line.length()
			var far := (off - step * t).dot(line / maxf(wide, 1e-6))
			var lap := lerpf(a.lap[side], b.lap[side], t)
			if far <= wide + 0.05 and far - lap > out.x:
				out = Vector4(far - lap, lap, lerpf(a.up, b.up, t), wide)
	return out
