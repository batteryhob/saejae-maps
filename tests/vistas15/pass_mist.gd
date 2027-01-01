extends SceneTree
## godot --headless --path . --fixed-fps 60 --script res://tests/vistas15/pass_mist.gd
## 송곳니재 일주문은 그대로 서 있고, 등반을 마쳤을 때와 재방문 때 문 너머의 안개만 걷힌다.
const Paint = preload("res://jeongja/paint.gd")
const Jeongja = preload("res://jeongja/jeongja_fit.gd")
const POST_X := 4.6

var reached := 0


func _initialize() -> void:
	_run.call_deferred()


func _load_gate() -> Area3D:
	if change_scene_to_file("res://maps/c.tscn") != OK:
		return null
	await scene_changed
	if not current_scene.snapshot().playable:
		await current_scene.playable
	await physics_frame
	await physics_frame
	return current_scene.get_node_or_null(^"Props/BOSS")


func _matches(gate: Area3D, state: String, opening: float) -> bool:
	if not gate or gate.state() != state:
		return false
	var skin := gate.get_node_or_null(^"Skin")
	if not skin or skin.scene_file_path != "res://art/c/BOSS.tscn":
		return false
	var banks := skin.get_node_or_null(^"Veils") as Node3D
	if not banks or banks.get_child_count() != 3:
		return false
	var tower := skin.get_node_or_null(^"Tower") as Node3D
	if not tower or not banks.global_transform.is_equal_approx(tower.global_transform):
		return false
	var fore := 0
	for veil in banks.get_children():
		if not veil is MeshInstance3D or not veil.is_visible_in_tree() or not veil.mesh:
			return false
		var paint := veil.material_override as ShaderMaterial
		if not paint or not is_equal_approx(paint.get_shader_parameter("opening"), opening):
			return false
		if veil.position.z > 0.0:
			fore += 1
			var bank: Vector4 = paint.get_shader_parameter("bank")
			if veil.position.z < 1.0 or veil.position.z > 2.5 or bank.x > 1.2 or bank.w < 0.3 or bank.w > 0.55:
				return false
	if fore != 1:
		return false
	var issue := _check_ilju(gate)
	if not issue.is_empty():
		push_error(issue)
		return false
	return true


func _check_ilju(gate: Area3D) -> String:
	var skin := gate.get_node(^"Skin")
	var tower := skin.get_node_or_null(^"Tower") as Node3D
	if not tower or not tower.is_visible_in_tree() or tower.scene_file_path != "res://gwan/ilju.glb":
		return "일주문 외형 누락"
	if not tower.global_basis.is_conformal() or not tower.global_basis.y.normalized().is_equal_approx(Vector3.UP):
		return "기둥 기울기 또는 비균등 배율"
	if skin.has_node(^"Doors") or not skin.find_children("*", "CollisionObject3D", true, false).is_empty():
		return "일주문에 문짝 또는 외형 충돌 추가"
	if skin.find_child("Signboard", true, false):
		return "송곳니재 일주문에 현판 추가"
	var zone := gate.get_node_or_null(^"Shape") as CollisionShape3D
	if not zone or zone.disabled or not zone.shape is BoxShape3D or zone.shape.size != Vector3(12, 8, 4) \
			or zone.position != Vector3(0, 2, 0) or gate.collision_layer != 8 or gate.row.requires != ["climb"]:
		return "송곳니재 문턱 판정 또는 등반 조건 변경"
	for name in ["Posts", "Piers", "Giwa", "Maksae", "RafterEnds"]:
		var draw := tower.get_node_or_null(name) as MeshInstance3D
		if not draw or not draw.is_visible_in_tree() or not draw.mesh or draw.mesh.get_surface_count() == 0:
			return "일주문 부재 누락 " + name
	for draw: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if draw.name == &"Meok":
			continue
		if draw.name in Jeongja.OUTLINED:
			var stroke := draw.get_node_or_null(^"Meok") as MeshInstance3D
			if not stroke or not stroke.is_visible_in_tree() or not stroke.mesh or not stroke.material_override:
				return "일주문 먹선 누락 " + str(draw.name)
		for i in draw.mesh.get_surface_count():
			var base := draw.mesh.surface_get_material(i) as BaseMaterial3D
			var coat := draw.get_surface_override_material(i) as ShaderMaterial
			if not base or not base.albedo_texture or not coat or not coat.shader:
				return "일주문 채색 누락 " + str(draw.name)
			var pigment := Paint.PALETTE.find(base.resource_name)
			if pigment < 0 or coat.get_shader_parameter("pigment") != pigment \
					or coat.get_shader_parameter("grain") != base.albedo_texture \
					or coat.get_shader_parameter("bristle") != Paint.BRISTLE \
					or coat.get_shader_parameter("post") != (draw.name == &"Posts"):
				return "일주문 안료 또는 붓결 오류 " + str(draw.name)
	return _check_opening(tower)


