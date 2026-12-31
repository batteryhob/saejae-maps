extends SceneTree
# 의심스러운 자리에 플레이어를 놓고 열여섯 방향으로 달리며 뛰어 실제로 어디까지 가는지 본다. place()는 시도마다 처음 한 번만 쓴다.

const WAYS := 16
const HOP := 40  # 뛰는 간격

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


func _run(way: Vector2) -> Dictionary:
	var view: Vector3 = -root.get_camera_3d().global_basis.z
	var front := Vector2(view.x, view.z).normalized()
	var x := front.cross(way)
	var y := front.dot(way)
	var actions := {"run": 1.0}
	if absf(x) > 0.001:
		actions["move_right" if x > 0 else "move_left"] = absf(x)
	if absf(y) > 0.001:
		actions["move_forward" if y > 0 else "move_back"] = absf(y)
	return actions


func _start() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	var args: Dictionary = JSON.parse_string(OS.get_environment("ESCAPE"))
	change_scene_to_file("res://maps/%s.tscn" % args.field)
	await process_frame
	while not current_scene:
		await process_frame
	var level = current_scene
	if not level._open:
		await level.playable
	player = level.player
	for prop in level.find_children("*", "Area3D", true, false):  # 달리다 문을 넘으면 맵이 바뀌어 시험이 끊긴다. 문의 판정만 끈다
		if prop.get("row") is Dictionary and prop.row.get("kind") in ["portal", "gate"]:
			prop.collision_layer = 0
	var report := []
	for at: Array in args.at:
		var spot := Vector3(at[0], 0, at[1])
		spot.y = level.ground.height(spot.x, spot.z) + 0.1
		var ways := []
		for n in WAYS:
			await _press({})
			player.place(Transform3D(Basis.IDENTITY, spot))
			for k in 90:
				await _press({})
			var rest: Vector3 = player.global_position
			var way := Vector2.RIGHT.rotated(TAU * n / WAYS)
			var top := rest
			for k in int(args.ticks):
				var actions := _run(way)
				if k % HOP == HOP / 2:
					actions["jump"] = 1.0
				await _press(actions)
				if player.global_position.y > top.y:
					top = player.global_position
			for k in 60:
				await _press({})
			var end: Vector3 = player.global_position
			ways.append({"way": rad_to_deg(way.angle()), "rest": [rest.x, rest.y, rest.z], "end": [end.x, end.y, end.z],
				"top": [top.x, top.y, top.z], "gone": Vector2(end.x - rest.x, end.z - rest.z).length()})
		report.append({"at": at, "ways": ways})
	FileAccess.open(OS.get_environment("ESCAPE_OUT"), FileAccess.WRITE).store_string(JSON.stringify(report))
	print("ESCAPE_DONE ", report.size())
	quit(0)
