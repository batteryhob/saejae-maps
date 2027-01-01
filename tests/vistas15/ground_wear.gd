extends SceneTree
## godot --headless --path . --fixed-fps 60 --script res://tests/vistas15/ground_wear.gd [-- ef]
## 발치마다 한 겹씩만 그리며 비탈에서 잘라낸 삼각형의 미사용 꼭짓점은 접지 검사에서 뺀다.
const Wear = preload("res://art/shared/season/ground_wear.gd")
const Pavilion = preload("res://jeongja/pavilion.gd")
const Overlook = preload("res://jeongja/overlook.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[ground_wear] " + issue)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var keys := args[0] if not args.is_empty() else "abcdefghijklmno"
	var houses := Overlook.sites()
	for key: String in keys.split(""):
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		for _frame in 5:
			await process_frame
		var stones := 0
		for row: Dictionary in current_scene.data.props:
			stones += int(row.kind == "stone")
		var lamps := (4 if key in "abf" else 0) + (6 if key in "filo" else 0)
		var expected := [int(houses.has(key)), stones, lamps, 2, stones]
		var found := [0, 0, 0, 0, 0]
		for patch: MeshInstance3D in current_scene.find_children("*", "MeshInstance3D", true, false):
			var coat := patch.material_override as ShaderMaterial
			# 밤·비·노을·눈의 셰이더 사본도 같은 원본 경로로 끝난다.
			if not coat or not coat.shader or not coat.shader.resource_path.ends_with("/ground_wear.gdshader"):
				continue
			var host := patch.get_parent()
			var tag := str(host.get_path())
			var site := _site(host)
			_check(patch.name == &"GroundWear" and patch.is_visible_in_tree(), tag + " 발치 중복 또는 숨김")
			_check(patch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, tag + " 발치 그림자")
			_check(site >= 0 and coat.get_shader_parameter("site") == site, tag + " 지물별 흙빛")
			if site >= 0:
				found[site] += 1
				var sample: Callable = host._cap if site == Wear.Site.PAVILION else current_scene.ground.height
				_check(_grounded(patch, sample), tag + " 흙이 지면에서 벗어남")
		_check(found == expected, "%s 설치 수 %s, 기대 %s" % [key, found, expected])
		print("[ground_wear] ", key, " counts=", found, " failures=", failures)
	quit(1 if failures else 0)


func _site(host: Node) -> int:
	if host.get_script() == Pavilion:
		return Wear.Site.PAVILION
	match host.get_parent().name:
		&"Shrines": return Wear.Site.SHRINE
		&"Seokdeung": return Wear.Site.LAMP
		&"Waymarks": return Wear.Site.GUARDIAN if host.has_meta(&"shrine") else Wear.Site.POST
	return -1


func _grounded(patch: MeshInstance3D, sample: Callable) -> bool:
	if not patch.mesh or patch.mesh.get_surface_count() != 1:
		return false
	var arrays := patch.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var checked := PackedByteArray()
	checked.resize(points.size())
	for i in indices:
		if i < 0 or i >= points.size():
			return false
		if checked[i]:
			continue
		checked[i] = 1
		var p := patch.to_global(points[i])
		if not p.is_finite():
			return false
		var y: float = sample.call(p.x, p.z)
		if not is_finite(y) or absf(p.y - y - .016) > .003:
			return false
	return not indices.is_empty()
