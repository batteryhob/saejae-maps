extends "pad_base.gd"
## 겨울 맵의 실입력 시험. 봄 시험의 입력 재생기(tests/spring/qa-travel)에 네 가지 명령을 더한다.
## 게임이 받는 것은 패드의 스틱과 버튼뿐이다. 이 파일은 자리를 읽고 다음 방향을 정한다.
##   route  데이터에 적은 경로(id)나 적어 준 이음(via)을 걷고, 벽은 고른 갈래로 오르며, 돌과 기단은 직접 쓴다
##   way    벽 한 갈래를 턱마다 쉬며 오른다. 누른 입력을 공통 climb 명령으로 적어 두어 play.py에서 그대로 다시 쓸 수 있다.
##          턱마다 위를 보고 다음 턱이 바위에 가리지 않는지도 적는다. 입력만 옮길 때는 "peek": false로 끈다
##          도중에 떨어지면 그 자리에서 실패한다. 떨어진 곳이 다음 턱이어도 오른 것으로 치지 않는다
##   stand  갈래만 따로 볼 때 발치에 세운다. 여기서만 몸을 옮기며 그 뒤는 모두 입력이다
##   plunge 벼랑 밖으로 걸어 나가 떨어지고, 안전한 자리로 돌아와 다시 걷는지 본다

const DROP := 0.5  # 디딘 곳에서 이보다 떨어지면 추락이다. tests/reaudit/detours/metrics.py가 낙차로 세는 높이와 같다

var schema: Script = load("res://src/schema.gd")
var climbs := []
var falls := 0
var watching_fall := false
var on_way := false  # way가 도는 동안에만 추락을 실패로 본다
var perch := 0.0  # 발이나 손이 마지막으로 닿아 있던 높이


func _dispatch(c: Dictionary) -> void:
	match c.op:
		"route":
			await _route(c)
		"way":
			await _way(c)
		"stand":
			await _stand(c)
		"plunge":
			await _plunge(c)
		_:
			await super(c)


func _finish() -> void:
	_note("winter", {"climbs": climbs, "falls": falls})
	super()


# 경로 -------------------------------------------------------------------------

func _route(c: Dictionary) -> void:
	var via: Array = c.via.duplicate() if c.has("via") else _row("routes", c.id).get("via", []).duplicate()
	if via.is_empty():
		return
	if c.get("reverse", false):
		via.reverse()
	var book: Object = schema.call("_survey", world.get("data"))
	var plots: Dictionary = schema.call("_plots", book)
	var lines: Array = schema.call("_path", book, plots, via)
	var kinds: Dictionary = book.get("kinds")
	var walls := via.filter(func(id: String) -> bool: return book.get("lines").has(id))
	var picks: Dictionary = c.get("ways", {})
	if kinds.get(via[0], "") == "stone" and journey.call("carried") != via[0]:
		await _object({"op": "use", "id": via[0]})
	for n: int in lines.size():
		await _follow(lines[n], c)
		if not failure.is_empty():
			return
		if n < walls.size():
			await _way({"wall": walls[n], "way": int(picks.get(walls[n], 0)), "peek": c.get("peek", true)})
			if not failure.is_empty():
				return
	var last: String = via[-1]
	match kinds.get(last, ""):
		"plinth", "fox", "stone":
			await _object({"op": "use", "id": last})
		"portal":
			if c.has("to"):
				await _portal({"op": "portal", "id": last, "to": c.to})
		"gate":
			await _gate({"op": "gate"})


