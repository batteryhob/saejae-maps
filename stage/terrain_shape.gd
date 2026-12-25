extends RefCounted
## Stage data in, one height grid out. No nodes here.
##
## The authored lines work like wires under a soap film: every path, stream, wall and land
## line holds its height and the ground relaxes between them. Slopes run straight from line
## to line, as drawn, with no mound or trench around any one of them. Relief, stream beds,
## treads and wall breaks then go on top, in contract order. Later wins.

const Cliff := preload("res://stage/terrain_cliff.gd")

const CELL := 1.5
const TILE := 64  # cells per mesh and collider tile
const LEVELS := 5  # the film starts on a grid 2^5 times coarser
const SWEEPS := [6, 12, 20, 30, 40, 60]  # per level, finest first
const BAND := 16  # grid rows per worker task
const REACH := 16.0  # metres past an edge where distances stay exact
const FAR := 99.0
const LAYER := 13.0  # rise of one rock band on steep open slopes

var cells := Vector2i.ZERO  # the part of the grid inside bounds
var nx := 0
var nz := 0
var ox := 0.0
var oz := 0.0
var h := PackedFloat32Array()
var path := PackedFloat32Array()  # metres to the nearest path edge, negative on it
var wet := PackedFloat32Array()  # metres to the nearest water edge, negative in it
var bare := PackedFloat32Array()  # trodden earth, 0 to 1
var tone := PackedFloat32Array()  # -1 pine grove, +1 reeds
var seam := PackedByteArray()  # 1 under a cliff cap, 2 on its rim
var cliffs: Array = []

var _trail := PackedFloat32Array()  # stride 8: ax az ay bx bz by half open-ends
var _stream := PackedFloat32Array()
var _land := PackedFloat32Array()  # stride 7: ax az ay ex ez ey pull
var _zones := PackedFloat32Array()  # stride 8: x z y r gx gz level paint
var _trail_y := PackedFloat32Array()
var _trail_half := PackedFloat32Array()
var _water_y := PackedFloat32Array()
var _water_half := PackedFloat32Array()
var _wall := PackedFloat32Array()  # metres to the nearest cliff foot line
var _base := PackedFloat32Array()  # the settled film

var _film := PackedFloat32Array()
var _rough := PackedFloat32Array()  # the film one level coarser
var _held := PackedByteArray()
var _wide := 0
var _deep := 0
var _skip := 1
var _odd := 0

var _crag := FastNoiseLite.new()
var _soft := FastNoiseLite.new()


static func each(count: int, task: Callable) -> void:
	if count > 0:
		WorkerThreadPool.wait_for_group_task_completion(
				WorkerThreadPool.add_group_task(task, count, -1, true))


func build(data: Dictionary) -> void:
	var bounds: Rect2 = data["bounds"]
	_measure(bounds)
	_read(data)
	each(cliffs.size(), _survey)
	for c: Cliff in cliffs:
		for k in c.nodes.size():
			_wall[c.nodes[k]] = minf(_wall[c.nodes[k]], absf(c.spots[k].x))
	var bands := ceili(nz / float(BAND))
	each(bands, _measure_edges)
	_stretch()
	_tilt_zones()
	each(bands, _compose)
	for c: Cliff in cliffs:
		_carve(c)


