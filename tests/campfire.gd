extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/campfire.gd
## 한 맵에 놓인 불을 서로 다른 방향으로 동시에 찬다. 8초 동안 실제 물리 틱과 불씨의 트윈을 모두 흘려보낸다.

const COUNTS := {"a": 3, "b": 2, "c": 3}
const SKIN := "res://art/shared/campfire/campfire.gd"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[campfire] " + issue)


func _run() -> void:
	for key: String in COUNTS:
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			push_error("[campfire] 맵 열기 실패 " + key)
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		var dawn := current_scene.get_node_or_null(^"Pieces/ground/Skin/FirstLight")
		if not dawn:
			_check(false, key + " FirstLight 누락")
			continue
		# 첫 _process에서 계절 채색이 끝난 뒤에만 광원을 모은다.
		for i in 600:
			await process_frame
			if not dawn._lamps.is_empty():
				break
		var fires: Array = current_scene.props_of("fire")
		_check(fires.size() == COUNTS[key], key + " 모닥불 수 불일치")
		var before := failures
		for prop: Node3D in fires:
			_inspect(prop)
		if failures == before and not fires.is_empty():
			await _manual(fires, dawn)
			await _kick(fires, dawn)
		print("[campfire] ", key, " fires=", fires.size(), " failures=", failures)
	quit(0 if failures == 0 else 1)


func _inspect(prop: Node3D) -> void:
	var skin := prop.get_node(^"Skin")
	var logs := skin.get_node_or_null(^"Stack/Logs") as MeshInstance3D
	var fire := skin.get_node_or_null(^"Stack/Fire") as Node3D
	var sparks := skin.get_node_or_null(^"Sparks") as Node3D
	if not logs or not logs.mesh or not fire or not sparks:
		_check(false, prop.id + " 장작·불꽃·불씨 누락")
		return
	var script := skin.get_script() as Script
	_check(script != null and script.resource_path == SKIN, prop.id + " 공통 외형 미적용")
	_check(fire.find_children("*", "OmniLight3D", true, false).size() == 1, prop.id + " 광원 수 오류")
	_check(not fire.find_children("*", "MeshInstance3D", true, false).is_empty(), prop.id + " 불꽃 메시 누락")
	_check(not sparks.is_visible_in_tree() and sparks.get_child_count() > 0, prop.id + " 불씨 초기 상태 오류")
	var p := prop.global_position
	var normal: Vector3 = current_scene.ground.normal(p.x, p.z)
	_check(logs.global_basis.y.normalized().dot(normal) > cos(deg_to_rad(15.0)), prop.id + " 장작 경사 불일치")
	# 갈라진 장작의 단면은 고르지 않다. 지형과 가장 가까운 바닥의 높이만 비교한다.
	var gap := INF
	for i in logs.mesh.get_surface_count():
		for v: Vector3 in logs.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var at := logs.to_global(v)
			gap = minf(gap, at.y - current_scene.ground.height(at.x, at.z))
	_check(gap > -0.12 and gap < 0.06, "%s 장작 밑면과 지면 차이 %.3f m" % [prop.id, gap])
	_end_grain(logs.mesh)
	var ink := logs.get_node_or_null(^"Meok") as MeshInstance3D
	_check(ink != null and ink.mesh != null and ink.is_visible_in_tree() and ink.material_override != null,
			prop.id + " 장작 먹선 누락")
	var ash := skin.get_node_or_null(^"Stack/Ash") as MeshInstance3D
	if ash == null or ash.mesh == null:
		_check(false, prop.id + " 재와 바닥 번짐 누락")
		return
	# 바림이 다 풀리는 1.25 m 바깥까지, 비탈에 파묻히거나 떠 있는 꼭짓점이 없는지 본다.
	var bounds := ash.mesh.get_aabb()
	_check(maxf(bounds.position.x, bounds.position.z) <= -1.25 and minf(bounds.end.x, bounds.end.z) >= 1.25,
			prop.id + " 바닥 번짐이 중간에 잘림")
	for v: Vector3 in ash.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := ash.to_global(v)
		var lift := at.y - float(current_scene.ground.height(at.x, at.z))
		if lift <= 0.0 or lift > .02:
			_check(false, "%s 바닥 번짐의 지면 이격 %.3f m" % [prop.id, lift])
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


