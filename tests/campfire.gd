extends "res://tests/fire_sources.gd"
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/campfire.gd [-- abcdefghijklmno]
## 모닥불과 계절 지물은 적 후보의 일부에만 놓는다. 다른 지물, 사람 자리, 물가와의 간격도 확인한다.

const Water = preload("res://src/geo/water.gd")
const SITES := {"a": [1, 3], "b": [1], "c": [1], "d": [3], "e": [2], "f": [2],
	"g": [2], "h": [3], "i": [3], "j": [3], "k": [], "l": [], "m": [4], "n": [5], "o": [5]}


func _default_maps() -> String:
	return "abcdefghijklmno"


func _exercise(key: String, dawn: Node) -> void:
	var water := Water.of(current_scene)
	var sites: Array = SITES[key]
	var camps := {}
	var index := 0
	for child: Node in current_scene.get_node(^"Pieces/ground/Skin").get_children():
		if child is Camp and index < sites.size():
			var id := "%s_a%d" % [key, sites[index]]
			camps[id] = child.global_position
			_inspect(child, id)
			_place(child, id, water)
			index += 1
	_check(index == sites.size(), key + " 마당 모닥불 배치 누락")
	var heaps := 0
	for row: Dictionary in current_scene.data.props:
		if row.kind in ["leaf", "snow"]:
			heaps += 1
			_heap_skin(row)
			_heap(row, camps, water)
	_check(heaps == (current_scene.data.arenas.size() if key in "jklmno" else 0), key + " 마당별 더미 수")
	await super._exercise(key, dawn)
	print("[piles] ", key, " heaps=", heaps, " failures=", failures)
	print("[campfire] ", key, " fires=", index, " failures=", failures)


func _enemies(id: String) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for row: Dictionary in current_scene.data.props:
		if row.kind == "dummy" and row.arena == id:
			spots.append(row.pos)
	return spots


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, current_scene.ground.height(p.x, p.z), p.z)


func _stand(p: Vector3, tag: String, water: RefCounted) -> void:
	_check(current_scene.has_floor(p), tag + " 지면 없음")
	_check(not water.at(p.x, p.z).get("wet", false), tag + " 물과 겹침")
	var up: Vector3 = current_scene.ground.normal(p.x, p.z)
	_check(up.dot(Vector3.UP) > cos(deg_to_rad(12.0)), tag + " 지면 경사 초과")


func _place(camp: Camp, id: String, water: RefCounted) -> void:
	var p := camp.global_position
	var gap := INF
	var nearest := Vector3.ZERO
	for target: Vector3 in _enemies(id):
		var distance := _flat(p - target).length()
		if distance < gap:
			gap = distance
			nearest = target
	_check(gap >= 2.5 and gap <= 5.0, "%s 적 후보와 거리 %.2f m" % [id, gap])
	for arena: Dictionary in current_scene.data.arenas:
		if arena.id == id:
			_check(_flat(p - arena.center).length() + 1.3 < arena.clear, id + " 마당 밖 모닥불")
	for row: Dictionary in current_scene.data.props:
		if row.kind in ["kickrock", "splash", "leaf", "snow"]:
			_check(_flat(p - row.pos).length() > 2.5, id + " 계절 지물과 겹침")
	_stand(p, id, water)
	for i in 8:
		var edge := p + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * 1.25
		_check(not water.at(edge.x, edge.z).get("wet", false), id + " 재가 물과 겹침")
	var front := (p - nearest) * Vector3(1, 0, 1)
	_stand(_ground(p + 1.65 * front.normalized()), id + " 사람 자리", water)