## Same split as HeightMapShape3D: the diagonal joins (x+1, z) and (x, z+1).
func sample(grid: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x - ox) / CELL, 0.0, nx - 1.001)
	var fz := clampf((z - oz) / CELL, 0.0, nz - 1.001)
	var i := int(fz) * nx + int(fx)
	fx -= int(fx)
	fz -= int(fz)
	var b := grid[i + 1]
	var c := grid[i + nx]
	if fx + fz <= 1.0:
		var a := grid[i]
		return a + (b - a) * fx + (c - a) * fz
	var d := grid[i + nx + 1]
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func _measure(bounds: Rect2) -> void:
	# Whole groups of four cells, so a distant tile can drop to every fourth vertex.
	cells = Vector2i(ceili(bounds.size.x / (CELL * 4.0)), ceili(bounds.size.y / (CELL * 4.0))) * 4
	var block := 1 << LEVELS
	nx = ceili(cells.x / float(block)) * block + 1
	nz = ceili(cells.y / float(block)) * block + 1
	ox = bounds.position.x
	oz = bounds.position.y
	h = _filled(nx * nz, 0.0)
	path = _filled(nx * nz, FAR)
	wet = _filled(nx * nz, FAR)
	bare = _filled(nx * nz, 0.0)
	tone = _filled(nx * nz, 0.0)
	_trail_y = _filled(nx * nz, 0.0)
	_trail_half = _filled(nx * nz, 0.0)
	_water_y = _filled(nx * nz, 0.0)
	_water_half = _filled(nx * nz, 0.0)
	_wall = _filled(nx * nz, FAR)
	seam.resize(nx * nz)
	seam.fill(0)

	_crag.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_crag.seed = 1411
	_crag.frequency = 1.0 / 110.0
	_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_crag.fractal_octaves = 3
	_crag.domain_warp_enabled = true
	_crag.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
	_crag.domain_warp_amplitude = 20.0
	_crag.domain_warp_frequency = 1.0 / 140.0
	_soft.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_soft.seed = 77
	_soft.frequency = 1.0 / 38.0
	_soft.fractal_octaves = 2


static func _filled(count: int, value: float) -> PackedFloat32Array:
	var grid := PackedFloat32Array()
	grid.resize(count)
	grid.fill(value)
	return grid


# --- reading the data ---

func _read(data: Dictionary) -> void:
	for item: Dictionary in data.get("cliffs", []):
		cliffs.append(Cliff.new(item))
	for item: Dictionary in data.get("land", []):
		var pts: PackedVector3Array = item["pts"]
		var r: float = item["r"]
		for i in maxi(1, pts.size() - 1):
			var a := pts[i]
			var run := pts[mini(i + 1, pts.size() - 1)] - a
			# Where lines crowd one node, the narrower one was drawn for that spot.
			_land.append_array(PackedFloat32Array([a.x, a.z, a.y, run.x, run.z, run.y, 1.0 / r]))
	for item: Dictionary in data.get("paths", []):
		var pts: PackedVector3Array = item["pts"]
		var width: float = item["width"]
		_trail.append_array(_lay(_curve(pts), width * 0.5, false))
	for item: Dictionary in data.get("water", []):
		var pts: PackedVector3Array = item["pts"]
		var width: float = item["width"]
		_stream.append_array(_lay(pts, width * 0.5, true))
	for item: Dictionary in data.get("zones", []):
		var pos: Vector3 = item["pos"]
		var r: float = item["r"]
		var kind: String = item["kind"]
		var level := 1.0 if kind == "combat" or kind == "clear" else 0.0
		var paint := 0.0
		match kind:
			"combat": paint = 0.55
			"clear": paint = 0.8
			"grove": paint = -1.0
			"reeds": paint = 1.0
		_zones.append_array(PackedFloat32Array([pos.x, pos.z, pos.y, r, 0.0, 0.0, level, paint]))


