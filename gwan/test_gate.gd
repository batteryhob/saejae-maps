extends SceneTree
## godot --headless --path . --script res://gwan/test_gate.gd [-- f]
## 게임 맵을 연다. Journey.mark로 플레이 중 기록만 바꾸고 저장과 불러오기는 실행하지 않는다.

const CASES := {
	"f": {"yaw": 80.0, "w": 12.0, "items": ["f_skirt"]},
	"i": {"yaw": -90.0, "w": 12.0, "items": ["g_trace", "h_trace", "i_trace"]},
	"l": {"yaw": 90.0, "w": 13.0, "items": ["l_help", "j_story"]},
}

var _reached := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var journey := root.get_node(^"Journey")
	journey.connect(&"boss_reached", func() -> void: _reached += 1)
	var cases := OS.get_cmdline_user_args()
	if cases.is_empty():
		cases = PackedStringArray(CASES.keys())
	for key: String in cases:
		if not CASES.has(key) or change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			push_error("맵을 열 수 없습니다. " + key)
			quit(2)
			return
		await scene_changed
		await Signal(current_scene, &"playable")
		await process_frame
		var issue := _check(key, current_scene, journey)
		if issue.is_empty() and key != "l":  # 광선은 물리가 한 번 돈 뒤에 닿는다. 채색은 비가 재질을 바꾸기 전에 본다
			await physics_frame
			await physics_frame
			issue = _check_yard(key, current_scene)
		# 직전 기록으로 예약된 지도 갱신을 장면 교체 전에 마친다.
		await process_frame
		await process_frame
		if not issue.is_empty():
			push_error("[gwan] FAIL " + key + " " + issue)
			quit(1)
			return
		print("[gwan] PASS %s, BOSS %s, shut -> open, boss_reached x1" %
				[key, current_scene.get_node(^"Props/BOSS").global_position])
	quit(0)


