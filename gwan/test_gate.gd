extends SceneTree
## godot --headless --path . --script res://gwan/test_gate.gd [-- f i l o]
## 게임 맵을 연다. Journey.mark로 플레이 중 기록만 바꾸고 저장과 불러오기는 실행하지 않는다.

const CASES := {
	"f": {"yaw": 80.0, "w": 12.0, "items": ["f_skirt"], "road": "f_f10"},
	"i": {"yaw": -90.0, "w": 12.0, "items": ["g_trace", "h_trace", "i_trace"], "road": "i_f7"},
	"l": {"yaw": 90.0, "w": 13.0, "items": ["l_help", "j_story"], "road": "l_gate"},
	"o": {"yaw": -115.0, "w": 11.0, "items": [], "road": "o_f22"},
}
const Wall = preload("res://gwan/wall.gd")
const Review = preload("res://gwan/review/camera.gd")
const TITLES := {"f": "주흘관", "i": "조곡관", "l": "조령관", "o": "운학문"}
const LETTERS = preload("res://art/shared/inscriptions.png")

var _reached := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var journey := root.get_node(^"Journey")
	journey.connect(&"boss_reached", func() -> void: _reached += 1)
	var cases := OS.get_cmdline_user_args()
	if cases.is_empty():
		cases = PackedStringArray(Review.MAPS)  # 세 관문 검수 장면과 같은 기본 순서
	if Review.MAPS + ["o"] != CASES.keys():
		push_error("[gwan] FAIL 검수 장면 목록이 관문과 다름")
		quit(1)
		return
	for key: String in cases:
		if not CASES.has(key) or change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			push_error("맵을 열 수 없습니다. " + key)
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		await process_frame
		var issue := _check(key, current_scene, journey)
		if issue.is_empty():  # 광선은 물리가 한 번 돈 뒤에 닿는다. 채색은 비가 재질을 바꾸기 전에 본다
			await physics_frame
			await physics_frame
			issue = _check_yard(key, current_scene)
		if issue.is_empty():
			issue = _check_lamps(key, current_scene)
		# 직전 기록으로 예약된 지도 갱신을 장면 교체 전에 마친다.
		await process_frame
		await process_frame
		if not issue.is_empty():
			push_error("[gwan] FAIL " + key + " " + issue)
			quit(1)
			return
		var transition := "open on approach" if key == "o" else "shut -> open"
		print("[gwan] PASS %s, BOSS %s, %s, boss_reached x1" %
				[key, current_scene.get_node(^"Props/BOSS").global_position, transition])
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
	if not model.has_node("Tower") or model.key != key:
		return "관문 종류 오류"
	var tower := model.get_node("Tower") as Node3D
	var expected_model := "res://gwan/summit.glb" if key == "o" else "res://gwan/gwan.glb"
	if tower.scene_file_path != expected_model or model.scene_file_path != "res://art/%s/BOSS.tscn" % key:
		return "잘못된 관문 외형 " + tower.scene_file_path
	if key == "o" and (not boss.row.requires.is_empty() or boss.state() != "open"):
		return "학주전 진입에 조건이 붙음"
	var fit: Vector3 = Wall.FIT[key]
	if not tower.scale.is_equal_approx(Vector3.ONE * (fit.x / 18.0)) or not tower.position.is_equal_approx(Vector3(0, fit.y, fit.z)):
		return "관문 비례 또는 높이 오류"
	var look := _look(level)
	var check := _check_art(tower, look, key)
	if not check.is_empty():
		return check
	check = _check_weather(tower, level.ground)
	if not check.is_empty():
		return check
	for stone: MeshInstance3D in model.get_node(^"Seokdeung").find_children("Stone", "MeshInstance3D", true, false):
		if (stone.get_surface_override_material(0) as ShaderMaterial).shader != look:
			return "석등의 붓이 문루와 다름 " + str(stone.get_parent().name)
	if not model.reserves_tree_root(tower.to_global(Vector3(9, 2, 0))) or model.reserves_tree_root(tower.to_global(Vector3(0, 0, 16))):
		return "석축 식생 범위 오류"
	var roots := _trees(level)
	if roots.is_empty():
		return "식생 미배치"
	for root: Vector3 in roots:
		if model.reserves_tree_root(root):
			return "관문 내부 나무 " + str(root)
	print("[gwan] ", key, " trees outside footing ", roots.size())
	if not model.has_node("Doors/Left") or not model.has_node("Doors/Right"):
		return "문짝 누락"
	var left := model.get_node("Doors/Left") as MeshInstance3D
	var right := model.get_node("Doors/Right") as MeshInstance3D
	var pair := model.get_node("Doors") as Node3D
	if not pair.transform.is_equal_approx(tower.transform) or pair.get_child_count() != 2:
		return "겹친 문짝 또는 관문과 다른 배율"
	for leaf: MeshInstance3D in [left, right]:
		var hinge := Vector3(-5.76 if leaf == left else 5.76, 0, 6.85)
		if absf(leaf.get_aabb().position.y - 0.24) > 0.01 or not leaf.position.is_equal_approx(hinge):
			return "문짝 높이 또는 회전축 오류"
		if not leaf.is_visible_in_tree() or not leaf.has_node("Meok") or not is_zero_approx(leaf.rotation.y):
			return "닫힌 문 또는 먹선 누락"
		var pigments := []
		for idx in leaf.mesh.get_surface_count():
			var layer := leaf.get_surface_override_material(idx) as ShaderMaterial
			if not layer or layer.shader != look or layer.get_shader_parameter("bristle") != Paint.BRISTLE:
				return "문짝 정자 채색 누락"
			pigments.append(layer.get_shader_parameter("pigment"))
		if not pigments.has(0) or not pigments.has(2):
			return "문짝의 목재 또는 철물 누락"
	var before: Vector3 = level.player.global_position
	# 조건 없는 학둥지봉도 문턱에서 27 m 안으로 들어올 때까지 문짝은 기다린다.
	var threshold := pair.position.z + left.position.z * pair.scale.z
	level.player.global_position = model.to_global(Vector3(0, 0, threshold + 27.1))
	var issue := _check_unlock(boss, model, journey, spec.items)
	if not issue.is_empty():
		return issue
	if not model.is_processing():
		return "문 열림 신호 누락"
	model._process(3.0)
	if left.rotation.y != 0.0 or right.rotation.y != 0.0:
		return "접근 전 문이 열림"
	level.player.global_position = model.to_global(Vector3(0, 0, threshold + 26.9))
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