## Rounds the corners of an authored trail. Height stays linear with distance walked,
## except across a wall, where each side stays level and the climb is left to the cliff.
func _curve(pts: PackedVector3Array) -> PackedVector3Array:
	var line := PackedVector3Array()
	var last := pts.size() - 1
	for i in last:
		var a := pts[i]
		var b := pts[i + 1]
		var span := Vector2(b.x - a.x, b.z - a.z).length()
		var ta := _heading(pts[maxi(i - 1, 0)], b) * span * 0.8
		var tb := _heading(a, pts[mini(i + 2, last)]) * span * 0.8
		var walled := _wall_on(a.x, a.z, b.x, b.z).y > 1.0
		var count := maxi(1, roundi(span / 9.0))
		var spots := PackedVector3Array()
		var walked := PackedFloat32Array()
		var total := 0.0
		for k in count + 1:
			var t := float(k) / count
			var p := (a * ((2.0 * t - 3.0) * t * t + 1.0) + ta * (((t - 2.0) * t + 1.0) * t)
					+ b * ((3.0 - 2.0 * t) * t * t) + tb * ((t - 1.0) * t * t))
			if k > 0:
				total += Vector2(p.x - spots[k - 1].x, p.z - spots[k - 1].z).length()
			spots.append(p)
			walked.append(total)
		for k in count:
			var p := spots[k]
			if walled:
				p.y = b.y if _wall_on(a.x, a.z, p.x, p.z).y > 1.0 else a.y
			else:
				p.y = lerpf(a.y, b.y, walked[k] / maxf(total, 0.001))
			line.append(p)
	line.append(pts[last])
	return line


