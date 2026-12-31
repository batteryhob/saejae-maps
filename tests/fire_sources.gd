extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/fire_sources.gd [-- abcdefghijklmno]
## A의 밤빛과 F의 두 종류 석등을 기본으로 본다. 한 곳을 바꿀 때 이웃의 재질과 반사광도 함께 검사한다.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[fire_sources] " + issue)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var keys := "af" if args.is_empty() else "".join(args)
	for key: String in keys.split(""):
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		var dawn := current_scene.get_node_or_null(^"Pieces/ground/Skin/FirstLight")
		if key in "abc":
			_check(dawn != null, key + " FirstLight 누락")
		for i in 600:
			await process_frame
			if i > 0 and (not dawn or not dawn._lamps.is_empty()):
				break
		await _exercise(key, dawn)
		print("[fire_sources] ", key, " sources=", get_node_count_in_group(&"fire_sources"), " failures=", failures)
	quit(1 if failures else 0)


func _exercise(key: String, dawn: Node) -> void:
	var sources := get_nodes_in_group(&"fire_sources")
	var initial := {}
	for fire: Node in current_scene.props_of("fire"):
		initial[fire] = true
	var houses: Array = current_scene.get_node(^"Pieces/ground/Skin/Shrines").get_children()
	_check(houses.size() == current_scene.props_of("stone").size(), key + " 성황당 수")
	houses.append(current_scene.piece(key + "_cave").get_node(^"Skin"))
	if key in "fil":
		var gate := current_scene.get_node(^"Props/BOSS/Skin/Seokdeung")
		_check(gate.get_child_count() == 6, key + " 관문 석등 수")
		houses.append_array(gate.get_children())
	var bridge: Node = current_scene.piece(key + "_l1").get_node(^"Skin/Seokdeung") if key in "abf" else null
	if key in "abf":
		_check(bridge and bridge.get_child_count() == 4, key + " 다리 석등 수")
	if bridge:
		houses.append_array(bridge.get_children())
	for host: Node in houses:
		var candles := host.get_node_or_null(^"Candles")
		if not candles:
			_check(false, str(host.get_path(), " 촛불 누락"))
			return
		initial[candles] = host.get_parent() != bridge
	if sources.size() != initial.size() or not sources.all(func(s: Node) -> bool:
			return initial.has(s) and s.has_method(&"is_lit") and s.has_method(&"set_lit")):
		_check(false, key + " 불 목록·점등 제어 누락")
		return
	await _verify(initial, dawn)
	for source: Node in sources:
		for i in 2:
			initial[source] = not initial[source]
			source.set_lit(initial[source])
			await _verify(initial, dawn)


func _verify(expected: Dictionary, dawn: Node) -> void:
	# 물리 틱과 별도로 FirstLight._process가 새 광량을 지면에 쓴 뒤 읽는다.
	await process_frame
	if dawn:
		_check(dawn._fires == dawn._burning() and dawn._lamps.size() == current_scene.props_of("fire").size() + 1,
				"FirstLight 광원 수 또는 갱신 오류")
	for source: Node in expected:
		var on: bool = expected[source]
		var tag := str(source.get_path(), " on=", on)
		_check(source.is_lit() == on, tag + " 상태")
		if source is Area3D:
			_check(source.get_node(^"Skin/Stack/Fire").is_visible_in_tree() == on, tag + " 모닥불")
			continue
		var host := source.get_parent()
		var site := 1 if host.has_node(^"Timber") else (3 if source.has_node(^"Shelf") else 2)
		var count: int = [0, 2, 1, 3][site]
		_check(source.get_node(^"Wax").is_visible_in_tree(), tag + " 촛대")
		_check(source.get_node(^"Spill").is_visible_in_tree() == on, tag + " 바닥빛")
		for i in count:
			_check(source.get_node("Flame%d" % (i + 1)).is_visible_in_tree() == on, tag + " 불꽃")
		for part: String in [[], ["Timber", "Maru"], ["Stone"], ["Granite/Rock"]][site]:
			var coat := host.get_node(part).get_surface_override_material(0) as ShaderMaterial
			var wick: Variant = coat.get_shader_parameter("candle") if coat else null
			_check(wick is Vector4 and wick.w == (site if on else 0), tag + " 내부 채색 " + part)
		if site == 3 and dawn:
			var lamps := source.find_children("*", "OmniLight3D", true, false)
			_check(lamps.size() == 1 and lamps[0].is_visible_in_tree() == on, tag + " 밤빛")
		if site != 2:
			var stone: Node = source.get_node(^"Shelf") if site == 3 else current_scene.piece(host.name).get_node(^"Skin/Wish")
			var bounce := stone.material_overlay as ShaderMaterial
			_check(bounce and bounce.get_shader_parameter("count") == (count if on else 0), tag + " 돌 반사광")