func _trees(level: Node) -> PackedVector3Array:
	var roots := PackedVector3Array()
	for cell: Dictionary in level.piece("ground").get_node("Skin/SeasonStudy").tree_rows.values():
		for trees: Array in cell.values():
			for pose: Transform3D in trees:
				roots.append(pose.origin)
	return roots


# 석축은 홍예만 열어 두고 몸을 막는다. 마당은 석축만큼 넓고, 석축과 문짝은 땅에 맞아야 한다.
func _check_yard(key: String, level: Node3D) -> String:
	var boss := level.get_node(^"Props/BOSS") as Area3D
	var tower := boss.get_node(^"Skin/Tower") as Node3D
	var ground: RefCounted = level.ground
	var size := tower.scale.x
	var wall := (tower.get_node("Wall") as MeshInstance3D).get_aabb()
	var half := wall.end.x * size
	var face := wall.end.z * size
	var jamb := Wall.RADIUS * size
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
			if block.call(side * (jamb + 0.4), from) != Wall.ROW[key] or block.call(side * (half - 0.6), from) == "":
				return "석축을 뚫고 지나감 (%s쪽)" % ("왼" if side < 0 else "오른")
	if boss.row.w * 0.5 < jamb - level.player.RADIUS:
		return "판정을 비켜 홍예를 지나감"
	var narrow := INF
	var z := face + 1.0
	while z <= 20.0:
		narrow = minf(narrow, reach.call(0.0, z, 1.0) + reach.call(0.0, z, -1.0))
		z += 0.5
	# 학둥지봉은 진입로가 좁아도 석축 앞에서는 양쪽 돌쌓기가 보여야 한다.
	# 홍예에서 모서리까지 80% 지점의 아랫단을 바라본다. 맨 끝은 산에 맞닿아도 된다.
	if key == "o":
		var eye := boss.to_global(Vector3(0, 0, 34))
		eye.y = ground.height(eye.x, eye.z) + 1.7
		var space := level.get_world_3d().direct_space_state
		for side: float in [-1.0, 1.0]:
			var x := side * lerpf(jamb, half, 0.8)
			var target := boss.to_global(Vector3(x, 2.0, face - 0.5))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, 1))
			if hit.is_empty() or hit.collider.get_meta("id", "") != Wall.ROW[key]:
				return "산길에서 석축 앞면이 가려짐 x %.2f" % x
		# 장식 나무는 광선에 걸리지 않는다. 석축 바로 앞에 뿌리가 있는지도 확인한다.
		for root: Vector3 in _trees(level):
			var pos := boss.to_local(root)
			if absf(pos.x) < half and pos.z >= face and pos.z <= face + 5.0:
				return "석축 전면을 가리는 나무 " + str(root)
	var required := jamb * 2.0 if key == "o" else half * 1.85
	if narrow < required:
		return "문 앞마당 부족 %.1f m (필요 %.1f m)" % [narrow, required]
	for i in 13:  # 석축 밑면과 문짝이 땅에서 뜨거나 깊이 박히지 않는다
		for edge: float in [face, -face]:
			if lift.call(lerpf(-half, half, i / 12.0), edge) < tower.global_position.y:
				return "석축이 땅에서 뜸"
		var turn := deg_to_rad(88.0 * i / 12.0)
		for side: float in [-1.0, 1.0]:
			for along: float in [1.0, 3.0, 5.7]:
				var foot := tower.to_global(Vector3(side * (5.76 - along * cos(turn)), 0.24, 6.85 - along * sin(turn)))
				if absf(ground.height(foot.x, foot.z) - foot.y) > 0.2:
					return "문짝과 바닥 어긋남 %.2f m" % (ground.height(foot.x, foot.z) - foot.y)
	print("[gwan] %s yard %.1f m wide, stonework %.1f m, arch %.1f m" % [key, narrow, half * 2.0, jamb * 2.0])
	return ""


