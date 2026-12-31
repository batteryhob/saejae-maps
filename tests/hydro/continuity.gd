extends SceneTree
## 수계의 각 단면 사이를 수평 5 cm 이하로 끊어 하상 저점, 기하 중앙, 낙차를 실제 점 조회와 대조한다.
const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
const Water := preload("res://src/geo/water.gd")
const STEP := 0.05

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var field := args[1] if args.size() > 1 else "d"
	var data: Dictionary = load("res://maps/%s_data.gd" % field).DATA
	var ground := Ground.new()
	ground.setup(data)
	var walls := {}
	for row: Dictionary in data["walls"]:
		var wall := Wall.new()
		wall.setup(row)
		walls[row["id"]] = wall
	var water := Water.new()
	var plan: Dictionary = load("res://maps/%s_water.gd" % field).PLAN
	water.setup(data, ground, walls, plan)
	var report := {"water_sha256": FileAccess.get_sha256("res://src/geo/water.gd"), "reaches": {}, "falls": {}}
	var ok := true
	var incoming := {}
	var raw_ok := true
	for river: Dictionary in water.rivers():
		if river.into != "":
			var last: String = river.reaches.back()
			incoming[river.into] = incoming.get(river.into, 0.0) + plan.flows[last][1]
	for river: Dictionary in water.rivers():
		for id: String in river.reaches:
			var rows := water.sections(id)
			var stats := {}
			for key: String in ["bed", "center"]:
				var line := PackedVector3Array()
				for row: Dictionary in rows:
					var v: Vector3 = row[key]
					line.append(Vector3(v.x, row.surface, v.z))
				var result := _line(water, line)
				var path := water.flowline(id, STEP, key == "bed")
				result["points"] = path.size()
				result["max_anchor_error_m"] = _anchor_error(path, water)
				ok = ok and result.points == result.samples and result.dry == 0 and result.max_rise_plan_m == 0.0 and result.max_rise_at_m <= 0.003 and result.max_anchor_error_m < 0.001
				stats[key] = result
			report.reaches[id] = stats
		for i: int in river.reaches.size() - 1:
			var id: String = river.reaches[i]
			var next: String = river.reaches[i + 1]
			var discharge: float = plan.flows[id][1] + incoming.get(id, 0.0)
			var diff := absf(discharge - plan.flows[next][0])
			report.reaches[id]["outflow_m3_s"] = discharge
			report.reaches[id]["flow_error_m3_s"] = diff
			ok = ok and diff < 0.00001
	for fall: Dictionary in water.falls():
		var stats := _fall(water, fall)
		stats["inlet"] = _receiver(water.sections(fall.from), fall.top)
		stats["outlet"] = _receiver(water.sections(fall.to), fall.foot)
		report.falls[fall.id] = stats
		ok = ok and stats.dry == 0 and stats.rise_m == 0.0 and stats.end_error_m < 0.001
		ok = ok and stats.inlet.matched and stats.outlet.matched
	for river: Dictionary in water.rivers():
		if river.into == "":
			continue
		var id: String = river.reaches.back()
		var junction := _junction(water.sections(river.into), water.sections(id).back(), ground)
		junction["discharge"] = _flow_step(water, plan.flows, id, river.into)
		report.reaches[id]["receiver"] = junction
		ok = ok and junction.connected and junction.discharge.matched
		raw_ok = raw_ok and junction.matched
	var pieces := {}
	for label: String in (["source", "bend", "join"] if field == "d" else []):
		var window: Rect2 = {"source": Rect2(-84.5, -182, 3.5, 5), "bend": Rect2(-49, -170, 4, 5), "join": Rect2(-11, 146, 6, 5)}[label]
		pieces[label] = _flood(water, window, 0.02)
	report["windows"] = pieces
	if field != "d":
		report["map"] = field
		report["zones"] = {}
		report["length_m"] = 0.0
		report["sections"] = 0
		report["links"] = {}
		for zone: Dictionary in water.zones():
			if zone.id == "":
				continue
			var stats := {"kind": zone.kind, "depth_m": zone.depth, "width_m": zone.width}
			if zone.kind == "ford":
				stats.merge({"crossing_m": zone.across, "wade_m": zone.wade, "path": zone.path})
				ok = ok and zone.across > 0.0 and zone.wade > 0.0
			report.zones[zone.id] = stats
		var leaps := {}
		for fall: Dictionary in water.falls():
			leaps[fall.from] = fall.to
			report.falls[fall.id].merge({"wall": fall.wall, "width_m": fall.width, "pool": fall.pool, "from": fall.from, "to": fall.to})
			ok = ok and fall.drop > 0 and (fall.wall == "" or report.zones.has(fall.pool))
		for river: Dictionary in water.rivers():
			for i: int in river.reaches.size():
				var id: String = river.reaches[i]
				var rows := water.sections(id)
				report["sections"] += rows.size()
				report["length_m"] += rows.back().run
				var next: String = river.reaches[i+1] if i+1 < river.reaches.size() else river.into
				report.links[id] = next
				if next == "" or leaps.get(id, "") == next:
					continue
				var last: Vector3 = rows.back().center
				var endpoint := water.at(last.x, last.z)
				var join_error := absf(last.y - endpoint.get("surface", INF))
				report.reaches[id]["join_error_m"] = join_error
				ok = ok and endpoint.get("wet", false) and join_error < 0.003
				if i+1 < river.reaches.size():
					var first: Vector3 = water.sections(next)[0].center
					report.reaches[id]["next_gap_m"] = first.distance_to(last)
					ok = ok and last.distance_to(first) < 0.05
	report["passed_lines"] = ok
	# G~I의 검수용 면은 단면을 직접 잇는다. D의 인계 계약은 at()으로 보간한다.
	# 모든 맵에서 두 결과를 모두 남긴다. --raw로 어떤 맵이든 단면 직결을 강제 검수한다.
	report["passed_raw_joins"] = raw_ok
	report["raw_required"] = field in ["g", "h", "i"] or args.has("--raw")
	print(JSON.stringify(report))
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string(JSON.stringify(report, "  ", true, true) + "\n")
	out.close()
	quit(0 if ok and (raw_ok or not report.raw_required) else 1)


