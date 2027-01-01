extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://hongye/test_bridges.gd
## -- abfk --fine 으로 검사하면 자락은 5cm, B·F 갓돌 가장자리는 1cm 간격으로 잰다.
## 열다섯 맵의 links를 모두 본다. 끝에 -- bf를 붙이면 그 맵만 돈다.
## 실제 맵과 플레이어를 쓴다. 다리는 모두 처음부터 열려 있고, 위와 밑을 이동 입력만으로 양쪽에서 지난다. 저장은 하지 않는다.

const Solids := preload("res://src/geo/solids.gd")
const Span := preload("res://hongye/span.gd")
# 홍예를 얹은 다리와 그 밑을 지나는 바닥. K의 두 갈래는 구름다리다.
const HONGYE := {"a_l1": ["a_f3"], "b_l1": ["b_f2"], "f_l1": ["f_f9", "f_f24"]}
const GUREUM := {
	"k_l1": {"glb": "res://hongye/gureum_west.glb", "sag": 4.75, "under": ["k_fw"]},
	"k_l2": {"glb": "res://hongye/gureum.glb", "sag": 5.60, "under": ["k_fe"]},
}
const SEATED := ["b_l1", "f_l1"]  # bridge.gd가 곁의 자락에 돌을 앉히는 다리. A의 모형은 자락까지 깔려 있다
# 밑길의 가운데 줄에서 좌우로 하부 여유를 재는 폭(m). A의 비탈 상판은 0.4 m만 물가로 가도 지도의 판정부터 3 m 밑으로 내려온다.
const REACH := {"a_l1": 0.0}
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
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		for _i in 4:
			await physics_frame
		for link: Dictionary in current_scene.data.links:
			await _bridge(current_scene, link)
			seen.append(link.id)
	for id: String in HONGYE.keys() + GUREUM.keys():
		_check(not wanted.contains(id.left(1)) or id in seen, id + " 다리 누락")
	print("[hongye] links=", seen, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _bridge(stage: Node, link: Dictionary) -> void:
	var piece: Node3D = stage.piece(link.id)
	var skin := piece.get_node_or_null(^"Skin") as Node3D
	_check(skin != null, link.id + " Skin 누락")
	if not skin:
		return
	_check_collision(piece, link)
	_check(skin.is_visible_in_tree() and piece.can_process(), link.id + " 상시 개통 오류")
	if link.id in HONGYE or link.id in GUREUM:
		_check(skin.scene_file_path == "res://art/%s/%s.tscn" % [stage.data.map, link.id], link.id + " 전용 외형 누락")
		_check(("%s/%s" % [stage.data.map, link.id]) in stage.NEEDED.art, link.id + " 필수 장면 등록 누락")
		if link.id in GUREUM:
			_check(("k/" + link.id) in stage.NEEDED.pieces, link.id + " 구름다리 필수 판정 등록 누락")
			_gureum(skin, link.id)
			if "--fine" in OS.get_cmdline_user_args():
				_thresholds(stage, skin, link)
		else:
			var span: Vector3 = link.to - link.from
			_check(absf(skin.length_m - Vector2(span.x, span.z).length()) < 0.001
					and is_equal_approx(skin.width_m, link.w), link.id + " 홍예 원형과 발판 치수 불일치")
			_look(skin, link.id)
			_lamps(stage, skin, link)
	else:
		_slab(skin, link.id)
	var mesh := _surface(skin)
	if mesh:
		_deck(piece, link, mesh)
		if link.id in HONGYE and "--fine" in OS.get_cmdline_user_args():
			_joints(skin, link.id, mesh)
		_landing(stage, piece, link, mesh)
		if link.id in SEATED and "--fine" in OS.get_cmdline_user_args():
			_kerbs(stage, piece, link, mesh)
		var paths: Array = GUREUM[link.id].under if link.id in GUREUM else HONGYE.get(link.id, [])
		for id: String in paths:
			_under(stage, link, mesh, id)
			await _pass(stage, link, mesh, id)
	await _walk(stage, link.from, link.to)
	await _walk(stage, link.to, link.from)


func _gureum(skin: Node3D, id: String) -> void:
	var span := skin.get_node_or_null(^"Span") as Node3D
	var expected: Dictionary = GUREUM[id]
	_check(span and span.scene_file_path == expected.glb, id + " 구름다리 원형 누락")
	_check(not skin.has_node(^"Seokdeung") and not skin.has_node(^"Masonry"), id + " 홍예 부재 잔존")
	_check(is_zero_approx(Span.drop(0.0, id)) and is_zero_approx(Span.drop(1.0, id))
			and is_equal_approx(Span.sag(id), expected.sag) and is_equal_approx(Span.drop(0.5, id), expected.sag),
			id + " 구름다리 양끝 높이 또는 중앙 처짐 변경")
	print("[hongye] ", id, " suspension sag_m=%.2f" % Span.sag(id))
	for part: String in ["Deck", "Posts", "Ropes", "Sill", "Piers"]:
		var draw := skin.get_node_or_null("Span/" + part) as MeshInstance3D
		if not draw or not draw.mesh or not draw.is_visible_in_tree():
			_check(false, "구름다리 " + part + " 누락")
			continue
		var coat := draw.get_surface_override_material(0) as ShaderMaterial
		_check(coat and _painted(coat, preload("res://jeongja/pavilion.gdshader"))
				and coat.shader.resource_path.contains("/dusk/turned/")
				and not coat.shader.code.contains("snowcap.gdshaderinc")
				and coat.get_shader_parameter("vale") is Texture2D
				and coat.get_shader_parameter("grain") is Texture2D, part + " 구름다리 목재·노을 채색")
		if part in ["Deck", "Sill"]:
			_check(coat and coat.get_shader_parameter("pigment") == 1, "구름다리 마루 안료 누락")
		if part == "Piers":
			_check(coat and coat.get_shader_parameter("pigment") == 3, "구름다리 초석 안료 누락")
		if part == "Posts":
			# 양안 고도차를 빼고 들목 보행면에서 기둥 꼭대기까지 잰다.
			var bounds := (skin.global_transform.affine_inverse() * draw.global_transform) * draw.get_aabb()
			_check(bounds.end.y <= 2.45, "구름다리 기둥 높이 %.3fm" % bounds.end.y)
	_one_body(skin, id, ["Span/Posts", "Span/Beams", "Span/Piers"])
	for part: String in ["Deck", "Sill", "Ropes", "Bindings"]:
		_check(skin.has_node("Span/" + part) and not skin.has_node("Span/%s/Meok" % part), id + " " + part + " 낱개에 먹선이 걸림")


# 한 채로 지은 것의 먹선은 모두 같은 몸을 잰다. 하나라도 따로 재면 부품끼리 겹친 안쪽에 선이 선다.
func _one_body(skin: Node3D, id: String, parts: Array) -> void:
	var first: ShaderMaterial
	for part: String in parts:
		var line := skin.get_node_or_null(part + "/Meok") as MeshInstance3D
		var ink := line.material_override as ShaderMaterial if line else null
		_check(ink and line.mesh and line.is_visible_in_tree(), id + " " + part + " 먹선 누락")
		if not ink:
			continue
		if not first:
			first = ink
		for key: String in ["whole", "plan", "girth", "fold"]:
			var value: Variant = ink.get_shader_parameter(key)
			_check(value != null and value == first.get_shader_parameter(key), "%s %s 먹선이 딴 몸을 잼 %s" % [id, part, key])


# 발로 밟는 면만 쏘면 흙이 마루를 덮은 자리가 통째로 빠진다.
# 두 들목 모두 문지방에서 첫 가로보까지, 좌우 끝을 포함해 실제 목재를 지면과 대조한다.
func _thresholds(stage: Node, skin: Node3D, link: Dictionary) -> void:
	var deck := skin.get_node_or_null(^"Span/Deck") as MeshInstance3D
	var sill := skin.get_node_or_null(^"Span/Sill") as MeshInstance3D
	var piers := skin.get_node_or_null(^"Span/Piers") as MeshInstance3D
	if not deck or not sill or not piers:
		_check(false, "구름다리 마루·문지방·초석 누락")
		return
	# 보행 폭 밖의 문지방 모서리가 첫 판재 옆으로 검은 쐐기처럼 드러나는지도 잰다.
	var axis: Vector3 = link.to - link.from
	var half_length := axis.slide(Vector3.UP).length() * 0.5
	var ends := []
	for draw: MeshInstance3D in [deck, sill]:
		var widths := [0.0, 0.0, 0.0, 0.0]
		for v in (skin.global_transform.affine_inverse() * draw.global_transform) * draw.mesh.get_faces():
			if absf(absf(v.x) - half_length) < 0.004:
				var corner := int(v.x > 0) * 2 + int(v.z > 0)
				widths[corner] = maxf(widths[corner], absf(v.z))
		ends.append(widths)
	var mismatch := 0.0
	for i in 4:
		_check(ends[0][i] >= link.w * 0.5 and ends[1][i] >= link.w * 0.5, "구름다리 끝 폭 부족")
		mismatch = maxf(mismatch, absf(ends[0][i] - ends[1][i]))
	_check(mismatch < 0.004, "문지방과 판재 폭 어긋남 %.3fm" % mismatch)
	print("[hongye] ", link.id, " corners=4 max_offset_mm=", snappedf(mismatch * 1000, 0.1))
	var surface := TriangleMesh.new()
	var faces := deck.global_transform * deck.mesh.get_faces()
	faces.append_array(sill.global_transform * sill.mesh.get_faces())
	if not surface.create_from_faces(faces):
		_check(false, "구름다리 목재 표면 오류")
		return
	var half: float = link.w * 0.5
	axis /= axis.slide(Vector3.UP).length()
	var side := axis.cross(Vector3.UP).normalized()
	var buried := 0
	var missing := 0
	var worst := INF
	var peak := 0.0
	for end: int in [-1, 1]:
		var origin: Vector3 = link.from if end < 0 else link.to
		for i in range(-24, 101):
			for j in range(-32, 33):
				var p := origin + side * half * (j / 32.0) - axis * (end * maxf(0, i) * 0.025)
				if i < 0:
					p += axis.slide(Vector3.UP) * (-end * i * 0.025) + Vector3.UP * (i * 0.025 * Solids.TOE_GRADE)
				var point := surface.intersect_segment(p + Vector3.UP * 0.25, p - Vector3.UP * 0.25)
				if point.is_empty():
					missing += 1
					continue
				peak = maxf(peak, absf(point.position.y - p.y))
				if i >= 0:
					var height: float = point.position.y - stage.ground.height(p.x, p.z)
					worst = minf(worst, height)
					buried += int(height <= 0.0)
	var rock := INF
	for vertex in (skin.global_transform.affine_inverse() * piers.global_transform) * piers.mesh.get_faces():
		if vertex.y >= 0.0:
			rock = minf(rock, absf(vertex.z) - half)
	print("[hongye] ", link.id, " thresholds buried=", buried, " missing=", missing, " min_clearance=", snappedf(worst, 0.001), " max_error=", snappedf(peak, 0.001), " post_margin=", snappedf(rock, 0.001))
	_check(buried == 0 and missing == 0 and peak <= TOLERANCE, "구름다리 진입부 뜸·묻힘·목재 누락")
	_check(rock > 0 and is_finite(rock), "구름다리 초석의 통행 폭 침범 또는 누락")


# 관문과 같은 원본을 실제 크기로 세워야 한다. F 관문의 석등을 다리 수량에 포함하지 않는다.
func _lamps(stage: Node, skin: Node3D, link: Dictionary) -> void:
	var lamps := skin.find_children("Stone", "MeshInstance3D", true, false)
	var ends := [0, 0]
	var sides := [0, 0]
	var edge := INF
	var start := Vector2(link.from.x, link.from.z)
	var finish := Vector2(link.to.x, link.to.z)
	for stone: MeshInstance3D in lamps:
		var lamp := stone.get_parent() as Node3D
		var at := lamp.global_position
		var spot := Vector2(at.x, at.z)
		var who: String = link.id + " " + str(at.snappedf(0.01))
		var end_index := int(spot.distance_to(start) > spot.distance_to(finish))
		ends[end_index] += 1
		_check(lamp.scene_file_path == "res://seokdeung/lantern.glb" and stone.is_visible_in_tree() and stone.find_children("Meok", "", true, false).size() == 1, who + " 석등 원본·먹선")
		_check(lamp.global_basis.y.is_equal_approx(Vector3.UP) and lamp.global_basis.is_conformal() and is_equal_approx(lamp.global_basis.determinant(), 1.0), who + " 석등 기울기·배율")
		_check(lamp.find_children("*", "CollisionObject3D", true, false).is_empty() and lamp.find_children("*", "Light3D", true, false).is_empty(), who + " 석등에 별도 광원·충돌 추가")
		var candles := lamp.get_node_or_null(^"Candles")
		_check(candles != null and candles.is_lit() and candles.get_node(^"Flame1").is_visible_in_tree()
				and candles.get_node(^"Spill").is_visible_in_tree(), who + " 다리 석등의 초기 점등 누락")
		var mat := stone.get_surface_override_material(0) as ShaderMaterial
		_check(mat and mat.get_shader_parameter("pigment") == 3 and mat.get_shader_parameter("vale") is Texture2D, who + " 석등 화강암·골안개")
		if mat:
			_season(mat, link.id, who + " 석등")
		_check(absf(at.y - stage.ground.height(at.x, at.z)) < 0.005, who + " 석등 중심 접지")
		var foot := stone.get_aabb()
		var lo := INF
		var hi := -INF
		for i in 16:
			var p := at + Vector3(foot.end.x, 0, 0).rotated(Vector3.UP, TAU * i / 16.0)
			var dy: float = stage.ground.height(p.x, p.z) - at.y
			lo = minf(lo, dy)
			hi = maxf(hi, dy)
		_check(lo >= foot.position.y and hi <= 0.25, who + " 기단 뜸·묻힘 %.3f~%.3f" % [lo, hi])
		# 가장 가까운 상판 모서리와 기단 외접원 사이의 평면 거리.
		var dir := start.direction_to(finish)
		var along := (spot - start).dot(dir)
		var side := (spot - start).dot(dir.orthogonal())
		_check(absf(side) > 0.01, who + " 석등이 다리 중심선에 있음")
		sides[end_index] += int(signf(side))
		var near: Vector2 = start + dir * clampf(along, 0, start.distance_to(finish)) + dir.orthogonal() * clampf(side, -link.w * 0.5, link.w * 0.5)
		edge = minf(edge, spot.distance_to(near) - foot.end.x)
	print("[hongye] ", link.id, " lamps=", ends, " deck_gap=%.2f" % edge)
	_check(edge > 0 and ends == [2, 2] and sides == [0, 0], link.id + " 양 끝 길 좌우에 석등 한 쌍씩 필요")


# 맵이 세운 통돌 다리. 계절의 붓과 먹선은 grove.gd가 입힌다.
func _slab(skin: Node3D, id: String) -> void:
	var draw := skin.get_child(0) as MeshInstance3D if skin.get_child_count() else null
	var paint := draw.material_override as ShaderMaterial if draw else null
	_check(skin.scene_file_path.is_empty() and draw and draw.has_node("Meok") and paint
			and _painted(paint, preload("res://art/shared/season/stone_link.gdshader")), id + " 기본 돌다리 채색 또는 먹선 변경")
	_check(paint and paint.get_shader_parameter("slab_joints") != false, id + " 기본 판석 줄눈 변경")
	print("[hongye] ", id, " slab")


func _check_collision(piece: Node3D, link: Dictionary) -> void:
	var body := piece.get_node_or_null(^"solid") as StaticBody3D
	var shapes := piece.find_children("*", "CollisionShape3D", true, false)
	# A의 어깨만 별도 충돌이다. K의 처진 상판은 원래 평평한 판정을 대체한다.
	var expected := 2 if link.id == "a_l1" else 1
	var bodies := piece.find_children("*", "CollisionObject3D", true, false)
	if not body or shapes.size() != expected or bodies.size() != expected or body.get_child_count() != 1:
		_check(false, link.id + " 판정 누락 또는 중복")
		return
	if expected == 2:
		var shoulder := piece.get_node_or_null(^"shoulder") as StaticBody3D
		_check(shoulder and shoulder.collision_layer == 1 and shoulder.collision_mask == 0
				and shoulder.get_child_count() == 1 and shoulder.get_child(0) is CollisionShape3D
				and not shoulder.get_child(0).disabled and shoulder.get_child(0).shape is ConcavePolygonShape3D,
				link.id + " 홍예 밑면 판정 누락")
	var holder := body.get_child(0) as CollisionShape3D
	if not holder:
		_check(false, link.id + " 원본 상판 모양 누락")
		return
	var shape := holder.shape as ConcavePolygonShape3D
	var faces := Span.faces(link) if link.id in GUREUM else Solids._bridge(link.from, link.to, link.w)
	_check(body.collision_layer == 1 and body.collision_mask == 0 and holder.get_parent() == body
			and not holder.disabled and holder.global_transform.is_equal_approx(Transform3D.IDENTITY)
			and shape and shape.get_faces() == faces, link.id + " 원본 충돌 변경")


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, 1)
	return root.world_3d.direct_space_state.intersect_ray(query)