# 그림은 기존 마당 지물의 자식이다. 지물의 지면 위치와 충돌 상태는 그림을 입혀도 바뀌지 않는다.
func _heap_skin(row: Dictionary) -> void:
	var tag: String = row.id
	var prop := current_scene.get_node_or_null("Props/" + tag) as Area3D
	if not prop:
		_check(false, tag + " 마당 지물 누락")
		return
	var skin := prop.get_node_or_null(^"Skin") as Node3D
	if not skin:
		_check(false, tag + " 더미 외형 누락")
		return
	_check(current_scene.is_swapped("art", "MissingPile", row.kind), tag + " 더미 필수 외형 지정 누락")
	_check(skin.scene_file_path == "res://art/%s/%s.tscn" % [current_scene.data.map, tag], tag + " 외형 경로")
	var at: Vector3 = current_scene.on_floor(tag, current_scene.where(row))
	_check(prop.global_position.is_equal_approx(at) and skin.position.is_zero_approx()
			and skin.global_position.is_equal_approx(at), tag + " 더미 중심 위치")
	var expected := Vector3.ONE * (.92 if row.kind == "snow" else 1.08)
	_check(skin.global_basis.get_scale().is_equal_approx(expected), tag + " 더미 배율 불일치")
	_check(prop.collision_layer == 0 and prop.collision_mask == 0 and prop.get_shape_owners().is_empty()
			and prop.state() == "on" and prop.prompt().is_empty(), tag + " 비상호작용 지물")
	_check(prop.find_children("*", "CollisionObject3D", true, false).is_empty(), tag + " 더미에 충돌 생성")
	for part: String in ["Mound", "Wash", "Leaves"]:
		var node := skin.get_node_or_null(part) as MeshInstance3D
		if part == "Leaves" and row.kind == "snow":
			_check(not skin.has_node(part), tag + " 눈더미에 낙엽 표시")
			continue
		var label := tag + "/" + part
		if not node or not node.mesh or not node.mesh.get_surface_count():
			_check(false, label + " 메시 누락")
			continue
		var paint := node.material_override as ShaderMaterial
		_check(node.is_visible_in_tree() and paint and paint.shader, label + " 외형·채색 누락")
		if part == "Wash":
			_wash_contact(node, tag, .012)
			continue
		var contact := INF
		var peak := -INF
		for v: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p := node.to_global(v)
			var lift := p.y - float(current_scene.ground.height(p.x, p.z))
			contact = minf(contact, lift)
			peak = maxf(peak, lift)
		if part == "Leaves":
			_leaf_span(node.mesh, tag)
			_check(peak >= .54 and peak <= .60, "%s 겉잎 높이 %.3f m" % [tag, peak])
			continue
		if row.kind == "snow":
			var ink := node.get_node_or_null(^"Meok") as MeshInstance3D
			_check(ink and ink.mesh and ink.is_visible_in_tree() and ink.material_override is ShaderMaterial,
					tag + " 눈더미 먹선 누락")
			_snow_profile(node.mesh, tag)
			_check(peak >= .64 and peak <= .69, "%s 눈마루 높이 %.3f m" % [tag, peak])
		_check(contact >= -.12 and contact <= 0., "%s 밑면과 지면 차이 %.3f m" % [tag, contact])
		# 덧얹는 잎과 지면의 바림은 더미 본체 크기에 포함하지 않는다.
		var size := (node.global_transform * node.mesh.get_aabb()).size
		var width := maxf(size.x, size.z)
		_check(node.mesh is ArrayMesh and width >= 1.0 and width <= 1.95 and size.y >= 0.4 and size.y <= 0.99,
				"%s 본체 크기 %s" % [label, size])


# 주봉의 단면은 어느 방향에서 봐도 같은 반경이고 꼭대기는 밑동 중앙에 선다.
# 밑단은 지면에 맞추므로 어깨부터 높이를 비교한다. 주변 다섯 눈덩이는 따로 센다.
func _snow_profile(mesh: ArrayMesh, tag: String) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if marks.size() != positions.size():
		_check(false, tag + " 눈 단면 정보 누락")
		return
	var rings := {}
	var clumps := {}
	for i in marks.size():
		var h := marks[i].x
		var point := positions[i]
		var at := Vector2(point.x, point.z)
		if marks[i].y < .4:
			if h > .999:
				clumps[at] = true
			continue
		var section := Vector2(at.length(), point.y)
		if not rings.has(h):
			rings[h] = section
		var first: Vector2 = rings[h]
		if absf(first.x - section.x) > .001 or (h >= .4 and absf(first.y - section.y) > .001):
			_check(false, tag + " 눈마루 단면이 중심축에서 벗어남")
			return
	_check(rings.has(1.) and rings[1.].x < .001, tag + " 눈 꼭대기가 중앙에 없음")
	_check(clumps.size() == 5, tag + " 주변 눈덩이 수")


# 낱장의 원형은 더미 배율을 적용하기 전 잎맥의 시작점(UV2.x=0)부터 수평 반경으로 잰다.
func _leaf_span(mesh: ArrayMesh, tag: String) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	if marks.size() != positions.size():
		_check(false, tag + " 잎 가장자리 정보 누락")
		return
	var root_xz := Vector2.ZERO
	var reach := 0.
	var leaves := 0
	for i in marks.size():
		var at := Vector2(positions[i].x, positions[i].z)
		if marks[i].x == 0.:
			leaves += 1
			root_xz = at
		reach = maxf(reach, root_xz.distance_to(at))
	_check(leaves == 99, "%s 속잎 위 95장과 주변 4장 중 실제 %d장" % [tag, leaves])
	_check(reach >= .13 and reach <= .21, "%s 큰 잎 반경 %.3f m" % [tag, reach])


