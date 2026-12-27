extends "segments.gd"
# 한쪽 낙차의 벼랑을 따라 자리를 옮겨 가며 qa-ground의 test_drop()을 그대로 부른다. 35틱, 마지막 10틱의 접지, contact_id 판정은
# segments.gd의 것이고 여기서는 자리만 정한다. place()는 시도마다 처음 한 번만 쓴다.
# walk는 drop과 같은 시도에서 달리기 입력만 뺀 것이다. 걸어 나가면 달려 나갈 때보다 벼랑에 2 m쯤 가까이 떨어진다.

const DOWN := ["drop", "walk"]

var slow := false


func aim(delta):
	var input: Dictionary = super.aim(delta)
	if slow:
		input.erase("run")
	return input


func go():
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	var job: Dictionary = JSON.parse_string(OS.get_environment("JOB"))
	field = job.field
	mode = "foot"
	logf = FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
	journey = root.get_node("Journey")
	change_scene_to_file("res://maps/" + field + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	w = current_scene
	if not w._open:
		await w.playable
	a = w.player
	for prop in w._folder("Props").get_children():
		if prop.row.kind in ["portal", "gate"]:
			prop.collision_layer = 0
	if job.carry:
		for p in w.data.props:
			if p.kind == "stone":
				stone = p.id
				break
		journey.lift(stone)
	for link in w.data.links:
		journey.mark("opened", link.id)
	await tick()
	for run: Dictionary in job.runs:
		await sweep(run, job.trials)
	logf.close()
	print("FOOT_DONE ", count)
	quit(0)


# run은 {upper, lowers, side, from, to, step, reach}. side가 1이면 위층 길의 왼쪽, -1이면 오른쪽으로 떨어진다. nose면 길 끝에서 앞으로 부채꼴이다.
func sweep(run, trials):
	var rows = w.ground.get_script().trace(row_of(run.upper).pts, 0.5)
	var long: float = rows[-1][3]
	if run.has("nose"):
		var last = rows[-1]
		var ahead := Vector2(last[0] - rows[-2][0], last[2] - rows[-2][2]).normalized()
		for turn in run.nose:
			var way := ahead.rotated(deg_to_rad(turn))
			await spot(run, trials, last, way, long, turn)
		return
	var at: float = run.from
	while at <= minf(run.to, long) + 0.01:
		var n := 1
		while n < rows.size() - 1 and rows[n][3] < at:
			n += 1
		var along := Vector2(rows[n][0] - rows[n - 1][0], rows[n][2] - rows[n - 1][2]).normalized()
		await spot(run, trials, rows[n], Vector2(along.y, -along.x) * run.side, at, null)
		at += run.step


# 위층의 한 점에서 way 쪽 아래층의 선 자리를 찾는다. 첫째로 적은 아래층의 가장자리에서 3 m 넘게 들어온 첫 자리를 쓴다.
# 엄격 판정(ok)은 그 아래층 하나의 id만 받는다. landed는 같은 판정에서 끝 자리만 run.lowers 가운데 아무 바닥이나 받아 준 것이다.
func spot(run, trials, high, way, at, turn):
	var tip := Vector3(high[0], w.ground.height(high[0], high[2]), high[2])
	var base = null
	var lower: String = run.lowers[0]
	for k in range(6, 40):
		var p: Vector2 = Vector2(high[0], high[2]) + way * k * 0.5
		if edge(lower, p) < -3.0 and w.ground.floor_at(p.x, p.y) == lower and w.ground.height(p.x, p.y) < tip.y - 3.0:
			base = Vector3(p.x, w.ground.height(p.x, p.y), p.y)
			break
	var head := {"id": run.upper, "u": snappedf(at, 0.01), "turn": turn, "tip": str(tip)}
	if base == null:
		head.merge({"ok": false, "why": "no lower floor", "trial": "none"})
		record(head)
		return
	for trial in trials:
		var out
		if trial in DOWN:
			slow = trial == "walk"
			out = await test_drop(tip, base, tip, "drop", run.upper, lower)
			slow = false
			out["trial"] = trial
		else:
			out = await test_drop(base, tip, tip, trial, run.upper, lower)
		var rest := rest_of(out)
		out.merge(head)
		out["lower"] = lower
		out["drop_m"] = snappedf(tip.y - base.y, 0.01)
		out["outside_m"] = snappedf(outside(run.lowers, Vector2(rest.x, rest.z)), 0.01)
		out["landed"] = landed(out, run, trial, tip, base, rest)
		record(out)


# test_drop()의 성공 조건을 그대로 다시 세되 끝 id만 run.lowers 가운데 하나면 받는다. 다른 조건은 낮추지 않는다.
func landed(out, run, trial, tip, base, rest) -> bool:
	var held: bool = out["settled"] == 10 and out["end_floor"] in run.lowers and not out["reset"] and not lost
	var seen := false
	for id in run.lowers:
		seen = seen or out["sampled_floors"].has(id)
	if trial in DOWN:
		return held and seen and out["reached"] and out["air"] > 0 and tip.y - rest.y > 5.0 and out["sampled_floors"].has(run.upper)
	var far: float = ((base - tip) * Vector3(1, 0, 1)).length()
	return held and seen and not out["reached"] and not out["touched_upper"] and out["max_y"] < tip.y - 1.0 and out["near_tip_m"] < far - 2.0


func rest_of(out) -> Vector3:
	var v: PackedStringArray = out["at"].trim_prefix("(").trim_suffix(")").split(",")
	return Vector3(float(v[0]), float(v[1]), float(v[2]))


func row_of(id):
	for row in w.data.floors:
		if row.id == id:
			return row
	return null


# 선언한 가장자리까지의 거리. 안쪽은 음수다.
func edge(id: String, p: Vector2) -> float:
	var row = row_of(id)
	var best := INF
	if row.kind == "pad":
		var poly := PackedVector2Array()
		for v in row.poly:
			poly.append(Vector2(v[0], v[1]))
		for n in poly.size():
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[n - 1], poly[n])))
		return -best if Geometry2D.is_point_in_polygon(p, poly) else best
	var rows = w.ground.get_script().trace(row.pts, 1.0)
	for n in range(1, rows.size()):
		var from := Vector2(rows[n - 1][0], rows[n - 1][2])
		var ab := Vector2(rows[n][0], rows[n][2]) - from
		var t := clampf((p - from).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var v := p - from - ab * t
		var c := 4 if v.cross(ab) > 0.0 else 5
		best = minf(best, v.length() - lerpf(rows[n - 1][c], rows[n][c], t))
	return best


func outside(ids, p: Vector2) -> float:
	var best := INF
	for id in ids:
		best = minf(best, edge(id, p))
	return best
