extends SceneTree
## Compare F and I at identical world sections. L follows the last bend from l_p4 to BOSS.
## Arguments: destination JSON and optional fi (historical) or fil (integrated).
## Terrain and fitted architecture are measured separately. This does not create collision.
const AXES := {
	"f": [Vector2(-240,-362),Vector2(-226,-358.8),Vector2(-214,-356.3),Vector2(-202,-354)],
	"i": [Vector2(190,-297),Vector2(181,-297),Vector2(165,-284),Vector2(158,-268)],
	"l": [Vector2(-328,-40),Vector2(-318,-39),Vector2(-304,-38),Vector2(-290,-38)]
}
const ITEMS := {"f": ["f_skirt"], "i": ["g_trace", "h_trace", "i_trace"], "l": ["l_help", "j_story"]}
const GAP := 0.05
const RUN := 36
const HEIGHTS := [0.2,0.65,1.1,1.55,1.8]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or (args.size() == 2 and args[1] not in ["fi", "fil"]):
		quit(2)
		return
	var out := args[0]
	var fields := "fil" if ResourceLoader.exists("res://art/l/BOSS.tscn") else "fi"
	if args.size() == 2:
		fields = args[1]
	var results := {}
	for key in fields:
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		var boss = stage.get_node("Props/BOSS")
		stage.player.place(stage._arrival("BOSS"))
		for item in ITEMS[key]:
			root.get_node("Journey").mark("taken", item)
		for n in 180:
			await process_frame
		if boss.state() != "open":
			quit(3)
			return
		var parts := {}
		var shell := shell_of(boss, parts)
		if fields == "fil" and not shell:
			push_error("Missing gate mesh: " + key)
			quit(4)
			return
		var sampled := []
		for step in range(2, RUN*2+1):
			var distance := step * 0.5
			var axis := cross_axis(key, distance)
			sampled.append(section(stage, shell, distance, axis[0], axis[1]))
		var axial := []
		for step in range(10,141):
			axial.append(gate_section(stage, shell, boss, step / 10.0))
		results[key] = {"mesh_triangles": shell.get_faces().size()/3 if shell else 0, "rows": sampled,
			"axial": axial, "parts": parts, "gate": gate_details(stage, shell, boss)}
		if fields == "fil" and results[key].gate.lamps.size() <= 2:
			push_error("Too few stone lanterns: " + key)
			quit(4)
			return
		print("SECTION ",key," ",sampled.size()," ",results[key].mesh_triangles)
		print("AXIAL ",key," ",axial.size()," ",parts.size())
	var file := FileAccess.open(out,FileAccess.WRITE)
	file.store_string(JSON.stringify(results, "  ", false, true) + "\n")
	file.close()
	quit()


func shell_of(boss, parts: Dictionary) -> TriangleMesh:
	var skin = boss.get_node_or_null("Skin")
	if not skin or not skin.has_node("Tower"):
		return null
	var faces := PackedVector3Array()
	var resources := {}
	for node in skin.find_children("*","MeshInstance3D",true,false):
		if not node.is_visible_in_tree() or node.name == "Meok" or not node.mesh:
			continue
		# Candle light and painted soil add no solid surface to the road.
		if node.find_parent("Candles") or node.name == &"GroundWear":
			continue
		var mesh_faces: PackedVector3Array = node.mesh.get_faces()
		parts[str(skin.get_path_to(node))] = mesh_faces.size() / 3
		resources[node.mesh] = true
		faces.append_array(node.global_transform * mesh_faces)
	for node in current_scene.find_children("*","MeshInstance3D",true,false):
		if not skin.is_ancestor_of(node) and node.name != "Meok" and node.is_visible_in_tree() and resources.has(node.mesh):
			# The four bridgehead lamps reuse the gate's Stone mesh on F.
			if str(current_scene.get_path_to(node)).match("Pieces/*/Skin/Seokdeung/End?/Stone") and node.has_node("../../../Masonry"):
				continue
			push_error("Extra gate mesh outside Skin: " + str(node.get_path()))
	var soup := TriangleMesh.new()
	if not soup.create_from_faces(faces):
		push_error("No gate mesh")
		return null
	return soup