# 낙엽·눈더미 너머 두 자리 사이의 각을 기준으로 사람 자리를 잡는다. 반대쪽의 세 번째 후보는 제외한다.
func _heap(row: Dictionary, camps: Dictionary, water: RefCounted) -> void:
	var targets := _enemies(row.arena)
	if targets.size() < 2:
		_check(false, row.id + " 적 후보 부족")
		return
	var at := _ground(row.pos)
	var aim := ((targets[0] + targets[1]) * 0.5 - at) * Vector3(1, 0, 1)
	var forward := aim.normalized()
	var foot := _ground(at - forward * 1.65)
	_stand(at, row.id, water)
	_stand(foot, row.id + " 사람 자리", water)
	for i in 2:
		var ray := targets[i] - at
		_check(ray.dot(forward) >= 3.5 and absf(ray.dot(forward.cross(Vector3.UP))) < 0.8, row.id + " 너머 적 후보 위치")
	if camps.has(row.arena):
		_check(_flat(foot - camps[row.arena]).length() > 2.5, row.id + " 사람이 설 자리와 모닥불 겹침")


func _inspect(prop: Camp, tag: String) -> void:
	_check(prop.find_children("*", "CollisionObject3D", true, false).is_empty(), tag + " 환경 지물에 충돌 생성")
	var logs := prop.get_node_or_null(^"Stack/Logs") as MeshInstance3D
	var fire := prop.get_node_or_null(^"Stack/Fire") as Node3D
	if not logs or not logs.mesh or not fire:
		_check(false, tag + " 장작·불꽃 누락")
		return
	_check(fire.find_children("*", "OmniLight3D", true, false).size() == 1, tag + " 광원 수 오류")
	var size := Vector3.ONE * 1.05
	for part: Node3D in [logs, fire.get_node("Flame"), fire.get_node("Cinders")]:
		_check(part.global_basis.get_scale().is_equal_approx(size), tag + "/" + part.name + " 배율 불일치")
	var p := prop.global_position
	var normal: Vector3 = current_scene.ground.normal(p.x, p.z)
	_check(logs.global_basis.y.normalized().dot(normal) > cos(deg_to_rad(15.0)), tag + " 장작 경사 불일치")
	# 갈라진 장작의 단면은 고르지 않다. 지형과 가장 가까운 바닥의 높이만 비교한다.
	var gap := INF
	for i in logs.mesh.get_surface_count():
		for v: Vector3 in logs.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var at := logs.to_global(v)
			gap = minf(gap, at.y - current_scene.ground.height(at.x, at.z))
	_check(gap > -0.12 and gap < 0.06, "%s 장작 밑면과 지면 차이 %.3f m" % [tag, gap])
	_end_grain(logs.mesh)
	var ink := logs.get_node_or_null(^"Meok") as MeshInstance3D
	_check(ink != null and ink.mesh != null and ink.is_visible_in_tree() and ink.material_override != null,
			tag + " 장작 먹선 누락")
	var ash := prop.get_node_or_null(^"Stack/Ash") as MeshInstance3D
	if ash == null or ash.mesh == null:
		_check(false, tag + " 재와 바닥 번짐 누락")
		return
	# 바림이 다 풀리는 1.25 m 바깥까지, 비탈에 파묻히거나 떠 있는 꼭짓점이 없는지 본다.
	var bounds := ash.mesh.get_aabb()
	_check(maxf(bounds.position.x, bounds.position.z) <= -1.25 and minf(bounds.end.x, bounds.end.z) >= 1.25,
			tag + " 바닥 번짐이 중간에 잘림")
	_check(ash.global_basis.get_scale().is_equal_approx(Vector3.ONE), tag + " 재 크기 변경")
	_wash_contact(ash, tag, .012)


func _wash_contact(patch: MeshInstance3D, tag: String, expected: float) -> void:
	for v: Vector3 in patch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := patch.to_global(v)
		var lift := at.y - float(current_scene.ground.height(at.x, at.z))
		if absf(lift - expected) > .0002:
			_check(false, "%s 바닥 번짐의 지면 이격 %.3f m" % [tag, lift])
			break


# 한 면만 그리는 재질이라 단면의 감김 방향이 뒤집히면 장작이 속 빈 통처럼 보인다.
func _end_grain(mesh: ArrayMesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var labels: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var ends := {}
	for i in labels.size():
		if labels[i].y < .5:
			continue
		var axis := Vector3.RIGHT if absf(pos[i].x) > absf(pos[i].z) else Vector3.BACK
		var sign_ := signf(pos[i].dot(axis))
		ends[Vector2(labels[i].x, sign_)] = true
		if normals[i].dot(axis) * sign_ < .8:
			_check(false, "장작 절단면이 안쪽을 향함")
			return
	_check(ends.size() == 12, "세 단 여섯 토막의 앞뒤 단면 누락")
