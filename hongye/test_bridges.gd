extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://hongye/test_bridges.gd
## 열다섯 맵의 links를 모두 본다. 끝에 -- bf를 붙이면 그 맵만 돈다.
## 실제 맵과 플레이어를 쓴다. 레버는 입력으로만 열며 기도 저장은 하지 않는다.

const Solids := preload("res://src/geo/solids.gd")
# 홍예를 얹은 다리와 그 밑을 지나는 바닥. 여기 없는 다리는 기본 돌다리로 둔다. 고른 까닭은 README.md에 있다.
const HONGYE := {"b_l1": ["b_f2"], "f_l1": ["f_f9", "f_f24"]}
const TOLERANCE := 0.06  # 판석 표면과 원래 발판의 높이 차이(m)
const CLEAR := 3.0  # 1.8 m 몸과 기본 시점에 여유를 둔다

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, tag: String) -> void:
	if not ok:
		failures += 1
		push_error("[hongye] " + tag)


func _run() -> void:
	var wanted: String = "abcdefghijklmno" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	var seen: Array[String] = []
	for key: String in wanted.split(""):
		if load("res://maps/%s_data.gd" % key).DATA.links.is_empty():
			continue
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			push_error("[hongye] 맵을 열 수 없습니다. " + key)
			quit(2)
			return
		await scene_changed
		await Signal(current_scene, &"playable")
		for _i in 4:
			await physics_frame
		for link: Dictionary in current_scene.data.links:
			await _bridge(current_scene, link)
			seen.append(link.id)
	for id: String in HONGYE:
		_check(not wanted.contains(id.left(1)) or id in seen, id + " 다리 누락")
	print("[hongye] links=", seen, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _bridge(stage: Node, link: Dictionary) -> void:
	var piece: Node3D = stage.piece(link.id)
	var skin := piece.get_node_or_null(^"Skin") as Node3D
	_check(link.open == (link.id != "a_l1"), link.id + " 다리 설정 변경")
	_check(skin != null, link.id + " Skin 누락")
	if not skin:
		return
	_check_collision(piece, link)
	if not link.open:
		await _lever(stage, piece, skin, link)
		return
	_check(skin.is_visible_in_tree() and piece.can_process(), link.id + " 상시 개통 오류")
	if not link.id in HONGYE:
		_slab(skin, link.id)
		return
	_check(skin.scene_file_path == "res://art/%s/%s.tscn" % [stage.data.map, link.id], link.id + " 전용 외형 누락")
	_look(skin)
	var mesh := _surface(skin)
	if mesh:
		_deck(piece, link, mesh)
		for id: String in HONGYE[link.id]:
			_under(stage, link, mesh, id)
	await _walk(stage, link.from, link.to)
	await _walk(stage, link.to, link.from)


# 맵이 세운 통돌 다리. 계절의 붓과 먹선은 grove.gd가 입힌다.
func _slab(skin: Node3D, id: String) -> void:
	var draw := skin.get_child(0) as MeshInstance3D
	var paint := draw.material_override as ShaderMaterial if draw else null
	_check(skin.scene_file_path.is_empty() and draw and draw.has_node("Meok") and paint
			and _painted(paint, preload("res://art/shared/season/stone_link.gdshader")), id + " 기본 돌다리 채색 또는 먹선 변경")
	_check(paint and paint.get_shader_parameter("slab_joints") != false, id + " 기본 판석 줄눈 변경")
	print("[hongye] ", id, " slab")


func _check_collision(piece: Node3D, link: Dictionary) -> void:
	var body := piece.get_node_or_null(^"solid") as StaticBody3D
	var shapes := piece.find_children("*", "CollisionShape3D", true, false)
	if not body or shapes.size() != 1 or piece.find_children("*", "CollisionObject3D", true, false).size() != 1:
		_check(false, link.id + " 판정 누락 또는 중복")
		return
	var holder := shapes[0] as CollisionShape3D
	var shape := holder.shape as ConcavePolygonShape3D
	_check(body.collision_layer == 1 and body.collision_mask == 0 and holder.get_parent() == body
			and not holder.disabled and holder.global_transform.is_equal_approx(Transform3D.IDENTITY)
			and shape and shape.get_faces() == Solids._bridge(link.from, link.to, link.w), link.id + " 원본 충돌 변경")


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, 1)
	return root.world_3d.direct_space_state.intersect_ray(query)