# 석등은 길 양옆에 세 쌍씩 마주 보고 서고 불집마다 초가 하나 있다. 길, 싸움터, 다른 물건, 나무를 침범하지 않고 발밑이 뜨지 않아야 한다.
func _check_lamps(key: String, level: Node3D) -> String:
	var boss := level.get_node(^"Props/BOSS") as Area3D
	var tower := boss.get_node(^"Skin/Tower") as Node3D
	var ground: RefCounted = level.ground
	var lamps := boss.get_node(^"Skin/Seokdeung").get_children()
	if lamps.size() != 6:
		return "석등 %d기" % lamps.size()
	var flat := func(p: Vector3) -> Vector2: return Vector2(p.x, p.z)
	var road := PackedVector2Array()
	for row: Dictionary in level.data.floors:
		if row.id == CASES[key].road:
			for p: PackedFloat32Array in ground.trace(row.pts, 0.5):
				road.append(Vector2(p[0], p[2]))
	if road.size() < 2:
		return "산길 중심선 없음 " + CASES[key].road
	var trees := _trees(level)
	var previous_station := INF  # 길 자료의 순서는 입구에서 관문 쪽이다
	var narrow := INF
	for n in lamps.size():
		var lamp := lamps[n] as Node3D
		var stone := lamp.get_node_or_null(^"Stone") as MeshInstance3D
		var at := lamp.global_position
		var who := "석등 %s %s " % [lamp.name, boss.to_local(at).snappedf(0.1)]
		if not stone or not stone.is_visible_in_tree() or not stone.has_node(^"Meok"):
			return who + "외형 누락"
		var candles := lamp.get_node_or_null(^"Candles") as Node3D
		if not candles or not candles.is_lit():
			return who + "처음부터 켜진 촛불 누락"
		for glow in [^"Flame1", ^"Spill"]:
			var part := candles.get_node_or_null(glow) as MeshInstance3D
			if not part or not part.mesh or not part.is_visible_in_tree():
				return who + "촛불 또는 바닥빛 누락"
		if not lamp.find_children("*", "Light3D", true, false).is_empty() or not lamp.find_children("*", "CollisionObject3D", true, false).is_empty():
			return who + "별도 광원이나 판정 추가"
		var foot := stone.get_aabb()
		for i in 16:
			var rim := at + Vector3(foot.end.x, 0, 0).rotated(Vector3.UP, TAU * i / 16.0)
			var lift: float = ground.height(rim.x, rim.z) - at.y
			if lift < foot.position.y or lift > 0.25:
				return who + "발밑이 뜨거나 묻힘 %.2f m" % lift
		var gap := INF
		for p in road:
			gap = minf(gap, p.distance_to(flat.call(at)))
		if gap < 4.5 or gap > (10.5 if key == "l" else 8.0) and n > 1:  # L의 마당은 문에서 멀어지며 넓어진다
			return who + "길에서 %.1f m" % gap
		narrow = minf(narrow, gap)
		for arena: Dictionary in level.data.arenas:
			if flat.call(at).distance_to(flat.call(arena.center)) < arena.clear:
				return who + "싸움터 안"
		for prop: Dictionary in level.data.props:
			if prop.id != "BOSS" and prop.pos is Vector3 and flat.call(at).distance_to(flat.call(prop.pos)) < 6.0:
				return who + "가까운 물건 " + prop.id
		for root in trees:
			if flat.call(at).distance_to(flat.call(root)) < 2.0:
				return who + "나무와 겹침"
		for other in n:
			if at.distance_to(lamps[other].global_position) < 3.0:
				return who + "사이가 좁음"
		if n % 2 == 1:  # 마주 선 둘은 길의 양쪽에 있다
			var left := boss.to_local(lamps[n - 1].global_position)
			var right := boss.to_local(at)
			if left.x >= right.x or Vector2(left.x - right.x, left.z - right.z).length() < 9.0:
				return who + "마주 선 사이가 좁음"
			# Check the actual curved trail, not the extended BOSS axis.
			var a: Vector2 = flat.call(lamps[n - 1].global_position)
			var b: Vector2 = flat.call(at)
			var station := -1.0
			for i in range(1, road.size()):
				var crossing = Geometry2D.segment_intersects_segment(a, b, road[i - 1], road[i])
				if crossing != null:
					station = float(i - 1) + road[i - 1].distance_to(crossing) / road[i - 1].distance_to(road[i])
					var tangent := (road[i] - road[i - 1]).normalized()
					var skew := absf(rad_to_deg(asin(clampf(tangent.dot(a.direction_to(b)), -1, 1))))
					print("[gwan] %s %s left=%.2f right=%.2f skew=%.1f" %
							[key, lamp.name, a.distance_to(crossing), b.distance_to(crossing), skew])
					break
			if station < 0.0 or station >= previous_station:
				return who + "굽은 길을 사이에 두지 않았거나 순서가 뒤바뀜"
			previous_station = station
	for lamp: Node3D in [lamps[0], lamps[1]]:  # 첫 쌍은 홍예를 가리지 않게 문설주 옆에 선다
		var at := boss.to_local(lamp.global_position)
		var wall := (tower.get_node(^"Wall") as MeshInstance3D).get_aabb()
		if absf(at.x) < Wall.RADIUS * tower.scale.x + 1.0 or at.z < wall.end.z * tower.scale.x + 2.0:
			return "첫 석등이 문에 붙음 " + str(at)
	print("[gwan] %s lanterns %d, nearest to road centre %.1f m" % [key, lamps.size(), narrow])
	return ""


