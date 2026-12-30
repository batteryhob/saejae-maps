extends SceneTree
## Compare the original F and I final bends with later builds at identical world sections.
## Terrain and fitted architecture are measured separately. This does not create collision.
const AXES := {
	"f": [Vector2(-240,-362),Vector2(-226,-358.8),Vector2(-214,-356.3),Vector2(-202,-354)],
	"i": [Vector2(190,-297),Vector2(181,-297),Vector2(165,-284),Vector2(158,-268)]
}
const GAP := 0.05
const RUN := 36


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var results := {}
	for key in AXES:
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		var boss = stage.get_node("Props/BOSS")
		var items: Array = ["f_skirt"] if key == "f" else ["g_trace","h_trace","i_trace"]
		stage.player.place(stage._arrival("BOSS"))
		for item in items:
			root.get_node("Journey").mark("taken", item)
		for n in 180:
			await process_frame
		if boss.state() != "open":
			quit(3)
			return
		var shell := shell_of(boss)
		var sampled := []
		for step in range(2, RUN*2+1):
			var distance := step * 0.5
			var axis := cross_axis(key, distance)
			var left := reach(stage, shell, axis[0], axis[1])
			var right := reach(stage, shell, axis[0], -axis[1])
			sampled.append({"distance": distance, "xz": axis[0], "axis": axis[1],
				"terrain": snappedf(left[0] + right[0], 0.01), "open": snappedf(left[1] + right[1], 0.01),
				"left": left, "right": right})
		results[key] = {"mesh_triangles": shell.get_faces().size()/3 if shell else 0, "rows": sampled}
		print("SECTION ",key," ",sampled.size()," ",results[key].mesh_triangles)
	var file := FileAccess.open(out,FileAccess.WRITE)
	file.store_string(JSON.stringify(results, "  ", false, true) + "\n")
	file.close()
	quit()


func shell_of(boss) -> TriangleMesh:
	var skin = boss.get_node_or_null("Skin")
	if not skin or not skin.has_node("Tower"):
		return null
	var faces := PackedVector3Array()
	for node in skin.find_children("*","MeshInstance3D",true,false):
		if not node.is_visible_in_tree() or node.name == "Meok" or not node.mesh:
			continue
		faces.append_array(node.global_transform * node.mesh.get_faces())
	var soup := TriangleMesh.new()
	if not soup.create_from_faces(faces):
		push_error("No gate mesh")
		return null
	return soup


func cross_axis(key: String, run_m: float) -> Array:
	var knots: Array = AXES[key]
	for i in range(1,knots.size()):
		var p: Vector2 = knots[i-1]
		var leg: Vector2 = knots[i] - p
		if run_m <= leg.length():
			return [p + leg.normalized() * run_m,leg.normalized().orthogonal()]
		run_m -= leg.length()
	return []


func reach(stage, shell: TriangleMesh, center: Vector2, axis: Vector2) -> Array:
	var width := 0.0
	for k in range(1,401):
		var spot := center + axis * (k * GAP)
		if stage.ground.normal(spot.x,spot.y).y < cos(stage.player.FLOOR_LIMIT):
			break
		width = k * GAP
	var clear := width
	if shell:
		for lift in [0.2,0.65,1.1,1.55,1.8]:
			var start := Vector3(center.x,stage.ground.height(center.x,center.y)+lift,center.y)
			var hit := shell.intersect_ray(start,Vector3(axis.x,0,axis.y))
			if not hit.is_empty():
				clear = minf(clear, start.distance_to(hit.position))
	return [snappedf(width,0.01),snappedf(clear,0.01)]