# 새벽(A–C)과 장마(G–I)는 셰이더를 제 빛으로 돌린 사본으로 갈아 끼운다. 사본의 경로는 원본의 경로로 끝난다(season/turn.gd).
func _painted(coat: ShaderMaterial, source: Shader) -> bool:
	return coat.shader == source or coat.shader.resource_path.ends_with(source.resource_path.trim_prefix("res://"))


func _season(coat: ShaderMaterial, id: String, part: String, granite := true) -> void:
	var firstlight := id in ["a_l1", "b_l1"]
	var path := coat.shader.resource_path
	_check(path.contains("/firstlight/turned/") == firstlight and not path.contains("/dusk/turned/"),
			id + " " + part + " 시간대 오류")
	_check(coat.shader.code.contains("snowcap.gdshaderinc") == (granite and firstlight), id + " " + part + " 잔설 오류")


# 먹선을 그릴 실제 삼각면을 Ink._weld와 같은 5 mm 격자에서 양쪽 갓돌과 대조한다.
func _coping_ink(draw: MeshInstance3D, id: String, coping: Dictionary) -> void:
	var line := draw.get_node_or_null(^"Meok") as MeshInstance3D
	if not line or not line.mesh or not line.is_visible_in_tree():
		_check(false, id + " 갓돌 먹선 누락")
		return
	var coat := line.material_override as ShaderMaterial
	var scale: Variant = coat.get_shader_parameter("stroke_scale") if coat else null
	_check(coat and coat.shader == preload("res://art/shared/season/ink_land.gdshader")
			and coat.get_shader_parameter("boulder") == true and coat.get_shader_parameter("paper") is Texture2D
			and scale is float and scale >= 0.3 and scale <= 0.75
			and line.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, id + " 갓돌 먹선 재질·굵기·그림자 오류")
	var traced := {}
	# get_faces()는 삼각형을 재구성할 때 좌표를 다시 반올림한다. 그릴 때 쓰는 원본 인덱스를 따른다.
	for surface in line.mesh.get_surface_count():
		var arrays := line.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = line.transform * arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in indices:
			traced[Vector3i((points[index] * 200.0).round())] = true
	_check(not coping.is_empty() and traced == coping, id + " 갓돌 먹선 누락 또는 박석까지 먹선이 번짐")