# 정자와 공통인 부재는 같은 셰이더, 먹선, 결 방향을 사용해야 한다.
const Paint = preload("res://jeongja/paint.gd")
const Jeongja = preload("res://jeongja/jeongja_fit.gd")
const Built = preload("res://art/shared/season/built.gd")
const PARTS := {
	"Granite": ["Arch", "Wall", "Vault", "Parapet", "Piers"],
	"Pine": ["Frame", "Rails", "Brackets", "Posts", "Soffits", "Rafters", "Ceiling", "HipWood", "Gables"],
	"Giwa": ["Giwa", "Pantiles", "Maksae", "TileLaps", "Ridges", "Fascia", "HipEnds", "RidgeEnds"],
	"Maru": ["Maru", "RafterEnds", "GableEnds", "Ceiling", "Frame", "Brackets", "Eaves", "Gables"],
	"Celadon": ["Brackets", "Frame", "Eaves", "Gables"],
}


# 이 맵에서 지은 것이 쓰는 붓. 해질녘에는 정자나 성황당처럼 관문도 붓을 바꾼다.
func _look(level: Node) -> Shader:
	var probe := Node3D.new()
	var part := MeshInstance3D.new()
	var coat := ShaderMaterial.new()
	coat.shader = Paint.LOOK
	part.mesh = BoxMesh.new()
	part.material_override = coat
	probe.add_child(part)
	Built.settle(level, probe)
	probe.free()
	return coat.shader