func _check(key: String, level: Node, journey: Node) -> String:
	var boss := level.get_node_or_null(^"Props/BOSS") as Area3D
	var model := level.get_node_or_null(^"Props/BOSS/Skin") as Node3D
	if boss == null or model == null or not model.is_visible_in_tree():
		return "외형 교체 실패"
	var spec: Dictionary = CASES[key]
	if boss.row.w != spec.w:
		return "관문 통행 폭 오류"
	var expected := Basis(Vector3.UP, deg_to_rad(spec.yaw))
	if not model.global_transform.is_equal_approx(Transform3D(expected, boss.global_position)):
		return "문의 위치 또는 진입 방향 오류"
	if not model.find_children("*", "CollisionObject3D", true, false).is_empty():
		return "관문에 불필요한 판정 추가"
	var zone := boss.get_node_or_null(^"Shape") as CollisionShape3D
	if zone == null or zone.disabled or boss.collision_layer != 8 or not zone.shape is BoxShape3D:
		return "원본 진입 판정 누락"
	if zone.shape.size != Vector3(spec.w, 8, 4) or zone.position != Vector3(0, 2, 0):
		return "원본 진입 판정 변경"
	for portal: Area3D in level.props_of("portal"):
		if portal.has_node(^"Gwan") or not portal.get_node(^"Skin").visible:
			return "이웃 맵 출입구 변경"
	if key == "l":
		if level.swap_path("art", "BOSS") != "" or model.has_node("Tower") or model.has_node("Doors"):
			return "보류 중인 조령관이 배치됨"
		return _check_unlock(boss, model, journey, spec.items)
	if not model.has_node("Tower") or model.key != key:
		return "관문 종류 오류"
	var tower := model.get_node("Tower") as Node3D
	var fit: Vector3 = model.FIT[key]
	if not tower.scale.is_equal_approx(Vector3.ONE * (fit.x / 18.0)) or not tower.position.is_equal_approx(Vector3(0, fit.y, fit.z)):
		return "관문 비례 또는 높이 오류"
	var check := _check_art(tower)
	if not check.is_empty():
		return check
	if not model.reserves_tree_root(tower.to_global(Vector3(9, 2, 0))) or model.reserves_tree_root(tower.to_global(Vector3(0, 0, 16))):
		return "석축 식생 범위 오류"
	if key in ["f","i"]:
		var grove: Node = level.piece("ground").get_node("Skin/SeasonStudy")
		if not grove.built or grove.tree_rows.is_empty():
			return "식생 미배치"
		var roots := 0
		for cell: Dictionary in grove.tree_rows.values():
			for trees: Array in cell.values():
				for pose: Transform3D in trees:
					if model.reserves_tree_root(pose.origin):
						return "관문 내부 나무 " + str(pose.origin)
					roots += 1
		print("[gwan] ", key, " trees outside footing ", roots)
	if not model.has_node("Doors/Left") or not model.has_node("Doors/Right"):
		return "문짝 누락"
	var left := model.get_node("Doors/Left") as MeshInstance3D
	var right := model.get_node("Doors/Right") as MeshInstance3D
	var pair := model.get_node("Doors") as Node3D
	if not pair.transform.is_equal_approx(tower.transform) or pair.get_child_count() != 2:
		return "겹친 문짝 또는 관문과 다른 배율"
	for leaf: MeshInstance3D in [left, right]:
		var expected_foot := 4.68 if key == "l" else 0.24
		var hinge := Vector3(-5.76 if leaf == left else 5.76, 0, 6.85)
		if absf(leaf.get_aabb().position.y - expected_foot) > 0.01 or not leaf.position.is_equal_approx(hinge):
			return "문짝 높이 또는 회전축 오류"
		if not leaf.is_visible_in_tree() or not leaf.has_node("Meok") or not is_zero_approx(leaf.rotation.y):
			return "닫힌 문 또는 먹선 누락"
		var pigments := []
		for idx in leaf.mesh.get_surface_count():
			var layer := leaf.get_surface_override_material(idx) as ShaderMaterial
			if not layer or layer.shader != Paint.LOOK or layer.get_shader_parameter("bristle") != Paint.BRISTLE:
				return "문짝 정자 채색 누락"
			pigments.append(layer.get_shader_parameter("pigment"))
		if not pigments.has(0) or not pigments.has(2):
			return "문짝의 목재 또는 철물 누락"
	var before: Vector3 = level.player.global_position
	level.player.global_position = model.to_global(Vector3(0, 0, 65))
	var issue := _check_unlock(boss, model, journey, spec.items)
	if not issue.is_empty():
		return issue
	if not model.is_processing():
		return "문 열림 신호 누락"
	model._process(3.0)
	if left.rotation.y != 0.0 or right.rotation.y != 0.0:
		return "접근 전 문이 열림"
	level.player.global_position = model.to_global(Vector3(0, 0, 25))
	model._process(0.10)
	if left.rotation.y <= 0.0 or right.rotation.y != 0.0:
		return "왼쪽 경첩 선행 오류"
	model._process(1.0)
	if not (left.rotation.y > -right.rotation.y and right.rotation.y < -0.5):
		return "문이 안쪽으로 열리지 않음"
	model._process(2.0)
	if model.is_processing() or left.rotation_degrees.y < 85 or right.rotation_degrees.y > -85:
		return "완전히 열리지 않음"
	model.toggle_preview()
	model._process(3.0)
	if left.rotation.y != 0.0 or right.rotation.y != 0.0 or boss.state() != "open" or _reached != 1:
		return "검수 동작이 진행 조건에 영향"
	level.player.global_position = level._arrival("BOSS").origin
	model.on_state(boss.state())
	if model.is_processing() or left.rotation_degrees.y < 85 or right.rotation_degrees.y > -85:
		return "관문 복귀 시 문이 닫힘"
	level.player.global_position = before
	return ""


