extends SceneTree
## 원래 see/hide 판정을 그대로 두고, 실제 입력으로 밟은 위치에서 같은 목표까지 보인 구간을 찾는다.
## 물리 시선만 측정한다. 몸이나 카메라의 방향, 꼬리의 화면 크기, 사람이 봤는지는 별도다.

const PLANS := {
	"g": {"stone": ["g_fox", "g_fox1", "g_f7"], "splash": ["g_artisan"], "main": ["g_f7"]},
	"i": {"east": ["i_w2"]},
}
var field: Node3D
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	var id := args[0]
	if not PLANS.has(id) or args.size() != 3:
		quit(2)
		return
	if change_scene_to_file("res://maps/" + id + ".tscn") != OK:
		quit(2)
		return
	await scene_changed
	field = current_scene
	if not field._open:
		await field.playable
	space = field.get_world_3d().direct_space_state
	var summary := {}
	for plan: String in PLANS[id]:
		var source := args[1].path_join(id + "-" + plan + ".jsonl")
		var frames := FileAccess.open(source, FileAccess.READ)
		if frames == null:
			push_error("Missing replay " + source)
			quit(2)
			return
		var targets := {}
		for key: String in PLANS[id][plan]:
			targets[key] = field.anchor(key) + Vector3.UP
			# 길 입구는 실제로 발을 놓는 첫 굽이에서 따로 잰다.
			for floor_row: Dictionary in field.data.floors:
				if floor_row.id == key:
					var v: Array = floor_row.pts[1]
					targets[key + "_bend"] = Vector3(v[0], field.ground.height(v[0], v[2]) + 1.0, v[2])
		var report := {}
		for key: String in targets:
			report[key] = {"tested": 0, "clear": 0, "hit_target": 0, "first": {}, "first_wall": {}}
		while frames.get_position() < frames.get_length():
			var row: Dictionary = JSON.parse_string(frames.get_line())
			if row.get("map", "") != id or not row.get("on_floor", false):
				continue
			var foot := Vector3(row.pos[0], row.pos[1], row.pos[2])
			for key: String in targets:
				_inspect(report[key], key, foot, targets[key], row.tick)
		for key: String in report:
			if report[key].tested == 0:
				push_error("No observations " + key)
				quit(2)
				return
		summary[plan] = {"frames_sha256": FileAccess.get_sha256(source), "rays": report}
	var out := FileAccess.open(args[2], FileAccess.WRITE)
	out.store_string(JSON.stringify(summary, "  ", true) + "\n")
	out.close()
	quit()


func _inspect(report: Dictionary, key: String, foot: Vector3, target: Vector3, tick: int) -> void:
	var eye := foot + Vector3.UP * 1.6
	var dist := eye.distance_to(target)
	if dist > 100.0 or dist < 3.0:
		return
	report.tested += 1
	var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, 1))
	var sample := {"tick": tick, "foot": [foot.x, foot.y, foot.z], "distance_m": dist}
	if ray.is_empty() or ray.position.distance_to(target) <= 3.0:
		report.clear += 1
		if report.first.is_empty():
			report.first = sample
		return
	var piece: Node = ray.collider
	while piece != null and not piece.has_meta("id"):
		piece = piece.get_parent()
	if piece != null and piece.get_meta("id") == key:
		report.hit_target += 1
		if report.first_wall.is_empty():
			report.first_wall = sample