static func _heading(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()


## Flattens a polyline into segments and splits any that cross a wall, so no ramp fills it.
## `open` marks water, whose two ends must close against a bank.
func _lay(line: PackedVector3Array, half: float, open: bool) -> PackedFloat32Array:
	var segs := PackedFloat32Array()
	var last := line.size() - 2
	for i in last + 1:
		var a := line[i]
		var b := line[i + 1]
		var head := 1.0 if open and i == 0 else 0.0
		var tail := 2.0 if open and i == last else 0.0
		var wall := _wall_on(a.x, a.z, b.x, b.z)
		if wall.y > 1.0:
			var m := a.lerp(b, wall.x)
			segs.append_array(PackedFloat32Array([a.x, a.z, a.y, m.x, m.z, a.y, half, head]))
			segs.append_array(PackedFloat32Array([m.x, m.z, b.y, b.x, b.z, b.y, half, tail]))
		else:
			segs.append_array(PackedFloat32Array([a.x, a.z, a.y, b.x, b.z, b.y, half, head + tail]))
	return segs


## Tallest wall on the way from a to b: fraction travelled and wall height, or (-1, 0).
func _wall_on(ax: float, az: float, bx: float, bz: float) -> Vector2:
	var found := Vector2(-1.0, 0.0)
	var rx := bx - ax
	var rz := bz - az
	var way := Rect2(minf(ax, bx), minf(az, bz), absf(rx), absf(rz))
	for c: Cliff in cliffs:
		if not way.intersects(c.box, true):
			continue
		for i in c.foot.size() - 1:
			var p := c.foot[i]
			var q := c.foot[i + 1]
			var sx := q.x - p.x
			var sz := q.z - p.z
			var den := rx * sz - rz * sx
			if absf(den) < 0.0001:
				continue
			var t := ((p.x - ax) * sz - (p.z - az) * sx) / den
			var k := ((p.x - ax) * rz - (p.z - az) * rx) / den
			if t < 0.0 or t > 1.0 or k < 0.0 or k > 1.0:
				continue
			var rise := lerpf(c.top[i] - p.y, c.top[i + 1] - q.y, k)
			if rise > found.y:
				found = Vector2(t, rise)
	return found


# --- distances ---

## Notes every grid node near one wall, with its place along and across it.
func _survey(n: int) -> void:
	var c: Cliff = cliffs[n]
	var x0 := maxi(0, int((c.box.position.x - REACH - ox) / CELL))
	var z0 := maxi(0, int((c.box.position.y - REACH - oz) / CELL))
	var x1 := mini(nx - 1, int((c.box.end.x + REACH - ox) / CELL) + 1)
	var z1 := mini(nz - 1, int((c.box.end.y + REACH - oz) / CELL) + 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var q := c.locate(ox + ix * CELL, oz + iz * CELL)
			if absf(q.x) < REACH:
				c.nodes.append(iz * nx + ix)
				c.spots.append(q)


func _measure_edges(band: int) -> void:
	var first := band * BAND
	var last := mini(first + BAND, nz)
	_rake(_trail, first, last, 0.7, path, _trail_y, _trail_half)
	_rake(_stream, first, last, 0.45, wet, _water_y, _water_half)


## Distance to every segment within REACH, plus height and half-width blended by nearness.
## Lines on the far side of a wall are left out. Averaged in, the trail or pool at the foot
## sinks a trough behind the lip, too steep to walk out of.
func _rake(segs: PackedFloat32Array, first: int, last: int, bite: float, dist: PackedFloat32Array,
		level: PackedFloat32Array, width: PackedFloat32Array) -> void:
	var size := (last - first) * nx
	var sum := _filled(size, 0.0)
	var goal := _filled(size, 0.0)
	var girth := _filled(size, 0.0)
	for s in range(0, segs.size(), 8):
		var ax := segs[s]
		var az := segs[s + 1]
		var ay := segs[s + 2]
		var ex := segs[s + 3] - ax
		var ez := segs[s + 4] - az
		var ey := segs[s + 5] - ay
		var half := segs[s + 6]
		var ends := int(segs[s + 7])
		var r := half + REACH
		var lo := maxi(first, int((az + minf(ez, 0.0) - r - oz) / CELL))
		var hi := mini(last - 1, int((az + maxf(ez, 0.0) + r - oz) / CELL) + 1)
		if lo > hi:
			continue
		var left := maxi(0, int((ax + minf(ex, 0.0) - r - ox) / CELL))
		var right := mini(nx - 1, int((ax + maxf(ex, 0.0) + r - ox) / CELL) + 1)
		var len2 := maxf(ex * ex + ez * ez, 0.0001)
		var span := sqrt(len2)
		var inset := minf(0.5, 0.5 / span)  # half a metre, since _lay() cuts lines right at a wall
		for iz in range(lo, hi + 1):
			var pz := oz + iz * CELL - az
			for ix in range(left, right + 1):
				var px := ox + ix * CELL - ax
				var k := (px * ex + pz * ez) / len2
				var t := clampf(k, 0.0, 1.0)
				var qx := px - ex * t
				var qz := pz - ez * t
				var gap := sqrt(qx * qx + qz * qz)
				var e := gap - half
				if ends > 0 and ((k < 0.0 and ends != 2) or (k > 1.0 and ends != 1)):
					# Water stops at a bank here instead of a round tank.
					var over := absf(k - t) * span
					e = maxf(absf(px * ez - pz * ex) / span - half, over - 1.0)
				if e >= REACH:
					continue
				var i := iz * nx + ix
				if _wall[i] < gap + 0.5:  # only then can a wall stand in between
					var at := clampf(t, inset, 1.0 - inset)
					if _wall_on(ax + px, az + pz, ax + ex * at, az + ez * at).y > 1.0:
						continue
				var j := i - first * nx
				var w := exp(-bite * e)
				dist[i] = minf(dist[i], e)
				sum[j] += w
				goal[j] += w * (ay + ey * t)
				girth[j] += w * half
	for j in size:
		if sum[j] > 0.0:
			level[first * nx + j] = goal[j] / sum[j]
			width[first * nx + j] = girth[j] / sum[j]


# --- the film ---

## Coarse to fine. Each level starts from the one above, so a few sweeps settle it. Land
## lines let go on the finest level, which rounds their creases by about three metres.
func _stretch() -> void:
	for level in range(LEVELS, -1, -1):
		_skip = 1 << level
		_wide = (nx - 1) / _skip + 1
		_deep = (nz - 1) / _skip + 1
		_rough = _film
		_film = _filled(_wide * _deep, 60.0)
		_held = PackedByteArray()
		_held.resize(_wide * _deep)
		_held.fill(0)
		var bands := ceili(_deep / float(BAND))
		each(bands, _refine)
		if _skip > 1:
			_hold_land()
		_hold_walls()
		var sweeps: int = SWEEPS[level]
		for turn in sweeps * 2:
			_odd = turn & 1
			each(bands, _relax)
	_base = _film
	_rough = PackedFloat32Array()


## Carries the coarser film over and pins whatever lies on a path or in a stream.
func _refine(band: int) -> void:
	var fresh := _rough.is_empty()
	var rough_wide := (_wide - 1) / 2 + 1
	var grip := CELL * _skip * 0.5 if _skip > 1 else 0.0
	for iz in range(band * BAND, mini(band * BAND + BAND, _deep)):
		var a := (iz >> 1) * rough_wide
		var b := ((iz + 1) >> 1) * rough_wide
		for ix in _wide:
			var i := iz * _wide + ix
			var node := (iz * nx + ix) * _skip
			if path[node] < grip:
				_film[i] = _trail_y[node]
				_held[i] = 1
			elif wet[node] < grip:
				_film[i] = _water_y[node]
				_held[i] = 1
			elif not fresh:
				var l := ix >> 1
				var r := (ix + 1) >> 1
				_film[i] = (_rough[a + l] + _rough[a + r] + _rough[b + l] + _rough[b + r]) * 0.25


func _hold_land() -> void:
	var span := CELL * _skip
	var reach := span * 0.71  # wide enough that a line never leaks between nodes
	var sum := _filled(_wide * _deep, 0.0)
	var goal := _filled(_wide * _deep, 0.0)
	for s in range(0, _land.size(), 7):
		var ax := _land[s]
		var az := _land[s + 1]
		var ex := _land[s + 3]
		var ez := _land[s + 4]
		var len2 := maxf(ex * ex + ez * ez, 0.0001)
		var lo := maxi(0, int((az + minf(ez, 0.0) - reach - oz) / span))
		var hi := mini(_deep - 1, int((az + maxf(ez, 0.0) + reach - oz) / span) + 1)
		var left := maxi(0, int((ax + minf(ex, 0.0) - reach - ox) / span))
		var right := mini(_wide - 1, int((ax + maxf(ex, 0.0) + reach - ox) / span) + 1)
		for iz in range(lo, hi + 1):
			var pz := oz + iz * span - az
			for ix in range(left, right + 1):
				var px := ox + ix * span - ax
				var t := clampf((px * ex + pz * ez) / len2, 0.0, 1.0)
				var d := Vector2(px - ex * t, pz - ez * t).length_squared()
				if d > reach * reach:
					continue
				var w := _land[s + 6] / (d + span * span * 0.04)
				sum[iz * _wide + ix] += w
				goal[iz * _wide + ix] += w * (_land[s + 2] + _land[s + 5] * t)
	for i in sum.size():
		if sum[i] > 0.0 and _held[i] == 0:
			_film[i] = goal[i] / sum[i]
			_held[i] = 1


## Pins both faces of every wall one node deep, so nothing relaxes across the drop.
func _hold_walls() -> void:
	for c: Cliff in cliffs:
		for k in c.nodes.size():
			var ix := c.nodes[k] % nx
			var iz := c.nodes[k] / nx
			var q := c.spots[k]
			if ix % _skip != 0 or iz % _skip != 0 or absf(q.x) > CELL * _skip:
				continue
			var i := iz / _skip * _wide + ix / _skip
			_film[i] = q.w if q.x > 0.0 else q.z
			_held[i] = 1


## One colour of a red-black sweep. Neighbours are always the other colour, so the result
## does not depend on how the bands are scheduled.
func _relax(band: int) -> void:
	var push := 1.5 if _skip > 1 else 1.0
	for iz in range(band * BAND, mini(band * BAND + BAND, _deep)):
		var row := iz * _wide
		var up := row - _wide if iz > 0 else row + _wide
		var down := row + _wide if iz < _deep - 1 else row - _wide
		for ix in range((iz + _odd) & 1, _wide, 2):
			var i := row + ix
			if _held[i] == 1:
				continue
			var l := i - 1 if ix > 0 else i + 1
			var r := i + 1 if ix < _wide - 1 else i - 1
			var mean := (_film[l] + _film[r] + _film[up + ix] + _film[down + ix]) * 0.25
			_film[i] += (mean - _film[i]) * push


# --- relief, zones, water, paths ---

## A levelled field keeps a hint of its hillside, never more than four degrees.
func _tilt_zones() -> void:
	for s in range(0, _zones.size(), 8):
		var x := _zones[s]
		var z := _zones[s + 1]
		var r := _zones[s + 3]
		var lean := Vector2(sample(_base, x + r, z) - sample(_base, x - r, z),
				sample(_base, x, z + r) - sample(_base, x, z - r)) / (2.0 * r)
		lean = lean.limit_length(0.07)
		_zones[s + 4] = lean.x
		_zones[s + 5] = lean.y


func _compose(band: int) -> void:
	var first := band * BAND
	var last := mini(first + BAND, nz)
	var size := (last - first) * nx
	var zone_pull := _filled(size, 0.0)
	var zone_sum := _filled(size, 0.0)
	var zone_y := _filled(size, 0.0)
	_level_zones(first, last, zone_pull, zone_sum, zone_y)
	for iz in range(first, last):
		var z := oz + iz * CELL
		var up := maxi(iz - 2, 0) * nx
		var down := mini(iz + 2, nz - 1) * nx
		for ix in nx:
			var x := ox + ix * CELL
			var i := iz * nx + ix
			var y := _base[i]
			var trail := path[i]
			var shore := wet[i]
			var near := minf(minf(trail, shore), _wall[i])
			var soft := _soft.get_noise_2d(x, z)
			y += soft * lerpf(0.06, 1.0, smoothstep(0.5, 14.0, near))

			var open := smoothstep(5.0, 15.0, near)
			if open > 0.0:
				var gx := _base[iz * nx + mini(ix + 2, nx - 1)] - _base[iz * nx + maxi(ix - 2, 0)]
				var gz := _base[down + ix] - _base[up + ix]
				var slope := sqrt(gx * gx + gz * gz) / (4.0 * CELL)
				var steep := open * smoothstep(0.42, 0.95, slope)
				if steep > 0.0:
					y += _crag.get_noise_2d(x, z) * steep * 8.0
				# Past walking slope the hill breaks into rock bands and planted benches. A band
				# is taller than any climb, so a half-steep flank never becomes a shortcut.
				var scarp := open * smoothstep(0.62, 0.86, slope)
				if scarp > 0.0:
					var k := (y + 6.0 * _soft.get_noise_2d(x * 0.31, z * 0.31)) / LAYER
					k -= floorf(k)
					y += (smoothstep(0.3, 1.0, k) - k) * LAYER * scarp

			var pull := zone_pull[i - first * nx]
			if pull > 0.0:
				y = lerpf(y, zone_y[i - first * nx] / zone_sum[i - first * nx] + soft * 0.12, pull)
			if shore < REACH:
				var half := _water_half[i]
				var lap := -minf(1.0, half * 0.25)  # the waterline sits inside the ribbon's edge
				var spit := maxf(0.0, _soft.get_noise_2d(x * 3.7, z * 3.7))
				var e := shore + spit * minf(3.0, half * 0.3)  # banks jut in, never retreat
				var bed := _water_y[i] + 0.22 * (e - lap)
				if e < lap:
					bed = _water_y[i] - 0.5 * smoothstep(0.0, minf(3.5, half * 0.6), lap - e)
				y = lerpf(bed, y, smoothstep(1.5, 8.0, shore))
			if trail < REACH:
				# The film already meets the tread, so the shoulder only has to round it off.
				var worn := 0.06 * (1.0 - smoothstep(-_trail_half[i], 0.0, trail))
				var ease := clampf(2.5 + absf(y - _trail_y[i]) * 0.6, 2.5, 8.0)
				y = lerpf(_trail_y[i] - worn, y, smoothstep(0.2, ease, trail))
			h[i] = y


func _level_zones(first: int, last: int, pull: PackedFloat32Array, sum: PackedFloat32Array,
		goal: PackedFloat32Array) -> void:
	for s in range(0, _zones.size(), 8):
		var zx := _zones[s]
		var zz := _zones[s + 1]
		var r := _zones[s + 3]
		var levelled := _zones[s + 6] > 0.0
		var ease := maxf(9.0, r * 0.6)
		var reach := r * 1.22 + ease
		var phase := zx * 0.13 + zz * 0.07
		var lo := maxi(first, int((zz - reach - oz) / CELL))
		var hi := mini(last - 1, int((zz + reach - oz) / CELL) + 1)
		var left := maxi(0, int((zx - reach - ox) / CELL))
		var right := mini(nx - 1, int((zx + reach - ox) / CELL) + 1)
		for iz in range(lo, hi + 1):
			var dz := oz + iz * CELL - zz
			for ix in range(left, right + 1):
				var dx := ox + ix * CELL - zx
				var a := atan2(dz, dx)
				var rim := r * (1.07 + 0.09 * sin(a * 3.0 + phase) + 0.05 * sin(a * 5.0 - phase))
				var e := sqrt(dx * dx + dz * dz) - rim
				if e >= ease:
					continue
				var i := iz * nx + ix
				var inside := _zones[s + 7] * (1.0 - smoothstep(-5.0, 5.0, e))
				if not levelled:
					if absf(inside) > absf(tone[i]):
						tone[i] = inside
					continue
				bare[i] = maxf(bare[i], inside)
				var j := i - first * nx
				var w := 1.0 - smoothstep(0.0, ease, e)
				pull[j] = maxf(pull[j], w)
				sum[j] += w * w + 0.0001
				goal[j] += (w * w + 0.0001) * (_zones[s + 2] + _zones[s + 4] * dx + _zones[s + 5] * dz)


# --- cliffs ---

## Breaks the ground along one wall. Nodes just behind the foot stay low and hide under the
## cap, so no steep grid triangle ever shows through the rock face.
func _carve(c: Cliff) -> void:
	var natural := h.duplicate()
	var hide := CELL * 1.4143 + 0.03  # one grid diagonal
	for k in c.nodes.size():
		var i := c.nodes[k]
		var q := c.spots[k]
		var rim := hide + (q.w - q.z) * Cliff.BATTER
		if q.x > 0.0 and q.x <= rim:
			h[i] = q.z
			seam[i] = 1
			continue
		h[i] = _beside(q, natural[i])
		if q.x > 0.0 and q.x < rim + hide:
			seam[i] = 2
	_roof(c, natural)


## Level with the foot or lip right at the wall, then the ground as the film left it.
func _beside(q: Vector4, natural: float) -> float:
	if q.x <= 0.0:
		return lerpf(q.z, natural, smoothstep(1.0, 6.0, -q.x))
	return lerpf(q.w, natural, smoothstep(1.0, 6.0, q.x - (q.w - q.z) * Cliff.BATTER))


## The strip of real ground between the lip and the first visible grid triangle.
func _roof(c: Cliff, natural: PackedFloat32Array) -> void:
	var count := maxi(2, ceili(c.length() / 1.1))
	for n in count + 1:
		var u := c.length() * n / count
		var foot := c.base(u)
		var lip := c.lip(u)
		c.columns.append(u)
		for k in Cliff.CAP.size():
			var back: float = Cliff.CAP[k]
			var d := (lip - foot.y) * Cliff.BATTER + back
			var p := foot - c.outward(u) * d
			if k == 0:
				p.y = lip - 0.07
			elif k < Cliff.CAP.size() - 2:
				p.y = _beside(Vector4(d, u, foot.y, lip), sample(natural, p.x, p.z)) + 0.012
			else:  # meets the grid, then dives under it
				p.y = sample(h, p.x, p.z) + (-0.3 if k == Cliff.CAP.size() - 1 else 0.012)
			c.cap.append(p)
