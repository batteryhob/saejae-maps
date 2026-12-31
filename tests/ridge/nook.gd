extends SceneTree
# 바위와 벼랑 사이에 몸이 끼는지 본다. 자리는 하늘에서 내려 찍어 처음 닿는 면에 놓으므로 바위 위와 벽 사이의 홈도 함께 시험된다.
# place()는 시도마다 처음 한 번만 쓰고, 멈춘 자리에서 열여섯 방향으로 달리며 뛰어 나온다. 밀어 넣는 시도는 먼저 표적 쪽으로 달려 들어간다.

const WAYS := 16
const HOP := 40  # 뛰는 간격
const PUSH := 240  # 밀어 넣는 틱

var player
var held := {}


func _initialize() -> void:
	call_deferred("_start")


func _press(actions: Dictionary) -> void:
	for k in held:
		if not actions.has(k):
			Input.action_release(k)
	for k in actions:
		Input.action_press(k, actions[k])
	held = actions
	await process_frame


func _run(way: Vector2, tick: int) -> Dictionary:
	var view: Vector3 = -root.get_camera_3d().global_basis.z
	var front := Vector2(view.x, view.z).normalized()
	var x := front.cross(way)
	var y := front.dot(way)
	var actions := {"run": 1.0}
	if absf(x) > 0.001:
		actions["move_right" if x > 0 else "move_left"] = absf(x)
	if absf(y) > 0.001:
		actions["move_forward" if y > 0 else "move_back"] = absf(y)
	if tick % HOP == HOP / 2:
		actions["jump"] = 1.0
	return actions


func _rest(spot: Vector3, ticks: int) -> Vector3:
	await _press({})
	player.place(Transform3D(Basis.IDENTITY, spot))
	for k in ticks:
		await _press({})
	return player.global_position


func _push(from: Vector3, goal: Vector2) -> Vector3:
	await _rest(from, 60)
	for k in PUSH:
		var way := goal - Vector2(player.global_position.x, player.global_position.z)
		await _press(_run(way.normalized(), k) if way.length() > 0.1 else {})
	return player.global_position


func _top(level, x: float, z: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -120, z), 1)
	var hit := space.intersect_ray(ray)
	return hit.position if hit else Vector3(x, level.ground.height(x, z), z)


func _vec(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


func _start() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	var args: Dictionary = JSON.parse_string(OS.get_environment("NOOK"))
	change_scene_to_file("res://maps/%s.tscn" % args.field)
	await process_frame
	while not current_scene:
		await process_frame
	var level = current_scene
	if not level._open:
		await level.playable
	player = level.player
	for prop in level.find_children("*", "Area3D", true, false):  # 문을 넘으면 맵이 바뀌어 시험이 끊긴다. 문의 판정만 끈다
		if prop.get("row") is Dictionary and prop.row.get("kind") in ["portal", "gate"]:
			prop.collision_layer = 0
	await physics_frame
	var starts := []
	for at: Array in args.drops:
		var spot := _top(level, at[0], at[1]) + Vector3.UP * 0.3
		var rest: Vector3 = await _rest(spot, 180)
		var known := false
		for s in starts:
			if s.rest.distance_to(rest) < 0.7:
				s.drops.append(at)
				known = true
				break
		if not known:
			starts.append({"rest": rest, "drops": [at]})
	for at: Array in args.pushes:
		var from := _top(level, at[0], at[1]) + Vector3.UP * 0.1
		var goal := Vector2(at[2], at[3])
		starts.append({"rest": await _push(from, goal), "drops": [], "push": at, "from": from, "goal": goal})
	var report := []
	for s: Dictionary in starts:
		var ways := []
		for n in WAYS:
			var rest: Vector3
			if s.has("push"):
				rest = await _push(s.from, s.goal)
			else:
				rest = await _rest(s.rest + Vector3.UP * 0.02, 20)
			var way := Vector2.RIGHT.rotated(TAU * n / WAYS)
			for k in int(args.ticks):
				await _press(_run(way, k))
			for k in 30:
				await _press({})
			var end: Vector3 = player.global_position
			var gone := Vector2(end.x - rest.x, end.z - rest.z).length()
			ways.append({"way": rad_to_deg(way.angle()), "end": _vec(end), "gone": gone})
			if gone > args.away and not args.all:
				break  # 나오는 길이 하나라도 있으면 갇힌 자리가 아니다
		report.append({"rest": _vec(s.rest), "drops": s.drops, "push": s.get("push"), "ways": ways})
	FileAccess.open(OS.get_environment("NOOK_OUT"), FileAccess.WRITE).store_string(JSON.stringify(report))
	print("NOOK_DONE ", report.size())
	quit(0)