# 길을 따라 돌아선 기둥축에 직접 광선을 쏜다. 양 기둥은 몸을 막고 그 사이를 비운다.
func _check_opening(tower: Node3D) -> String:
	var solid := current_scene.get_node_or_null(^"Pieces/c_posts")
	if not solid:
		return "일주문 기둥 충돌 누락"
	var posts := tower.get_node(^"Posts") as MeshInstance3D
	var sides := {}
	for vertex: Vector3 in posts.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var local := posts.transform * vertex
		if Vector2(absf(local.x) - POST_X, local.z).length() > 0.45:
			return "일주문 기둥이 충돌축을 벗어남"
		sides[signf(local.x)] = true
	if sides.size() != 2:
		return "일주문 기둥 한쪽 누락"
	# 양쪽 주춧돌의 모서리마다 땅에 닿는지 확인한다.
	var piers := tower.get_node(^"Piers") as MeshInstance3D
	var bounds := piers.global_transform * piers.get_aabb()
	for vertex: Vector3 in piers.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var rim := piers.to_global(vertex)
		var height: float = current_scene.ground.height(rim.x, rim.z)
		if height < bounds.position.y or height >= bounds.end.y:
			return "일주문 주춧돌이 뜨거나 묻힘 " + str(rim)
	var space := tower.get_world_3d().direct_space_state
	for x: float in [-POST_X, -POST_X * 0.5, 0.0, POST_X * 0.5, POST_X]:
		var at := tower.to_global(Vector3(x, 0, 0))
		at.y = current_scene.ground.height(at.x, at.z) + 1.2
		var step := tower.global_basis.z.normalized() * 1.5
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + step, at - step, 1))
		if absf(x) == POST_X:
			if hit.is_empty() or (hit.collider != solid and not solid.is_ancestor_of(hit.collider)):
				return "일주문 기둥 충돌 불일치 x=%.1f" % x
		elif not hit.is_empty():
			return "일주문 통로 막힘 x=%.1f" % x
	return ""


func _run() -> void:
	var journey = root.get_node(^"Journey")
	journey.boss_reached.connect(func(): reached += 1)
	var gate = await _load_gate()
	var ok := _matches(gate, "shut", 0.0)
	if not ok:
		push_error("C의 일주문 또는 닫힌 골안개 오류")
		quit(1)
		return
	gate.presence(false)
	gate.presence(true)
	ok = ok and reached == 0 and _matches(gate, "shut", 0.0)
	journey.mark("lesson", "climb")
	gate.presence(false)
	gate.presence(true)
	ok = ok and reached == 1 and gate.state() == "open"
	for i in 110:
		await process_frame
	ok = ok and _matches(gate, "open", 1.0)
	gate = await _load_gate()
	ok = ok and _matches(gate, "open", 1.0) and reached == 1
	print("[pass_mist] shut, climb, revisit: ", ok, " boss_reached=", reached)
	quit(0 if ok else 1)