func _lever(stage: Node, piece: Node3D, skin: Node3D, link: Dictionary) -> void:
	var mid: Vector3 = (link.from + link.to) * 0.5
	var lever: Node3D = stage.piece("a_lever1")
	var base := lever.global_position + Vector3.LEFT
	base.y = stage.ground.height(base.x, base.z)
	stage.player.place(Transform3D(Basis(Vector3.UP, -PI / 2.0), base))
	for _i in 8:
		await physics_frame
	_check(skin.scene_file_path.is_empty() and not skin.is_visible_in_tree() and not piece.can_process()
			and _ray(mid + Vector3.UP, mid + Vector3.DOWN).is_empty(), "A 레버 전 표시 또는 충돌")
	_check(stage.player.snapshot().focus == "a_lever1", "A 레버 상호작용 거리")
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	for _i in 3:
		await physics_frame
	var hit := _ray(mid + Vector3.UP, mid + Vector3.DOWN)
	_check(lever.state() == "open" and skin.is_visible_in_tree() and piece.can_process()
			and hit.get("collider") == piece.get_node(^"solid"), "A 레버 후 표시 또는 충돌 누락")
	_slab(skin, link.id)
	print("[hongye] a_l1 lever=", lever.state(), " visible=", skin.is_visible_in_tree(), " collider=", hit.get("collider"))


# 새벽(A–C)과 장마(G–I)는 셰이더를 제 빛으로 돌린 사본으로 갈아 끼운다. 사본의 경로는 원본의 경로로 끝난다(season/turn.gd).
func _painted(coat: ShaderMaterial, source: Shader) -> bool:
	return coat.shader == source or coat.shader.resource_path.ends_with(source.resource_path.trim_prefix("res://"))


func _look(skin: Node3D) -> void:
	for part: String in ["Deck", "Arch"]:
		var draw := skin.get_node_or_null("Masonry/" + part) as MeshInstance3D
		if not draw:
			_check(false, part + " 외형 누락")
			continue
		var shader := draw.get_surface_override_material(0) as ShaderMaterial
		var ink := draw.get_node_or_null(^"Meok") as MeshInstance3D
		_check(ink and ink.is_visible_in_tree() and ink.mesh and ink.material_override, part + " 먹선 누락")
		if not shader:
			_check(false, part + " 채색 누락")
			continue
		_check(shader.get_shader_parameter("vale") is Texture2D, part + " 골짜기 계절 정보 누락")
		if part == "Deck":
			_check(_painted(shader, preload("res://art/shared/season/stone_link.gdshader")), "판석 재질 누락")
			_check(shader.get_shader_parameter("slab_joints") == false, "홍예교 상판 줄눈이 켜짐")
		else:
			_check(_painted(shader, preload("res://jeongja/pavilion.gdshader"))
					and shader.get_shader_parameter("pigment") == 3, "홍예 화강암 채색 누락")