## 선을 2.5 m 간격으로 따라간다. 문턱(start, portal, gate) 4 m 안은 밟지 않고 각 명령에 맡긴다.
func _follow(line: PackedVector3Array, c: Dictionary) -> void:
	var doors: Array = []
	for door: String in ["start", "MN", "NO", "BOSS"]:
		var piece: Node3D = world.call("piece", door)
		if piece:
			doors.append(_xz(piece.global_position))
	var before := actor.global_position
	for n: int in line.size():
		var p := line[n]
		if doors.any(func(e: Vector2) -> bool: return e.distance_to(_xz(p)) < 4.0):
			continue
		if n + 1 < line.size() and _xz(p).distance_to(_xz(before)) < 2.5:
			continue
		before = p
		await _move(p, {"r": 0.9, "dy": 2.0, "run": c.get("run", true)})
		if not failure.is_empty():
			return


# 벽 ---------------------------------------------------------------------------

## 벽선의 왼쪽 끝에서 u만큼 간 자리와 바위 쪽 방향
func _spot(line: Array, u: float) -> Dictionary:
	var run := 0.0
	for n: int in range(1, line.size()):
		var a := Vector2(line[n - 1][0], line[n - 1][1])
		var ab := Vector2(line[n][0], line[n][1]) - a
		if u <= run + ab.length() or n == line.size() - 1:
			var t := (u - run) / ab.length()
			return {"at": a + ab * t, "back": Vector2(ab.y, -ab.x).normalized(), "along": ab.normalized(),
				"foot": lerpf(line[n - 1][2], line[n][2], t), "top": lerpf(line[n - 1][3], line[n][3], t)}
		run += ab.length()
	return {}


## 지금 선 자리의 u
func _along(line: Array) -> float:
	var p := _xz(actor.global_position)
	var best := INF
	var found := 0.0
	var run := 0.0
	for n: int in range(1, line.size()):
		var a := Vector2(line[n - 1][0], line[n - 1][1])
		var ab := Vector2(line[n][0], line[n][1]) - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var away := p.distance_to(a + ab * t)
		if away < best:
			best = away
			found = run + ab.length() * t
		run += ab.length()
	return found


## 쉬는 자리마다 [u, y, 이름, 다음 쉬는 자리까지 거쳐 갈 점들]
func _goals(wall: Dictionary, way: int) -> Array:
	var goals: Array = []
	for part: Variant in wall.ways[way]:
		if part is Vector2:
			continue  # 손으로 건너는 점은 턱 사이의 길잡이일 뿐이라 옆으로 옮기는 동안 지난다
		if part == "rim":
			goals.append([goals[-1][0], _spot(wall.line, goals[-1][0]).top, "rim"])
			continue
		for one: Dictionary in wall.relief:
			if one.id == part:
				goals.append([one.u, one.y, one.id])
	return goals


func _state() -> String:
	return actor.call("snapshot").state


## way 도중 벽을 놓치면 곧바로, 디딘 곳에서 벗어나면 DROP 넘게 떨어졌을 때 실패한다.
## 떨어진 몸이 마침 다음 턱에 내려서면 상태와 높이만으로는 오른 것과 가릴 수 없다. 턱에서 벽으로 옮겨 붙으며 잠깐 뜨는 것은 둔다.
func _pulse(actions: Dictionary, allow_cross := false) -> void:
	var prior: String = last_frame.get("state", "")
	await super(actions, allow_cross)
	if not on_way or not failure.is_empty():
		return
	var y: float = last_frame.pos[1]
	if last_frame.state != "air":
		perch = y
	elif prior in ["climb", "mantle"]:
		_fail("lost the wall during way at %s, stamina %.1f" % [last_frame.pos, last_frame.stamina])
	elif perch - y > DROP:
		_fail("fell %.2f m during way at %s" % [perch - y, last_frame.pos])


## 공통 climb의 한 단계와 같은 순서로 누른다. 누르고 나서 상태를 본다.
func _press(log: Array, label: String, hold: Dictionary, ticks: int, until: String) -> int:
	var count := 0
	while failure.is_empty() and count < ticks:
		await _pulse(hold)
		count += 1
		if _state() == until:
			break
	if failure.is_empty() and _state() != until:
		_fail("%s did not reach %s in %d ticks at %s" % [label, until, ticks, _xyz(actor.global_position)])
	log.append({"name": label, "ticks": ticks, "hold": hold, "until": until})
	return count