## 미터 단위의 부동소수점 오차와 실제 다른 면을 분리한다.
## 계획의 덧셈이 맞더라도 실제로 합류 직전과 직후의 두 단면에 한 번만 더해지는지 따로 확인한다.
func _flow_step(water: RefCounted, flows: Dictionary, id: String, into: String) -> Dictionary:
	var run: float = water.reach(id).meets
	var rows: Array = water.sections(into)
	var length: float = water.reach(into).length
	var check := {"at_m": run, "length_m": length, "matched": false}
	if run < 0.0 or run > length or length <= 0.0:
		return check
	for i: int in range(1, rows.size()):
		var a: Dictionary = rows[i - 1]
		var b: Dictionary = rows[i]
		if not (a.run < run and run <= b.run):
			continue
		var change: float = (flows[into][1] - flows[into][0]) * (b.run - a.run) / length
		var added: float = b.flow - a.flow - change
		check.merge({"before_m": a.run, "after_m": b.run, "in_m3_s": a.flow, "out_m3_s": b.flow,
			"added_m3_s": added, "expected_m3_s": flows[id][1], "surface_drop_m": a.surface - b.surface})
		check.matched = absf(added - flows[id][1]) < 0.00001 and a.surface >= b.surface
		break
	return check


## _enter의 기준은 하상 최저점이다. 비대칭 단면의 양안 중점이 벗어나는 경우도 따로 남긴다.
func _junction(rows: Array, end: Dictionary, ground: RefCounted) -> Dictionary:
	var low: Vector3 = end.bed
	low.y = end.surface
	var bed := _receiver(rows, low)
	var center := _receiver(rows, end.center)
	var count := ceili(end.width / STEP)
	var span := 0
	var longest := 0
	var worst := 0.0
	for i: int in count + 1:
		var p: Vector3 = end.left.lerp(end.right, float(i) / count)
		p.y = end.surface
		var hit := _receiver(rows, p)
		if hit.section >= 0 and p.y - hit.error_m > ground.height(p.x, p.z):
			worst = maxf(worst, hit.error_m)
			span += 1
			longest = maxi(longest, span)
		else:
			span = 0
	var connected: bool = bed.matched and longest > 1
	return {"bed": bed, "center": center, "samples": count + 1, "overlap_m": maxf(0.0, longest - 1) * end.width / count,
		"max_error_m": worst, "connected": connected, "matched": connected and center.matched and worst < 0.003}