func section(stage, shell: TriangleMesh, distance: float, center: Vector2, axis: Vector2) -> Dictionary:
	var left := reach(stage, shell, center, axis)
	var right := reach(stage, shell, center, -axis)
	return {"distance": distance, "xz": center, "axis": axis,
		"terrain": snappedf(left[0] + right[0], 0.01), "open": snappedf(left[1] + right[1], 0.01),
		"left": left, "right": right}


# BOSS +Z points toward the approach. Only Tower and Doors inherit the model scale.
# For these straight sections left is the Left leaf (local -X), even on a bend.
func gate_section(stage, shell: TriangleMesh, boss: Node3D, z: float) -> Dictionary:
	var p := boss.global_position + boss.global_basis.z.normalized() * z
	var side := -boss.global_basis.x.normalized()
	return section(stage, shell, z, Vector2(p.x,p.z), Vector2(side.x,side.z))


func gate_details(stage, shell: TriangleMesh, boss: Node3D) -> Dictionary:
	var result := {"origin": boss.global_position, "yaw": boss.global_rotation_degrees.y}
	if not shell:
		return result
	var skin := boss.get_node("Skin") as Node3D
	var tower := skin.get_node("Tower") as Node3D
	var doors := skin.get_node("Doors") as Node3D
	if not doors.transform.is_equal_approx(tower.transform) or not skin.global_transform.is_equal_approx(boss.global_transform):
		push_error("Door/tower alignment")
	result["scale"] = tower.scale
	result["tower_z"] = tower.position.z
	result["doors"] = {}
	result["lamps"] = {}
	for side in ["Left","Right"]:
		var leaf := doors.get_node(side) as MeshInstance3D
		result.doors[side] = {"hinge": boss.to_local(leaf.global_position), "angle": snappedf(leaf.rotation_degrees.y, 0.01)}
	# All visible stone meshes count, regardless of instance names or number of rows.
	for stone: MeshInstance3D in skin.find_children("Stone", "MeshInstance3D", true, false):
		if not stone.is_visible_in_tree() or not stone.mesh or stone.mesh.get_surface_count() == 0:
			continue
		var lamp := stone.get_parent() as Node3D
		var local := boss.to_local(lamp.global_position)
		var row := gate_section(stage, shell, boss, local.z)
		var outward := boss.global_basis.x.normalized() * (-1.0 if local.x < 0 else 1.0)
		result.lamps[str(skin.get_path_to(lamp))] = {"local": local, "world": lamp.global_position, "row": row,
			"edges": lamp_edges(stage, shell, lamp, outward, absf(local.x))}
	return result


# Intersect all stone edges with the gate section through the lamp centre.
# For outside clearance, start beyond the entire silhouette, including its hood.
func lamp_edges(stage, shell: TriangleMesh, lamp: Node3D, outward: Vector3, offset: float) -> Dictionary:
	var stone := lamp.get_node("Stone") as MeshInstance3D
	var along := outward.cross(Vector3.UP)
	var faces := stone.global_transform * stone.mesh.get_faces()
	var inner := INF
	var outer := -INF
	for i in faces.size():
		var a := faces[i] - lamp.global_position
		var b := faces[i - 2 if i % 3 == 2 else i + 1] - lamp.global_position
		var az := a.dot(along)
		var bz := b.dot(along)
		if az * bz > 0.0:
			continue
		var p := a if az == bz else a.lerp(b, az / (az - bz))
		var x := offset + p.dot(outward)
		inner = minf(inner, x)
		outer = maxf(outer, x)
	if outer <= inner:
		push_error("No lantern section " + str(lamp.get_path()))
		return {}
	var start := lamp.global_position + outward * (outer - offset + 0.001)
	var beyond := [0.0,0.0]
	if stage.ground.normal(start.x,start.z).y >= cos(stage.player.FLOOR_LIMIT):
		beyond = reach(stage, shell, Vector2(start.x,start.z), Vector2(outward.x,outward.z))
	return {"inner": snappedf(inner,0.01), "outer": snappedf(outer,0.01), "beyond": beyond}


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
		for lift in HEIGHTS:
			var start := Vector3(center.x,stage.ground.height(center.x,center.y)+lift,center.y)
			var hit := shell.intersect_ray(start,Vector3(axis.x,0,axis.y))
			if not hit.is_empty():
				clear = minf(clear, start.distance_to(hit.position))
	return [snappedf(width,0.01),snappedf(clear,0.01)]