# 박석과 양옆 갓돌 각각의 중심에서 윗면과 밑면 사이를 잰다.
func _paving(skin: Node3D, id: String) -> void:
	var draw := skin.get_node_or_null(^"Paving") as MeshInstance3D
	if not draw or not draw.is_visible_in_tree() or not draw.mesh:
		_check(false, id + " 박석과 갓돌 누락")
		return
	var paint := draw.get_surface_override_material(0) as ShaderMaterial
	_check(paint and _painted(paint, preload("res://hongye/paving.gdshader"))
			and paint.get_shader_parameter("bristle") is Texture2D
			and paint.get_shader_parameter("vale") is Texture2D,
			id + " 윗돌 붓결·계절 채색 오류")
	if paint:
		_season(paint, id, "Paving", false)
	var arch := skin.get_node_or_null(^"Masonry/Arch") as MeshInstance3D
	if not arch or draw.mesh.get_surface_count() != 2:
		_check(false, id + " 갓돌 화강암 측면 누락")
		return
	var granite := draw.get_surface_override_material(1) as ShaderMaterial
	_check(granite and granite == arch.get_surface_override_material(0), id + " 갓돌과 석축의 안료·빛 불일치")
	var arrays := draw.mesh.surface_get_arrays(0)
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ink: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if pts.is_empty() or ink.size() != pts.size():
		_check(false, id + " 돌별 농담 누락")
		return
	var top := {}
	var bottom := {}
	var coping := {}
	var arris := Vector2i.ZERO
	for i in pts.size():
		var p := pts[i]
		if ink[i].b == 1.0:
			coping[Vector3i((p * 200.0).round())] = true
		if ink[i].a > 0.5:
			_check(ink[i].b == 1.0, id + " 박석에 갓돌 먹선 표식이 섞임")
			if absf(p.z) > skin.width_m * 0.5 + 0.17:
				arris[int(p.z > 0.0)] += 1
		var at := Vector2(p.x, p.z)
		if ink[i].g == 0.0:
			top[at] = p.y
		elif ink[i].g == 1.0:
			bottom[at] = p.y
	_check(mini(arris.x, arris.y) > 0, id + " 갓돌 바깥 모서리 표식 누락")
	var sides := draw.mesh.surface_get_arrays(1)
	var walls: PackedVector3Array = sides[Mesh.ARRAY_VERTEX]
	var grain: PackedVector2Array = sides[Mesh.ARRAY_TEX_UV]
	_check(grain.size() == walls.size() and not walls.is_empty(), id + " 갓돌 측면 돌결 누락")
	for i in mini(grain.size(), walls.size()):
		var p := walls[i]
		var uv := Vector2(p.x + 0.50 * p.z, p.y + 0.91 * p.z) / Vector2(3.4, 4.5)
		_check(grain[i].is_equal_approx(uv) and coping.has(Vector3i((p * 200.0).round())), id + " 갓돌 측면 위치·돌결 오류")
	_coping_ink(draw, id, coping)
	var flags := 0
	var approach := Vector2i.ZERO
	var rows := Vector2i.ZERO
	var low := INF
	var high := 0.0
	for at: Vector2 in top:
		var depth: float = top[at] - bottom.get(at, top[at])
		if absf(at.x) > skin.length_m * 0.5:
			approach[int(at.x > 0.0)] += 1
			_check(depth >= 0.18 and depth <= 0.28, "%s 들목 두께 %.3fm" % [id, depth])
		elif absf(at.y) < skin.width_m * 0.5 - 0.15:
			flags += 1
			_check(depth >= 0.16 and depth <= 0.26, "%s 박석 두께 %.3fm" % [id, depth])
		else:
			rows[int(at.y > 0.0)] += 1
			var core := Vector3(at.x, top[at], at.y)
			_check(coping.has(Vector3i((core * 200.0).round())), "%s 갓돌 표식 누락 %s" % [id, at])
			low = minf(low, depth)
			high = maxf(high, depth)
	_check(mini(approach.x, approach.y) >= 3, id + " 들목 박석 누락")
	_check(flags > skin.length_m * 2 and mini(rows.x, rows.y) >= skin.length_m * 0.8, id + " 윗돌 장수 부족")
	_check(low >= 0.32 and high <= 0.44, id + " 갓돌 두께 범위 이탈")
	print("[hongye] ", id, " flags=", flags, " approach=", approach, " coping=", rows, " thickness_m=", snappedf(low, 0.001), "..", snappedf(high, 0.001))