func _light(fires: Array, dawn: Node, lit: bool) -> void:
	var slots: PackedVector4Array = dawn._burning()
	_check(slots == dawn._fires, current_scene.data.map + " 지면에 전달한 광원 상태가 다름")
	var lamps := current_scene.find_children("*", "OmniLight3D", true, false)
	_check(lamps.size() == fires.size() + 1, current_scene.data.map + " 기도굴 포함 광원 수 오류")
	var cave := 0
	for slot in slots:
		if slot.w == 2.0:
			cave += 1
	_check(cave == 1, current_scene.data.map + " 기도굴 광원 누락")
	for prop: Node3D in fires:
		var fire := prop.get_node(^"Skin/Stack/Fire") as Node3D
		var wood := prop.get_node(^"Skin/Stack/Logs").material_override as ShaderMaterial
		var ash := prop.get_node(^"Skin/Stack/Ash").mesh.surface_get_material(0) as ShaderMaterial
		_check(wood.get_shader_parameter("heat") == float(lit) and ash.get_shader_parameter("heat") == float(lit),
				prop.id + " 장작·재의 열기와 불 상태 불일치")
		var lamp := fire.find_children("*", "OmniLight3D", true, false)[0] as OmniLight3D
		var p := lamp.global_position
		_check(prop.is_lit() == lit and prop.state() == ("lit" if lit else "out") and fire.is_visible_in_tree() == lit
				and lamp.is_visible_in_tree() == lit, prop.id + " 불꽃·광원과 판정 상태 불일치")
		_check(Vector4(p.x, p.y, p.z, 1.0 if lit else 0.0) in slots, prop.id + " FirstLight 연동 누락")


func _manual(fires: Array, dawn: Node) -> void:
	_light(fires, dawn, true)
	await physics_frame
	for prop: Node3D in fires:
		_check(prop.is_in_group(&"fire_sources") and prop.is_lit(), prop.id + " 개별 점등 초기 상태 오류")
		prop.set_lit(false)
		prop.set_lit(false)
		_check(not prop.kick(prop.global_position + Vector3.BACK), prop.id + " 꺼진 불 발차기 허용")
		_check(not prop.get_node(^"Skin/Sparks").visible, prop.id + " 수동 소화에 불씨 발생")
		_check(prop.get_node(^"Skin/Stack/Logs").is_visible_in_tree(), prop.id + " 소화 후 장작 누락")
	for target: Node in current_scene.props_of("dummy"):
		_check(target.state() == "idle", target.id + " 수동 소화에 표적 멈춤")
	for i in 3:
		await physics_frame
	_light(fires, dawn, false)
	for prop: Node3D in fires:
		prop.set_lit(true)
		_check(prop.kick(prop.global_position + Vector3.BACK), prop.id + " 재점화 후 발차기 실패")
		prop.set_lit(true)
		_check(prop.is_lit() and not prop.get_node(^"Skin/Sparks").visible, prop.id + " 즉시 재점화 실패")
		_check(prop.kick(prop.global_position + Vector3.BACK), prop.id + " 즉시 재점화 후 발차기 실패")
		prop.set_lit(false)
		_check(not prop.get_node(^"Skin/Sparks").visible, prop.id + " 재점화 취소 후 불씨 잔류")
	# 발차기 직후 직접 소화하면 8초를 넘겨도 다시 붙지 않는다.
	for i in 483:
		await physics_frame
	_light(fires, dawn, false)
	for prop: Node3D in fires:
		prop.set_lit(true)
		prop.set_lit(true)
	for i in 3:
		await physics_frame


func _kick(fires: Array, dawn: Node) -> void:
	_light(fires, dawn, true)
	var fixed := {}
	await physics_frame
	for i in fires.size():
		var prop: Node3D = fires[i]
		fixed[prop] = prop.get_node(^"Skin/Stack").global_transform
		var from := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(43.0 + 107.0 * i))
		_check(prop.kick(prop.global_position + from * 1.4), prop.id + " 발차기 실패")
		_check(prop.global_basis.z.dot(from) > 0.999, prop.id + " 발차기 방향 오류")
		_check(prop.state() == "out", prop.id + " 소화 실패")
	# 확산 중, 0.3초 뒤, 유지 끝, 소멸 뒤, 8초 직전·직후를 차례로 본다.
	var last := 0
	var start_scale := {}
	for tick: int in [5, 21, 65, 78, 478, 483]:
		for i in tick - last:
			await physics_frame
		last = tick
		_light(fires, dawn, tick >= 480)
		for prop: Node3D in fires:
			var stack := prop.get_node(^"Skin/Stack") as Node3D
			var sparks := prop.get_node(^"Skin/Sparks") as Node3D
			_check(stack.global_transform.is_equal_approx(fixed[prop]) and stack.get_node(^"Logs").is_visible_in_tree(),
					prop.id + " 발차기에 장작이 움직이거나 사라짐")
			_check(sparks.is_visible_in_tree() == (tick <= 65), "%s 불씨 지속 시간 오류 %d틱" % [prop.id, tick])
			if tick == 5:
				start_scale[prop] = sparks.scale.length()
				_check(sparks.global_basis.z.normalized().dot(prop.global_basis.z) > 0.999, prop.id + " 불씨 방향 오류")
			elif tick == 21:
				_check(sparks.scale.length() > start_scale[prop], prop.id + " 불씨가 퍼지지 않음")