func _check_unlock(boss: Area3D, model: Node3D, journey: Node, items: Array) -> String:
	_reached = 0
	for item: String in items:
		if boss.state() != "shut":
			return "조건이 부족한데 진입이 허용됨"
		boss.presence(false)
		boss.presence(true)
		if _reached != 0 or model.is_processing():
			return "조건이 부족한데 보스 진입"
		journey.mark("taken", item)
	if boss.state() != "open":
		return "조건 완료 후 진입 판정 또는 대역 숨김 오류"
	boss.presence(false)
	boss.presence(true)
	boss.presence(true)
	if _reached != 1:
		return "보스 진입 신호 수 오류"
	return ""


# 석축은 홍예만 열어 두고 몸을 막는다. 마당은 석축만큼 넓고, 문짝과 석등은 땅과 벽에서 떨어져 있어야 한다.
const Stonework = preload("res://gwan/wall.gd")


func _check_yard(key: String, level: Node3D) -> String:
	var boss := level.get_node(^"Props/BOSS") as Area3D
	var tower := boss.get_node(^"Skin/Tower") as Node3D
	var ground: RefCounted = level.ground
	var size := tower.scale.x
	var wall := (tower.get_node("Wall") as MeshInstance3D).get_aabb()
	var half := wall.end.x * size
	var face := wall.end.z * size
	var jamb := Stonework.RADIUS * size
	var lift := func(x: float, z: float) -> float:  # 관문 좌표의 지면 높이
		var p := boss.to_global(Vector3(x, 0, z))
		return ground.height(p.x, p.z)
	var reach := func(x: float, z: float, side: float) -> float:  # x에서 끊기지 않고 걸을 수 있는 거리
		var far := 0.0
		while far < 40.0:
			var p := boss.to_global(Vector3(x + side * far, 0, z))
			if ground.normal(p.x, p.z).y < cos(level.player.FLOOR_LIMIT):
				break
			far += 0.25
		return far
	var block := func(x: float, from: float) -> String:
		var line := PhysicsRayQueryParameters3D.create(boss.to_global(Vector3(x, 1.2, from)), boss.to_global(Vector3(x, 1.2, -from)), 1)
		var hit := level.get_world_3d().direct_space_state.intersect_ray(line)
		return "" if hit.is_empty() else str(hit.collider.get_meta("id", hit.collider.name))
	for from: float in [face + 2.0, -face - 2.0]:
		for x: float in [0.0, jamb - 0.4, 0.4 - jamb]:
			if block.call(x, from) != "":
				return "홍예가 막힘 x %.2f, %s" % [x, block.call(x, from)]
		for side: float in [-1.0, 1.0]:  # 날개 끝은 흙에 묻혀 있어 땅에 먼저 막혀도 된다
			if block.call(side * (jamb + 0.4), from) != key + "_gate" or block.call(side * (half - 0.6), from) == "":
				return "석축을 뚫고 지나감 (%s쪽)" % ("왼" if side < 0 else "오른")
	if boss.row.w * 0.5 < jamb - level.player.RADIUS:
		return "판정을 비켜 홍예를 지나감"
	var narrow := INF
	var z := face + 1.0
	while z <= 20.0:
		narrow = minf(narrow, reach.call(0.0, z, 1.0) + reach.call(0.0, z, -1.0))
		z += 0.5
	if narrow < half * 1.85:
		return "문 앞마당이 석축보다 좁음 %.1f m" % narrow
	for i in 13:  # 석축 밑면과 문짝이 땅에서 뜨거나 깊이 박히지 않는다
		for edge: float in [face, -face]:
			if lift.call(lerpf(-half, half, i / 12.0), edge) < tower.global_position.y:
				return "석축이 땅에서 뜸"
		var turn := deg_to_rad(88.0 * i / 12.0)
		for along: float in [1.0, 3.0, 5.7]:
			var foot := tower.to_global(Vector3(5.76 - along * cos(turn), 0.24, 6.85 - along * sin(turn)))
			if absf(ground.height(foot.x, foot.z) - foot.y) > 0.2:
				return "문짝과 바닥 어긋남 %.2f m" % (ground.height(foot.x, foot.z) - foot.y)
	for side: float in [-1.0, 1.0]:
		var lamp := boss.to_local((boss.get_node("Skin/Seokdeung/" + ("Left" if side < 0 else "Right")) as Node3D).global_position)
		if side * lamp.x < jamb + 1.0 or lamp.z < face + 2.0 or reach.call(lamp.x + side, lamp.z, side) < 3.0:
			return "석등 둘레가 좁음 " + str(lamp)
	print("[gwan] %s yard %.1f m wide, stonework %.1f m, arch %.1f m" % [key, narrow, half * 2.0, jamb * 2.0])
	return ""


