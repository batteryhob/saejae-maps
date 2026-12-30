extends Camera3D
## F6 on a scene in jeongja/maps. Left/right switch maps, I toggles ink and B toggles paint.
const SCENE := "res://jeongja/maps/%s.tscn"  # 승인된 맵에만 있다
const Body = preload("res://jeongja/body.gd")
const UIFont := preload("res://src/ui_font.gd")
var key: String
var house: Node3D
var active := false
var ink := true
var brush := true


## 정자를 세우기로 승인한 맵과 그 자리. 좌우 키는 이 순서로 돈다.
static func sites() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Body.SITES))


func _ready() -> void:
	var level = get_parent()
	var data: Dictionary = level.data_script.get_script_constant_map()["DATA"]
	key = data["map"]
	var cover := _cover(data)
	await level.playable
	# Hidden HUDs still poll Esc and M, which can pause the entire scene.
	var hud := get_node_or_null("../Hud") as CanvasLayer
	if hud:
		hud.hide()
		hud.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	level.set_physics_process(false)
	level.player.visible = false
	level.player.set_physics_process(false)

	# Journey's opening veil begins fading two frames after playable.
	await get_tree().process_frame
	await get_tree().process_frame
	var opening := get_tree().create_timer(0.65)
	var annex: Node3D = level.piece("annex")
	var site: Dictionary = annex.site
	house = annex.get_node(^"Skin").house

	# Anchor player-dependent dressing just beyond the bottom step.
	var point := house.transform * Vector3(0, 0, 3.8)
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point - Vector3.UP * 3.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		point.y = hit.position.y + 0.32
	else:
		point = house.position + Vector3.UP * 0.3
	level.player.place(Transform3D(Basis.IDENTITY, point))
	near = 0.12
	far = 2400.0
	fov = site["fov"]
	global_position = _point(site["eye"])
	look_at(_point(site["look"]))
	force_update_transform()
	make_current()

	# Give the grove one update at the new spot.
	for i in 4:
		await get_tree().physics_frame
	await get_tree().process_frame
	if opening.time_left > 0.0:
		await opening.timeout
	cover.queue_free()
	active = true


func _cover(data: Dictionary) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 901
	add_child(layer)
	var shade := ColorRect.new()
	shade.color = Color("12232a")
	layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "%s   ·   %s" % [str(data["map"]).to_upper(), data["title"]]
	label.add_theme_font_override(&"font", UIFont.get_font())
	label.add_theme_font_size_override(&"font_size", 25)
	label.add_theme_color_override(&"font_color", Color("f4ebd6"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shade.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer


func _point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_LEFT, KEY_RIGHT:
			active = false
			_switch_map.call_deferred(-1 if event.keycode == KEY_LEFT else 1)
		KEY_I:
			ink = not ink
			_update_paint()
		KEY_B:
			brush = not brush
			_update_paint()
		_:
			return
	get_viewport().set_input_as_handled()


func _switch_map(delta: int) -> void:
	var maps := sites().keys()
	var target: String = SCENE % maps[posmod(maps.find(key) + delta, maps.size())]
	if get_tree().change_scene_to_file(target) != OK:
		active = true
		push_error("Could not open %s" % target)


func _update_paint() -> void:
	var structure: Node3D = house.get_node("Structure")
	if not structure.has_meta("fitted"):
		return
	for part: MeshInstance3D in structure.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Meok":
			part.visible = ink
		elif part.mesh:
			for i in part.mesh.get_surface_count():
				var material := part.get_active_material(i)
				if material is ShaderMaterial:
					material.set_shader_parameter("edge_ink", float(ink))
					material.set_shader_parameter("paint_load", house.brush_strength if brush else 0.0)