## at()은 겹치는 수면을 섞는다. 지정한 구간 자체의 삼각형이 접점을 포함하는지 별도로 검사한다.
func _receiver(rows: Array, point: Vector3) -> Dictionary:
	var best := INF
	var index := -1
	for i: int in rows.size() - 1:
		var a: Dictionary = rows[i]
		var b: Dictionary = rows[i + 1]
		var uv := Water._inside(Water._flat(point), Water._flat(a.left), Water._flat(a.right),
			Water._flat(b.left), Water._flat(b.right))
		if uv == Vector2.INF:
			continue
		var error := absf(lerpf(a.surface, b.surface, uv.x) - point.y)
		if error < best:
			best = error
			index = i
	return {"reach": rows.front().reach, "section": index, "matched": best < 0.003,
		"error_m": best if index >= 0 else null}


func _anchor_error(path: PackedVector3Array, water: RefCounted) -> float:
	var error := 0.0
	for p: Vector3 in path:
		var here: Dictionary = water.at(p.x, p.z)
		error = maxf(error, absf(here.surface - p.y))
	return error


## 수직 절벽은 같은 평면 좌표 위에 상단, 젖은 벽, 소가 겹친다. 3차원 누적 거리로 검사한다.
func _fall(water: RefCounted, fall: Dictionary) -> Dictionary:
	var count := ceili(fall.length / STEP)
	var rise := 0.0
	var prev := INF
	var dry := 0
	var error := 0.0
	for i: int in count + 1:
		var p: Vector3 = water.fall_at(fall.id, fall.length * (float(i) / count)).pos
		if not water.at(p.x, p.z).get("wet", false):
			dry += 1
		rise = maxf(rise, p.y - prev)
		prev = p.y
		if i == 0 or i == count:
			error = maxf(error, p.distance_to(fall.top if i == 0 else fall.foot))
			error = maxf(error, absf(p.y - water.at(p.x, p.z).surface))
	return {"samples": count + 1, "drop_m": fall.drop, "dry": dry, "rise_m": rise, "end_error_m": error}


## 10 cm 격자에서 분리됐던 수원, 굽이 및 합류부를 상하좌우 네 방향으로 다시 잰다.
func _flood(water: RefCounted, window: Rect2, step: float) -> Dictionary:
	var cells := {}
	var dim := Vector2i((window.size / step).round())
	for z: int in dim.y + 1:
		for x: int in dim.x + 1:
			var p := window.position + Vector2(x, z) * step
			if water.at(p.x, p.y).get("wet", false):
				cells[Vector2i(x, z)] = true
	var wet := cells.size()
	var parts := []
	for seed: Vector2i in cells.keys():
		if not cells.erase(seed):
			continue
		var queue: Array[Vector2i] = [seed]
		var count := 0
		while not queue.is_empty():
			var p: Vector2i = queue.pop_back()
			count += 1
			for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if cells.erase(p + way):
					queue.append(p + way)
		parts.append(count)
	parts.sort()
	parts.reverse()
	return {"x": window.position.x, "z": window.position.y, "nx": dim.x + 1, "nz": dim.y + 1, "step_m": step, "wet": wet, "parts": parts}


func _line(water: RefCounted, points: PackedVector3Array) -> Dictionary:
	var tested := 0
	var dry: Array = []
	var missed := 0
	var rise := 0.0
	var plan_rise := 0.0
	var prev := INF
	var shallow := INF
	var worst := []
	for n: int in points.size() - 1:
		var a := points[n]
		var b := points[n + 1]
		plan_rise = maxf(plan_rise, b.y - a.y)
		var count := maxi(1, ceili(Vector2(a.x - b.x, a.z - b.z).length() / STEP))
		for k: int in range(0 if n == 0 else 1, count + 1):
			var p := a.lerp(b, float(k) / count)
			var here: Dictionary = water.at(p.x, p.z)
			tested += 1
			if not here.get("wet", false):
				missed += 1
				if dry.size() < 5:
					dry.append([n, p.x, p.z])
				prev = INF
				continue
			if here.surface - prev > rise:
				rise = here.surface - prev
				worst = [n, p.x, p.z, prev, here.surface]
			prev = here.surface
			shallow = minf(shallow, here.depth)
	return {"samples": tested, "dry": missed, "examples": dry, "min_depth_m": shallow, "max_rise_plan_m": plan_rise, "max_rise_at_m": rise, "peak": worst}