func _way(c: Dictionary) -> void:
	var wall := _row("walls", c.wall)
	if wall.is_empty():
		return
	var goals := _goals(wall, int(c.way))
	var log := {"wall": c.wall, "way": c.way, "from": tick, "rests": [], "least": 100.0}
	var steps: Array = []
	perch = actor.global_position.y
	on_way = true  # 아래의 이른 return은 모두 실패한 뒤라 되돌리지 않는다
	# 첫 턱 바로 아래에 서서 벽을 마주 본다
	var foot := _spot(wall.line, goals[0][0])
	var spot: Vector2 = foot.at - foot.back * 2.8
	var go := {"op": "go", "at": [snappedf(spot.x, 0.1), snappedf(foot.foot, 0.1), snappedf(spot.y, 0.1)], "r": 0.25, "dy": 3.0, "run": false}
	await _move(go.at, go)
	_note("common", go)
	await _quiet(16)
	var want := atan2(-foot.back.x, -foot.back.y)
	var turned := 0
	var side := ""
	while failure.is_empty() and turned < 400:
		var off := angle_difference(deg_to_rad(actor.call("snapshot").cam_yaw), want)
		if side == "":
			side = "look_left" if off > 0.0 else "look_right"
		if (off if side == "look_left" else -off) < 0.05:
			break
		await _pulse({side: 1.0})
		turned += 1
	if turned > 0:
		_note("common", {"op": "hold", "ticks": turned, "hold": {side: 1.0}})
	await _quiet(16)
	for n: int in goals.size():
		var goal: Array = goals[n]
		var label: String = goal[2].trim_prefix(str(c.wall) + "_")
		await _press(steps, "attach-" + label, {"move_forward": 1.0}, 200, "climb")
		if not await _shift(wall, goal, label, steps):
			await _press(steps, label, {"move_forward": 1.0}, 1300, "ground")
		if not failure.is_empty():
			_note("stuck", {"goal": goal, "u": _along(wall.line), "pos": _xyz(actor.global_position), "state": _state()})
			return
		var snap: Dictionary = actor.call("snapshot")
		log.least = minf(log.least, snap.stamina)
		var off: float = goal[0] - _along(wall.line)
		if absf(actor.global_position.y - goal[1]) > 1.6:
			_fail("%s: stands at %s instead of %s" % [c.wall, _xyz(actor.global_position), goal])
			return
		if n + 1 == goals.size():
			break
		var rest := 0
		while failure.is_empty() and rest < 240 and (rest < 30 or actor.call("snapshot").stamina < 99.9):
			await _pulse({})
			rest += 1
		steps.append({"name": "rest-" + label, "ticks": rest, "expect": "ground"})
		var row := {"id": goal[2], "y": actor.global_position.y, "off": off, "left": snap.stamina}
		if c.get("peek", true):
			row["next_seen"] = await _peek(wall, goals[n + 1])
		log.rests.append(row)
	on_way = false
	_note("common", {"op": "climb", "wall": c.wall, "steps": steps})
	log["ticks"] = tick - log.from
	log["end"] = _xyz(actor.global_position)
	climbs.append(log)
	_note("climbed", log)


func _quiet(ticks: int) -> void:
	await _idle(ticks)
	_note("common", {"op": "hold", "ticks": ticks})


