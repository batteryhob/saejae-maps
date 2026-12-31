extends SceneTree
## godot --headless --path . --fixed-fps 60 --script res://tests/vistas15/pass_mist.gd
## C는 F, I, L의 목조 관문과 달리 문턱을 안개로 가린다. 두 배움과 실제 재방문 때의 상태를 확인한다.

var reached := 0


func _initialize() -> void:
	_run.call_deferred()


func _load_gate() -> Area3D:
	if change_scene_to_file("res://maps/c.tscn") != OK:
		return null
	await scene_changed
	if not current_scene.snapshot().playable:
		await current_scene.playable
	return current_scene.get_node_or_null(^"Props/BOSS")


func _matches(gate: Area3D, state: String, opening: float) -> bool:
	if not gate or gate.state() != state:
		return false
	var skin := gate.get_node_or_null(^"Skin")
	if not skin or skin.scene_file_path != "res://art/c/BOSS.tscn" or skin.get_child_count() != 3:
		return false
	for veil in skin.get_children():
		if not veil is MeshInstance3D or not veil.is_visible_in_tree() or not veil.mesh:
			return false
		var paint := veil.material_override as ShaderMaterial
		if not paint or not is_equal_approx(paint.get_shader_parameter("opening"), opening):
			return false
	return true


func _run() -> void:
	var journey = root.get_node(^"Journey")
	journey.boss_reached.connect(func(): reached += 1)
	var gate = await _load_gate()
	var ok := _matches(gate, "shut", 0.0)
	if not ok:
		push_error("C의 닫힌 골안개가 없다")
		quit(1)
		return
	journey.mark("lesson", "climb")
	gate.presence(false)
	gate.presence(true)
	ok = ok and reached == 0 and _matches(gate, "shut", 0.0)
	journey.mark("lesson", "fire")
	gate.presence(false)
	gate.presence(true)
	ok = ok and reached == 1 and gate.state() == "open"
	for i in 110:
		await process_frame
	ok = ok and _matches(gate, "open", 1.0)
	gate = await _load_gate()
	ok = ok and _matches(gate, "open", 1.0) and reached == 1
	print("[pass_mist] shut, climb, fire, revisit: ", ok, " boss_reached=", reached)
	quit(0 if ok else 1)