func _check_signboard(board: MeshInstance3D, key: String) -> String:
	if not board or not board.mesh or board.mesh.get_surface_count() != 1:
		return "현판 또는 단일 표면 누락"
	if board.get_meta(&"title", "") != TITLES[key]:
		return "관문 현판 이름 오류"
	var mat := board.get_surface_override_material(0) as ShaderMaterial
	if not mat or mat.get_shader_parameter("inscriptions") != LETTERS \
			or mat.get_shader_parameter("inscription_row") != TITLES.keys().find(key):
		return "현판 글씨 또는 글자판 행 오류"
	if not board.basis.is_equal_approx(Basis(Vector3.RIGHT, PI / 4.0)):
		return "현판 윗변이 앞으로 45도 기울지 않음"
	var size := Vector2(4.746, 1.848)
	if not Vector2(board.get_meta(&"width", 0.0), board.get_meta(&"height", 0.0)).is_equal_approx(size):
		return "현판 규격 오류"
	# 뒤판 모따기가 끝나는 테두리에서 폭과 높이를 잰다.
	var rim := AABB()
	for vertex: Vector3 in board.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if is_equal_approx(vertex.z, 0.014 * size.y):
			rim = rim.expand(vertex)
	if not Vector2(rim.size.x, rim.size.y).is_equal_approx(size):
		return "현판 테두리 폭 또는 높이 오류"
	var heel := board.transform * Vector3(0, -0.488 * size.y, 0)
	if heel.distance_to(Vector3(0, 18.708 if key == "o" else 19.41, 4.73)) > 0.001:
		return "현판 뒤판과 가로보의 접점 오류"
	return ""


# 양쪽 입구와 터널을 가로지르는 한 장의 높이 지도. 돌 받침이나 여장으로 번지면 안 된다.
func _check_weather(tower: Node3D, ground: RefCounted) -> String:
	var wall := tower.get_node(^"Wall") as MeshInstance3D
	var coat := wall.get_surface_override_material(0) as ShaderMaterial
	var grade := coat.get_shader_parameter("gate_grade") as Texture2D
	if not grade or grade.get_size() != Vector2(33, 19):
		return "석축 지면 높이 지도 누락"
	var grid := Vector3(1.0 / 33, 1.0 / 19, tower.scale.y)
	for name: NodePath in [^"Wall", ^"Arch", ^"Vault", ^"Piers", ^"Parapet", ^"Signboard"]:
		var part := tower.get_node(name) as MeshInstance3D
		var paint := part.get_surface_override_material(0) as ShaderMaterial
		if name in [^"Wall", ^"Arch", ^"Vault"]:
			if paint.get_shader_parameter("gate_grade") != grade or not grid.is_equal_approx(paint.get_shader_parameter("gate_grid")):
				return "석축 지면 높이 지도·배율 불일치 " + str(name)
		elif paint.get_shader_parameter("gate_grade") != null:
			return "석축 밖으로 번진 이끼 " + str(name)
	var image := grade.get_image()
	for x in [-12, -6, 6, 12]:
		for z in [-8, 0, 8]:
			var at := tower.to_global(Vector3(x, 0, z))
			var rise: float = ground.height(at.x, at.z) - at.y
			if absf(image.get_pixel(x + 16, z + 9).r - rise) > 0.02:
				return "석축 이끼가 지면과 맞지 않음 " + str(at)
	return ""