## 다음 턱 바로 아래로 올 때까지 비스듬히 옮긴다. 넓은 부채턱은 옆에서 먼저 올라서기도 한다. 그러면 true다.
func _shift(wall: Dictionary, goal: Array, label: String, steps: Array) -> bool:
	var way := signf(goal[0] - _along(wall.line))
	var count := 0
	var hold := {"move_right" if way > 0.0 else "move_left": 0.92, "move_forward": 0.392}
	while failure.is_empty() and (goal[0] - _along(wall.line)) * way > 0.25 and goal[2] != "rim":
		await _pulse(hold)
		count += 1
		if _state() in ["mantle", "ground"] and absf(goal[1] - actor.global_position.y) < 4.0:
			while failure.is_empty() and _state() != "ground":
				await _pulse(hold)
			steps.append({"name": label, "ticks": 1300, "hold": hold, "until": "ground"})
			return true
		if _state() != "climb":
			_fail("left the wall while moving sideways to " + label)
		elif count > 900:
			_fail("no sideways progress toward " + label)
	if count > 0:
		steps.append({"name": "shift-" + label, "ticks": count, "hold": hold, "expect": "climb"})
	return false


## 턱에 서서 카메라를 끝까지 들었을 때 다음 턱의 앞전이 바위에 가리지 않는가
func _peek(wall: Dictionary, goal: Array) -> bool:
	for n: int in 50:
		if not failure.is_empty():
			return false
		await _pulse({"look_up": 1.0})
	var spot := _spot(wall.line, goal[0])
	var eye := root.get_camera_3d().global_position
	var out := 0.0
	var half := 1.0
	for one: Dictionary in wall.relief:
		if one.id == goal[2]:
			out = one.out - 0.3
			half = one.half * 0.7
	var space := actor.get_world_3d().direct_space_state
	var seen := false
	for side: float in [-half, 0.0, half]:
		var p: Vector2 = spot.at - spot.back * (out + 0.5) + spot.along * side
		var ray := PhysicsRayQueryParameters3D.create(eye, Vector3(p.x, goal[1] - 0.2, p.y), 1, [actor.get_rid()])
		seen = seen or space.intersect_ray(ray).is_empty()
	for n: int in 30:
		if failure.is_empty():
			await _pulse({"look_down": 1.0})
	return seen


# 따로 보는 자리 ---------------------------------------------------------------

func _stand(c: Dictionary) -> void:
	var at := _point(c.at) if c.has("at") else Vector3.ZERO
	if c.has("wall"):  # 갈래의 첫 턱 앞 평지
		var wall := _row("walls", c.wall)
		var goal: Array = _goals(wall, int(c.way))[0]
		var foot := _spot(wall.line, goal[0])
		var p: Vector2 = foot.at - foot.back * 5.0
		at = Vector3(p.x, foot.foot, p.y)
	var turn := Basis(Vector3.UP, deg_to_rad(float(c.get("yaw", 0.0))))
	actor.call("place", Transform3D(turn, at + Vector3.UP * 0.5))
	_note("stand", _xyz(at))
	await _idle(20)
	while failure.is_empty() and not actor.is_on_floor():
		await _idle(1)


func _plunge(c: Dictionary) -> void:
	var way := Vector2(c.way[0], c.way[1]).normalized()
	var safe: Vector3 = actor.call("snapshot").safe
	var kill: float = world.get("data").kill_y
	var low := actor.global_position.y
	watching_fall = true
	for n: int in int(c.get("ticks", 1500)):
		if not failure.is_empty():
			break
		var before := actor.global_position
		await _pulse(_actions(way, true))
		low = minf(low, actor.global_position.y)
		if before.y < kill + 6.0 and actor.global_position.y > before.y + 8.0:
			falls += 1
			_note("fell", {"from": _xyz(safe), "low": low, "back": _xyz(actor.global_position)})
			watching_fall = false
			await _idle(30)
			if not actor.is_on_floor():
				_fail("recovery spot is not a floor")
			elif world.get("ground").call("floor_at", actor.global_position.x, actor.global_position.z) == "":
				_fail("recovery spot is outside declared floors")
			return
	watching_fall = false
	if failure.is_empty():
		_fail("did not fall below kill_y, lowest %.1f at %s" % [low, _xyz(actor.global_position)])


func _fail(reason: String) -> void:
	if watching_fall and reason == "unexpected displacement or respawn":
		return
	super(reason)