# 외형의 실제 삼각면만 모은다. 검사 때문에 월드에 새 충돌을 만들지 않는다.
func _surface(skin: Node3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for node: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
		if node.name != &"Meok" and node.is_visible_in_tree() and node.mesh:
			faces.append_array(node.global_transform * node.mesh.get_faces())
	var mesh := TriangleMesh.new()
	if faces.is_empty() or not mesh.create_from_faces(faces):
		_check(false, str(skin.get_path()) + " 외형 삼각면 누락")
		return null
	return mesh


# 양 끝 5 cm 안쪽까지 검사한다. 실제 땅이 상판보다 높게 덮이는 접속부도 원본 상판과 대조한다.
func _deck(piece: Node3D, link: Dictionary, mesh: TriangleMesh) -> void:
	var span: Vector3 = link.to - link.from
	var side: Vector3 = span.cross(Vector3.UP).normalized()
	var edge: Vector3 = side * (link.w * 0.5 - 0.05)
	side *= link.w * 0.5 - 0.35
	var inset := 0.05 / span.length()
	var peak := 0.0
	for i in 41:
		var center: Vector3 = link.from + span * lerpf(inset, 1.0 - inset, i / 40.0)
		for point: Vector3 in [center - edge, center - side, center, center + side, center + edge]:
			var high := point + Vector3.UP * CLEAR
			var low := point + Vector3.DOWN
			var art := mesh.intersect_segment(high, low)
			var floor_hit := _ray(high, low)
			if art.is_empty() or floor_hit.is_empty():
				_check(false, "%s 상판 누락 %s" % [link.id, point])
				return
			peak = maxf(peak, absf(art.position.y - point.y))
			if i in range(10, 31) and floor_hit.collider != piece.get_node(^"solid"):
				_check(false, "%s 상판 위 장애물 %s" % [link.id, point])
				return
	_check(peak <= TOLERANCE, "%s 상판 오차 %.3fm" % [link.id, peak])
	print("[hongye] ", link.id, " deck samples=205 max_error=", snappedf(peak, 0.001))


# 실제 아랫길과 다리 중심선의 교점을 구해 건천·물길을 가로막는 면을 확인한다.
func _under(stage: Node, link: Dictionary, mesh: TriangleMesh, id: String) -> void:
	var a := Vector2(link.from.x, link.from.z)
	var b := Vector2(link.to.x, link.to.z)
	for floor_row: Dictionary in stage.data.floors:
		if floor_row.id != id:
			continue
		var pts: Array = floor_row.pts
		for i in range(1, pts.size()):
			var p := Vector2(pts[i - 1][0], pts[i - 1][2])
			var q := Vector2(pts[i][0], pts[i][2])
			var cross_at = Geometry2D.segment_intersects_segment(a, b, p, q)
			if cross_at == null:
				continue
			var along := p.direction_to(q)
			var gap := INF
			for dx: float in [-1.0, 0.0, 1.0]:
				for dz: float in [-1.0, 0.0, 1.0]:
					var pos: Vector2 = cross_at + along * dx + along.orthogonal() * dz
					var foot := Vector3(pos.x, stage.ground.height(pos.x, pos.y), pos.y)
					var hit := mesh.intersect_segment(foot, foot + Vector3.UP * 16.0)
					if hit.is_empty() or not _ray(foot + Vector3.UP * 0.15, foot + Vector3.UP * CLEAR).is_empty():
						_check(false, "%s 하부 교차면 누락 또는 장애물 %s" % [id, foot])
						return
					gap = minf(gap, hit.position.y - foot.y)
			_check(gap >= CLEAR, "%s 하부 공간 부족 %.2fm" % [id, gap])
			print("[hongye] ", id, " min_clearance=", snappedf(gap, 0.01))
			return
	_check(false, id + " 다리와 경로 교점 누락")


func _walk(stage: Node, a: Vector3, b: Vector3) -> void:
	var forward := (b - a).slide(Vector3.UP).normalized()
	var start := a - forward
	var end := b + forward
	start.y = stage.ground.height(start.x, start.z)
	var player: CharacterBody3D = stage.player
	player.place(Transform3D(Basis.looking_at(forward), start))
	for _i in 8:
		await physics_frame
	var grounded := true
	Input.action_press("move_forward")
	for _i in ceili((end - start).length() * 20.0) + 60:
		await physics_frame
		grounded = grounded and player.is_on_floor()
		if (player.global_position - end).dot(forward) >= 0.0:
			break
	Input.action_release("move_forward")
	var error := (player.global_position - end).slide(Vector3.UP).length()
	_check(grounded and error < 0.25, "%s 상판 보행 실패 %s → %s 도착 %s" % [stage.data.map, a, b, player.global_position])
	print("[hongye] ", stage.data.map, " walk=", snappedf((player.global_position - start).dot(forward), 0.01), " grounded=", grounded)