func _look(skin: Node3D, id: String) -> void:
	var masonry := skin.get_node_or_null(^"Masonry") as Node3D
	_check(masonry and masonry.scene_file_path == "res://hongye/%s.glb" % id.left(1), id + " 홍예 원형 누락")
	_paving(skin, id)
	_check(skin.has_node(^"Toes") == (id in SEATED), id + " 자락 돌이 빠졌거나 남의 모형에 붙음")
	_one_body(skin, id, ["Masonry/Deck", "Masonry/Arch", "Paving"] + (["Toes/Stones"] if id in SEATED else []))
	for part: String in ["Masonry/Deck", "Masonry/Arch"] + (["Toes/Stones"] if id in SEATED else []):
		var draw := skin.get_node_or_null(part) as MeshInstance3D
		if not draw:
			_check(false, part + " 외형 누락")
			continue
		var shader := draw.get_surface_override_material(0) as ShaderMaterial
		var ink := draw.get_node_or_null(^"Meok") as MeshInstance3D
		_check(ink and ink.is_visible_in_tree() and ink.mesh and ink.material_override, part + " 먹선 누락")
		if ink and ink.material_override:
			_check(ink.material_override.get_shader_parameter("stroke_scale") == null, part + " 먹선까지 갓돌의 가는 붓을 씀")
		if not shader:
			_check(false, part + " 채색 누락")
			continue
		_check(shader.get_shader_parameter("vale") is Texture2D, part + " 골짜기 계절 정보 누락")
		_season(shader, id, part, part != "Masonry/Deck")
		if part == "Masonry/Deck":
			_check(_painted(shader, preload("res://art/shared/season/stone_link.gdshader")), "판석 재질 누락")
			_check(shader.get_shader_parameter("slab_joints") == false, "홍예교 상판 줄눈이 켜짐")
		else:
			_check(_painted(shader, preload("res://jeongja/pavilion.gdshader"))
					and shader.get_shader_parameter("pigment") == 3, "홍예 화강암 채색 누락")


