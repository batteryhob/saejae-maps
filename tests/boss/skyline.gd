extends SceneTree
## godot --headless --path . --script res://tests/boss/skyline.gd
## 입구에서 공터 중앙으로 걸어가는 동안 눈높이에서 지물 자리 너머의 하늘선을 잰다.

const STEP := 0.25
const EYE := 1.65
const ROOF := 4.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	for key in ["sangun", "seonghwang"]:
		if change_scene_to_file("res://boss/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		await physics_frame
		await physics_frame
		var far := current_scene.find_child("Distance", true, false) as MeshInstance3D
		if not far or not far.mesh or not far.is_visible_in_tree() or not current_scene.data.has("vista"):
			push_error("[skyline] %s 원경 메시 또는 vista 없음" % key)
			quit(2)
			return
		var faces := far.global_transform * far.mesh.get_faces()
		for station in 5:
			var at: Vector2 = current_scene.data.entry * (station / 4.0)
			if not _check(key, at, faces):
				failures += 1
	quit(1 if failures else 0)


func _check(key: String, at: Vector2, faces: PackedVector3Array) -> bool:
	var ground = current_scene.ground
	var focus: Vector2 = current_scene.data.vista
	var eye := Vector3(at.x, ground.height(at.x, at.y) + EYE, at.y)
	var span := at.distance_to(focus)
	var way := at.direction_to(focus)
	# 양쪽 끝이 시야에 들어오도록 터 반경의 접선 각도까지 검사한다.
	var radius := 2.0 if key == "sangun" else 8.0
	var half_steps := ceili(maxf(6.0, rad_to_deg(asin(radius / span))) / STEP)
	var half_angle := half_steps * STEP
	var roof := Vector3(focus.x, ground.height(focus.x, focus.y) + ROOF, focus.y)
	var limit := 1.5 if key == "sangun" else rad_to_deg(atan2(roof.y - eye.y, span))
	# 소나무 쪽은 해돋이 고도, 성황당 쪽은 지붕까지 앞쪽 지면도 시선을 막지 않아야 한다.
	var target := Vector3(focus.x, eye.y + span * tan(deg_to_rad(limit)), focus.y)
	var ray := PhysicsRayQueryParameters3D.create(eye, target, 1)
	var hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(ray)
	var inner := {"angle": -INF, "axis": -INF}
	var outer := {"angle": -INF, "axis": -INF}
	var grid := Rect2(ground.origin, Vector2(ground.size - Vector2i.ONE) * ground.cell)
	# 지물 자리에 수직으로 세운 단면부터 격자 끝까지 0.25° 간격, 1/8 m 간격으로 본다.
	for i in range(-half_steps, half_steps + 1):
		var bearing := way.rotated(deg_to_rad(i * STEP))
		var reach := span / way.dot(bearing)
		var spot := at + bearing * reach
		while grid.has_point(spot):
			_note(inner, eye, Vector3(spot.x, ground.height(spot.x, spot.y), spot.y), i == 0)
			reach += 0.125
			spot = at + bearing * reach
	# 충돌이 없는 원경은 실제 삼각형의 꼭짓점과 중앙선·양쪽 경계선이 변을 자르는 점을 본다.
	var side := tan(deg_to_rad(half_angle))
	for i in faces.size():
		var a := faces[i]
		var offset := Vector2(a.x, a.z) - at
		var depth := way.dot(offset)
		if depth < span:
			continue
		var across := way.cross(offset)
		if absf(across) <= side * depth:
			_note(outer, eye, a, false)
		var b := faces[i + 1 if i % 3 != 2 else i - 2]
		var end := Vector2(b.x, b.z) - at
		for slope: float in [-side, 0.0, side]:
			var left := across - slope * depth
			var right := way.cross(end) - slope * way.dot(end)
			if left * right <= 0.0 and left != right:
				_note(outer, eye, a.lerp(b, left / (left - right)), slope == 0.0)
	var axis := maxf(inner.axis, outer.axis)
	var worst := maxf(inner.angle, outer.angle)
	var ok := hit.is_empty() and is_finite(inner.axis) and is_finite(outer.axis) and worst <= limit
	print("[skyline] %s %s 눈 %s → %s 한계 %.3f° 정면 %.3f° ±%.2f° 최고 %.3f° 지면 %.3f° %s 원경 %.3f° %s" % [
			key, "PASS" if ok else "FAIL", eye, focus, limit, axis, half_angle, worst,
			inner.angle, inner.get("peak"), outer.angle, outer.get("peak")])
	if not hit.is_empty():
		print("[skyline] 앞을 가린 지면 ", hit.position)
	return ok


func _note(top: Dictionary, eye: Vector3, spot: Vector3, axis: bool) -> void:
	var v := spot - eye
	var angle := rad_to_deg(atan2(v.y, Vector2(v.x, v.z).length()))
	if angle > top.angle:
		top.angle = angle
		top.peak = spot
	if axis:
		top.axis = maxf(top.axis, angle)