# 정자와 공통인 부재는 같은 셰이더, 먹선, 결 방향을 사용해야 한다.
const Paint = preload("res://jeongja/paint.gd")
const Jeongja = preload("res://jeongja/jeongja_fit.gd")
const PARTS := {
	"Granite": ["Arch", "Wall", "Vault", "Parapet", "Piers"],
	"Pine": ["Frame", "Rails", "Brackets", "Posts", "Soffits", "Rafters", "Ceiling", "HipWood", "Gables"],
	"Giwa": ["Giwa", "Pantiles", "Maksae", "TileLaps", "Ridges", "Fascia", "HipEnds", "RidgeEnds"],
	"Maru": ["Maru", "RafterEnds", "GableEnds", "Ceiling", "Frame", "Brackets", "Eaves", "Gables"],
	"Celadon": ["Brackets", "Frame", "Eaves", "Gables"],
}


func _check_art(tower: Node3D) -> String:
	var triangles := 0
	var parts := {}
	var groups := 0
	for part: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Meok":
			continue
		if not part.is_visible_in_tree() or not part.mesh:
			return "보이지 않는 부재 " + str(part.name)
		if part.name in Jeongja.OUTLINED or part.name in [&"Wall", &"Vault", &"Arch", &"Parapet"]:
			var line := part.get_node_or_null("Meok") as MeshInstance3D
			if not line or not line.is_visible_in_tree() or line.mesh == null or line.material_override == null:
				return "먹선 누락 " + str(part.name)
		if part.name == &"Posts":
			var ends := part.get_aabb()
			if absf(ends.position.y-.275) > .001 or absf(ends.end.y-2.94) > .001:
				return "기둥 위아래 명암 위치 오류"
		for idx in part.mesh.get_surface_count():
			var base := part.mesh.surface_get_material(idx) as BaseMaterial3D
			var mat := part.get_surface_override_material(idx) as ShaderMaterial
			if not mat or mat.shader != Paint.LOOK or not base or not base.albedo_texture:
				return "정자 공통 채색 누락 " + str(part.name)
			var pigment := Paint.PALETTE.find(base.resource_name)
			if pigment < 0 or mat.get_shader_parameter("pigment") != pigment or mat.get_shader_parameter("grain") != base.albedo_texture:
				return "안료 또는 붓결 오류 " + str(part.name)
			if mat.get_shader_parameter("post") != (part.name == &"Posts") or mat.get_shader_parameter("bristle") != Paint.BRISTLE:
				return "붓칠 속성 오류 " + str(part.name)
			var size: int = part.mesh.surface_get_array_index_len(idx)
			if size <= 0 or size % 3 != 0:
				return "비어 있는 부재 " + str(part.name)
			triangles += int(size / 3)
			parts[str(part.name) + "/" + base.resource_name] = true
			groups += 1
	for pigment: String in PARTS:
		for part: String in PARTS[pigment]:
			if not parts.has(part + "/" + pigment):
				return "부재/재질 누락 " + part + "/" + pigment
	if triangles != 84942 or groups != 34:
		return "관문 메시 변경 %s / %s" % [triangles, groups]
	return ""
