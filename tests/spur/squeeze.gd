extends "segments.gd"
# 바위 두 장으로 막은 물목을 사람이 빠져나가는지 세게 밀어 본다. 자리마다 스물네 방향으로 달리고, 달리며 뛰고, 달리며 구른다.
# 거기에 물목 너머의 한 점을 겨눈 채 0.5초마다 좌우로 비비는 시도를 더한다. 선 채로 구르면 뒤로 물러나므로 구르기는 스틱을 민 채 누른다.
# place()는 시도마다 처음 한 번만 쓴다. 판정선을 넘은 자리는 그 첫 틱의 좌표와 입력을 남긴다.

const WAYS := 24


func go():
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	var job: Dictionary = JSON.parse_string(OS.get_environment("JOB"))
	field = job.field
	mode = "squeeze"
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
	await tick()
	for spot in job.spots:
		for kind in job.kinds:
			for n in WAYS:
				var way := Vector2.RIGHT.rotated(TAU * n / WAYS)
				await push(job, spot, kind, Vector3(way.x, 0, way.y) * 40.0, n * 15)
		for goal in job.goals:
			for kind in job.kinds:
				await push(job, spot, "비빔+" + kind, Vector3(goal[0] - spot[0], 0, goal[1] - spot[1]), null)
	logf.close()
	print("SQUEEZE_DONE ", count)
	quit(0)


func push(job, spot, kind, way, turn):
	var from := Vector3(spot[0], w.ground.height(spot[0], spot[1]), spot[1])
	await put(from, way)
	var past = null
	var low: float = a.global_position.y
	var far: float = -INF
	var tightest := Vector3.ZERO
	var stuck := 0
	var line := Vector2(job.line[2] - job.line[0], job.line[3] - job.line[1])
	for k in int(job.ticks):
		var aimed: Vector3 = way
		if kind.begins_with("비빔"):
			aimed = Vector3(spot[0], 0, spot[1]) + way - a.global_position
			aimed.y = 0
			aimed = aimed.rotated(Vector3.UP, deg_to_rad(35.0 if (k / 30) % 2 else -35.0))
		var cmd = aim(aimed)
		if kind.ends_with("뜀") and k % 40 == 15:
			cmd["jump"] = 1.0
		if kind.ends_with("구르기") and k % 40 == 15:
			cmd["dodge"] = 1.0
		var old: Vector3 = a.global_position
		await tick(cmd)
		var p: Vector3 = a.global_position
		if p.distance_to(old) > 3.0:
			past = {"tick": k, "at": str(old), "why": "reset"}
			break
		stuck = stuck + 1 if p.distance_to(old) < 0.005 else 0
		low = minf(low, p.y)
		# 첫 점에서 둘째 점을 볼 때 왼쪽이 양수다. 가장 멀리 간 자리를 남긴다
		var over := -line.cross(Vector2(p.x - job.line[0], p.z - job.line[1])) / line.length()
		if over > far:
			far = over
			tightest = p
		if over > 0.0 or p.y < job.floor:
			past = {"tick": k, "at": str(p), "why": "line" if over > 0.0 else "low"}
			break
	record({"id": kind, "direction": str(turn), "ok": past == null, "why": "" if past == null else past.why, "spot": spot, "turn": turn,
		"past": past, "low": low, "far": far, "nearest": str(tightest), "end": str(a.global_position), "still": stuck})