func _check_art(tower: Node3D, look: Shader, key: String) -> String:
	var board := tower.get_node_or_null(^"Signboard") as MeshInstance3D
	var issue := _check_signboard(board, key)
	if not issue.is_empty():
		return issue
	var candles := tower.get_node_or_null(^"Candles")
	var triangles := 0
	var parts := {}
	var groups := 0
	for part: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Meok" or (candles and candles.is_ancestor_of(part)):
			continue
		if not part.is_visible_in_tree() or not part.mesh:
			return "보이지 않는 부재 " + str(part.name)
		if part == board or part.name in Jeongja.OUTLINED or part.name in [&"Wall", &"Vault", &"Arch", &"Parapet"]:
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
			if not mat or mat.shader != look or not base or not base.albedo_texture:
				return "정자 공통 채색 누락 " + str(part.name)
			var pigment := Paint.PALETTE.find(base.resource_name)
			if pigment < 0 or mat.get_shader_parameter("pigment") != pigment or mat.get_shader_parameter("grain") != base.albedo_texture:
				return "안료 또는 붓결 오류 " + str(part.name)
			if mat.get_shader_parameter("post") != (part.name == &"Posts") or mat.get_shader_parameter("bristle") != Paint.BRISTLE:
				return "붓칠 속성 오류 " + str(part.name)
			var size: int = part.mesh.surface_get_array_index_len(idx)
			if size <= 0 or size % 3 != 0:
				return "비어 있는 부재 " + str(part.name)
			if part == board:
				# 현판은 정자 안료와 먹선만 공유하고 원본 문루 GLB 집계에서는 분리한다.
				if base.resource_name != "Pine" or size != 172 * 3:
					return "현판 소나무 안료 또는 판재 면 누락"
				continue
			triangles += int(size / 3)
			parts[str(part.name) + "/" + base.resource_name] = true
			groups += 1
	for pigment: String in PARTS:
		for part: String in PARTS[pigment]:
			if not parts.has(part + "/" + pigment):
				return "부재/재질 누락 " + part + "/" + pigment
	if groups != 34 or triangles != (147202 if key == "o" else 84942):
		return "관문 메시 변경 %s / %s" % [triangles, groups]
	return _check_tiers(tower) if key == "o" else ""


# 막새와 마루는 두 층이 각각 한 메시에 들어 있다. 부재별로 높이를 나눠 실제 양 끝을 잰다.
func _tier_bounds(part: MeshInstance3D) -> Array[AABB]:
	var split := part.get_aabb().get_center().y
	var layers: Array[AABB] = [AABB(), AABB()]
	for vertex: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var i := 0 if vertex.y < split else 1
		var point := part.transform * vertex
		var box := layers[i]
		layers[i] = AABB(point, Vector3.ZERO) if box == AABB() else box.expand(point)
	return layers


func _check_tiers(tower: Node3D) -> String:
	var eaves := _tier_bounds(tower.get_node(^"Maksae") as MeshInstance3D)
	var bottom := eaves[0].size.x * tower.scale.x
	var top := eaves[1].size.x * tower.scale.x
	var gap := eaves[1].position.y - eaves[0].end.y
	if top <= 0.0 or top >= bottom or gap < (eaves[1].end.y - eaves[0].position.y) * 0.25:
		return "중층 문루의 아래·위 처마 분리 또는 폭 오류"
	if absf(bottom - 29.45) > 0.03 or absf(top - 25.00) > 0.05:
		return "중층 막새 폭 %.2f / %.2f m" % [bottom, top]
	var decks := _tier_bounds(tower.get_node(^"Maru") as MeshInstance3D)
	if decks[1].size.x <= 0.0 or decks[1].size.x >= decks[0].size.x:
		return "상층 마루가 없거나 하층보다 좁지 않음"
	# 정면 양 끝의 소나무 가로보 밑면에서 마루 윗면까지의 유효 높이. 마루 밑 장선은 제외한다.
	var frame := tower.get_node(^"Frame") as MeshInstance3D
	var clear := [INF, INF]
	for surface in frame.mesh.get_surface_count():
		if frame.mesh.surface_get_material(surface).resource_name != "Pine":
			continue
		for vertex: Vector3 in frame.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var point := frame.transform * vertex
			var i := 0 if point.y < decks[1].position.y else 1
			var deck := decks[i]
			var height := point.y - deck.end.y
			if height > 1.0 and point.z > deck.end.z * 0.7 and absf(point.x) > deck.size.x * 0.4:
				clear[i] = minf(clear[i], height * tower.scale.y)
	var expected := [3.67, 3.30]
	for i in 2:
		if absf(clear[i] - expected[i]) > 0.02:
			return "%d층 마루~가로보 높이 %.3f m (기준 %.2f ±0.02 m)" % [i + 1, clear[i], expected[i]]
	print("[gwan] o lower/upper eaves %.2f / %.2f m" % [bottom, top])
	print("[gwan] o lower/upper clearance %.3f / %.3f m" % clear)
	return ""
