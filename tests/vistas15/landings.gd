extends SceneTree
## The gap between a mantle and the first trail sample is missing from centreline tests.
## Start at the measured exit from tests/summer/route.py, then run to the actual trail.
const LANDINGS := {
	"g": [Vector3(47.091, 141.533, -122.025), "g_f5"],
	"h": [Vector3(85.347, 209.435, -118.567), "h_f21"],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	for key: String in LANDINGS:
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		var entry: Array = LANDINGS[key]
		var matches: Array = stage.data.floors.filter(func(row): return row.id == entry[1])
		if matches.size() != 1:
			quit(2)
			return
		var point: Array = matches[0].pts[0]
		var report := await _sprint(stage.player, entry[0], Vector3(point[0], point[1], point[2]))
		print("LANDING ", key, " ", JSON.stringify(report))
		if not report.arrived or report.air or report.wall:
			failures += 1
	quit(1 if failures else 0)


func _sprint(player: CharacterBody3D, start: Vector3, end: Vector3) -> Dictionary:
	var axis := (end - start).slide(Vector3.UP).normalized()
	player.place(Transform3D(Basis.looking_at(axis), start))
	for i in 12:
		await physics_frame
	var report := {"arrived": false, "wall": 0, "air": 0, "ticks": 0, "distance": 0.0}
	Input.action_press("run")
	Input.action_press("move_forward")
	for tick in 240:
		await physics_frame
		report.ticks += 1
		if player.is_on_wall():
			report.wall += 1
		if not player.is_on_floor():
			report.air += 1
		report.distance = (player.global_position - start).dot(axis)
		if (end - player.global_position).slide(Vector3.UP).length() < 0.15:
			report.arrived = true
			break
	Input.action_release("move_forward")
	Input.action_release("run")
	return report