# 외형의 실제 삼각면만 모은다. 검사 때문에 월드에 새 충돌을 만들지 않는다.
func _surface(skin: Node3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for node: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
		# 기본 판석은 Surface.shell이 복제한 본체만 잰다. 먹선은 보행면이 아니다.
		var slab: bool = skin.scene_file_path.is_empty() and node.get_meta(&"body", &"") == &"solid"
		if (slab or node.name in [&"Deck", &"Arch", &"Stones", &"Sill", &"Paving"]) and node.is_visible_in_tree() and node.mesh:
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
		var u := lerpf(inset, 1.0 - inset, i / 40.0)
		var center: Vector3 = link.from + span * u
		if link.id in GUREUM:
			center.y -= Span.drop(u, link.id)
		for point: Vector3 in [center - edge, center - side, center, center + side, center + edge]:
			var high := point + Vector3.UP * CLEAR
			var low := point + Vector3.DOWN
			var art := mesh.intersect_segment(high, low)
			var floor_hit := _ray(high, low)
			if art.is_empty() or floor_hit.is_empty():
				_check(false, "%s 상판 누락 %s" % [link.id, point])
				return
			peak = maxf(peak, absf(art.position.y - point.y))
			if link.id in GUREUM and i == 20:
				var sag: float = (link.from.y + link.to.y) * 0.5 - floor_hit.position.y
				_check(absf(sag - GUREUM[link.id].sag) < 0.01, link.id + " 구름다리 중앙 판정 처짐 %.3fm" % sag)
			if i in range(10, 31) and floor_hit.collider != piece.get_node(^"solid"):
				_check(false, "%s 상판 위 장애물 %s" % [link.id, point])
				return
	_check(peak <= TOLERANCE, "%s 상판 오차 %.3fm" % [link.id, peak])
	print("[hongye] ", link.id, " deck samples=205 max_error=", snappedf(peak, 0.001))


# 205점이 지나치기 쉬운 박석 모서리 사이의 깊은 홈도 찾는다. 갓돌 끝까지 발판 안을 2 cm 간격으로 잰다.
func _joints(skin: Node3D, id: String, mesh: TriangleMesh) -> void:
	var along := floori(skin.length_m * 25)
	var across := floori(skin.width_m * 25)
	var peak := 0.0
	var worst := Vector3.ZERO
	var seen := 0
	for x in range(1 - along, along):
		for z in range(1 - across, across):
			var p := skin.global_transform * Vector3(x * 0.02, 0.0, z * 0.02)
			var art := mesh.intersect_segment(p + Vector3.UP, p + Vector3.DOWN)
			if art.is_empty():
				_check(false, "%s 박석 틈의 밑돌 누락 %s" % [id, p])
				return
			var off := absf(art.position.y - p.y)
			if off > peak:
				peak = off
				worst = p
			seen += 1
	_check(peak <= TOLERANCE, "%s 박석과 판정 오차 %.3fm %s" % [id, peak, worst])
	print("[hongye] ", id, " paving samples=", seen, " step=0.02 max_error=", snappedf(peak, 0.001), " at ", worst)


# 지도는 다리 양 끝에 밟고 오르는 자락을 둔다. 땅 위로 드러나 발이 서는 자락마다 같은 높이에 돌이 있어야 발이 뜨지 않는다.
func _landing(stage: Node, piece: Node3D, link: Dictionary, mesh: TriangleMesh) -> void:
	var body := piece.get_node(^"solid")
	var steep: float = cos(stage.player.floor_max_angle)
	var box := AABB(link.from, Vector3.ZERO).expand(link.to).grow(5.0)
	if link.id in GUREUM:
		box.position.y -= Span.sag(link.id)
		box.size.y += Span.sag(link.id)
	var scale := 20.0 if "--fine" in OS.get_cmdline_user_args() else 5.0
	var holes := 0
	var excess := 0
	var seen := 0
	var peak := 0.0
	var worst := Vector3.ZERO
	for x in range(ceili(box.position.x * scale), floori(box.end.x * scale)):
		for z in range(ceili(box.position.z * scale), floori(box.end.z * scale)):
			var high := Vector3(x / scale, box.end.y, z / scale)
			var foot := _ray(high, high + Vector3.DOWN * box.size.y)
			if foot.is_empty() or foot.collider != body or foot.normal.y < steep:
				continue
			if foot.position.y < stage.ground.height(high.x, high.z) + TOLERANCE:
				continue
			var art := mesh.intersect_segment(foot.position + Vector3.UP * 0.5, foot.position + Vector3.DOWN * 0.5)
			seen += 1
			if art.is_empty():
				holes += 1
				continue
			var off: float = absf(art.position.y - foot.position.y)
			if off > TOLERANCE * 1.5:
				excess += 1
			if off > peak:
				peak = off
				worst = foot.position
	print("[hongye] ", link.id, " landing samples=", seen, " step=", 1.0 / scale, " holes=", holes, " excess=", excess, " max_error=", snappedf(peak, 0.001), " at ", worst)
	_check(seen > 0 and holes == 0, "%s 자락 표본 %d곳 중 외형 누락 %d곳" % [link.id, seen, holes])
	_check(peak <= TOLERANCE * 1.5, "%s 자락과 그림의 차이 %.3fm %s" % [link.id, peak, worst])


# 5cm 격자 사이에 남을 수 있는 가는 턱을 찾는다. 각 접속부를 따라 양쪽 가장자리의 26cm 폭을 잰다.
# 땅에 거의 덮인 발판도 실제로 밟을 수 있으면 포함한다.
func _kerbs(stage: Node, piece: Node3D, link: Dictionary, mesh: TriangleMesh) -> void:
	var body := piece.get_node(^"solid")
	var steep: float = cos(stage.player.floor_max_angle)
	var span: Vector3 = link.to - link.from
	var side := span.cross(Vector3.UP).normalized()
	var along := span / Vector2(span.x, span.z).length()
	var peak := 0.0
	var seen := 0
	var holes := 0
	var excess := 0
	var worst := Vector3.ZERO
	for end: Vector3 in [link.from, link.to]:
		for i in range(-240, 241):
			var axis := end + along * (i * 0.01)
			for signum: float in [-1.0, 1.0]:
				for j in 27:
					var probe: Vector3 = axis + side * signum * (link.w * 0.5 + j * 0.01)
					var hit := _ray(probe + Vector3.UP, probe + Vector3.DOWN * 2.0)
					if hit.is_empty() or hit.collider != body or hit.normal.y < steep:
						continue
					var foot: Vector3 = hit.position
					if foot.y <= stage.ground.height(foot.x, foot.z):
						continue
					seen += 1
					var art := mesh.intersect_segment(foot + Vector3.UP * 0.5, foot + Vector3.DOWN * 0.5)
					if art.is_empty():
						holes += 1
						continue
					var off := absf(art.position.y - foot.y)
					if off > TOLERANCE * 1.5:
						excess += 1
					if off > peak:
						peak = off
						worst = foot
	print("[hongye] ", link.id, " kerb samples=", seen, " step=0.01 holes=", holes, " excess=", excess, " max_error=", snappedf(peak, 0.001), " at ", worst)
	_check(seen > 0 and holes == 0 and excess == 0, link.id + " 갓돌 가장자리의 뜸·묻힘")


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
			var across := along.orthogonal()
			var run := 1
			var left := 1
			var right := 1
			var step := float(REACH.get(link.id, 1.0))
			var stride := 1.0
			if id == "k_fw":
				# 밑길 왼쪽 8 m, 오른쪽 7 m 전폭. 두 길이 비스듬해 폭 방향으로만 가면 상판 밖에 닿는다.
				# 다리 축을 따라 폭을 투영하고, 각 줄에서 상판 양옆 5 cm 안쪽까지 약 10 cm 간격으로 잰다.
				var axis := a.direction_to(b)
				var scale := axis.dot(across)
				across = axis / scale
				step = 0.1
				for end in [pts[i - 1], pts[i]]:
					_check(end[3] == 8 and end[4] == 7, "K 서쪽 밑길 폭 변경")
				left = roundi(8.0 / step)
				right = roundi(7.0 / step)
				var half := (float(link.w) * 0.5 - 0.05) / absf(scale)
				run = ceili(half / step)
				stride = half / run
			var gap := INF
			for dx in range(-run, run + 1):
				for dz in range(-right, left + 1):
					var pos: Vector2 = cross_at + along * (dx * stride) + across * (dz * step)
					var foot := Vector3(pos.x, stage.ground.height(pos.x, pos.y), pos.y)
					var high := Vector3(foot.x, maxf(link.from.y, link.to.y) + 1.0, foot.z)
					var hit := mesh.intersect_segment(foot, high)
					if hit.is_empty() or not _ray(foot + Vector3.UP * 0.15, foot + Vector3.UP * CLEAR).is_empty():
						_check(false, "%s 하부 교차면 누락 또는 장애물 %s" % [id, foot])
						return
					# 깊은 두 갈래에서도 머리 위에 실제 상판 판정이 있는지 확인한다.
					if link.id in GUREUM:
						var solid := _ray(foot + Vector3.UP * 0.15, high)
						if solid.is_empty() or solid.collider != stage.piece(link.id).get_node(^"solid"):
							_check(false, "%s 다리 밑 판정 누락 또는 장애물 %s" % [id, foot])
							return
						gap = minf(gap, solid.position.y - foot.y)
					gap = minf(gap, hit.position.y - foot.y)
			_check(gap >= CLEAR, "%s 하부 공간 부족 %.2fm" % [id, gap])
			print("[hongye] ", id, " min_clearance=", snappedf(gap, 0.01), " width_m=", (left + right) * step, " samples=", (left + right + 1) * (run * 2 + 1))
			return
	_check(false, id + " 다리와 경로 교점 누락")


# 다리 밑을 이동 입력으로 양쪽에서 지난다. 걷는 틱마다 발에서 머리 위 돌까지 재고, 몸이 돌 그림에 묻히는지 본다.
func _pass(stage: Node, link: Dictionary, mesh: TriangleMesh, id: String) -> void:
	var row: Dictionary = stage.data.floors.filter(func(r: Dictionary) -> bool: return r.id == id)[0]
	var mid: Vector3 = (link.from + link.to) * 0.5
	var way := PackedVector2Array()
	for p: PackedFloat32Array in stage.ground.trace(row.pts, 0.5):
		if Vector2(p[0] - mid.x, p[2] - mid.z).length() < 9.0:
			way.append(Vector2(p[0], p[2]))
	var player: CharacterBody3D = stage.player
	if way.size() < 2:
		_check(false, id + " 다리 밑 보행 구간 누락")
		return
	for turn in 2:
		var start := Vector3(way[0].x, stage.ground.height(way[0].x, way[0].y), way[0].y)
		var ahead := way[1] - way[0]
		player.place(Transform3D(Basis.looking_at(Vector3(ahead.x, 0.0, ahead.y)), start))
		for _i in 8:
			await physics_frame
		var gap := INF
		var brushed := 0
		var airborne := 0
		var next := 1
		for _i in way.size() * 20:
			var here := Vector2(player.global_position.x, player.global_position.z)
			while next < way.size() and here.distance_to(way[next]) < 0.4:
				next += 1
			if next == way.size():
				break
			_steer(player, here.direction_to(way[next]))
			await physics_frame
			airborne += int(not player.is_on_floor())
			brushed += int(player.is_on_wall())
			var foot: Vector3 = player.global_position
			var hit := mesh.intersect_segment(foot, Vector3(foot.x, maxf(link.from.y, link.to.y) + 1.0, foot.z))
			if not hit.is_empty():
				gap = minf(gap, hit.position.y - foot.y)
		_steer(player, Vector2.ZERO)
		_check(next == way.size() and airborne == 0 and brushed == 0, "%s 다리 밑 보행 실패 %s 뜬 틱 %d 쓸린 틱 %d" % [id, player.global_position, airborne, brushed])
		_check(gap >= CLEAR and gap < INF, "%s 걸은 줄의 머리 위 %.2fm" % [id, gap])
		print("[hongye] ", id, " pass steps=", way.size(), " headroom=", snappedf(gap, 0.01), " airborne=", airborne, " brushed=", brushed)
		way.reverse()


func _steer(player: CharacterBody3D, push: Vector2) -> void:
	var yaw: float = player.camera.yaw
	var ahead := push.dot(Vector2(-sin(yaw), -cos(yaw)))
	var side := push.dot(Vector2(cos(yaw), -sin(yaw)))
	for row: Array in [["move_forward", ahead], ["move_back", -ahead], ["move_right", side], ["move_left", -side]]:
		if row[1] > 0.0:
			Input.action_press(row[0], minf(row[1], 1.0))
		else:
			Input.action_release(row[0])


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
