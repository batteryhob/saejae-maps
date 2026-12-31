extends SceneTree
## Leave after Journey enables input, one tick later and then stay. The shell checks for engine errors too.
class Level extends Node3D:
	signal playable
	func snapshot() -> Dictionary:
		return {"playable": true}


func _initialize() -> void:
	run.call_deferred()


func _paint_state(paint: ShaderMaterial) -> Array:
	return [paint.shader, paint.next_pass, paint.get_shader_parameter("vale"),
			paint.get_shader_parameter("site"), paint.get_shader_parameter("spring")]


func run() -> void:
	# Keep the loader's originals alive as the next map's preloads do.
	var field = load("res://art/d/field.gd")
	var originals := {}
	for path in field.SPRING + field.PAINTS:
		var paint := load("res://art/" + path + ".tres") as ShaderMaterial
		if not paint:
			quit(2)
			return
		originals[paint] = _paint_state(paint)
	# Keep the node alive after detaching it to exercise the asynchronous guard.
	var level := Level.new()
	root.add_child(level)
	var house := Node3D.new()
	level.add_child(house)
	house.position = Vector3(-17.64199, 122.25, -157.059)
	var pending = load("res://jeongja/bank_d.gd").new()
	house.add_child(pending)
	level.playable.emit()
	level.remove_child(house)
	for i in 5:
		await physics_frame
	if pending.get_child_count() != 0:
		push_error("Detached pavilion was planted")
		quit(1)
		return
	print("D_EXIT detached=true children=0")
	house.free()
	level.free()

	for ticks in [0, 1, 4]:
		if change_scene_to_file("res://maps/d.tscn") != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		var journey = root.get_node("Journey")
		if not stage.snapshot().playable or journey.traveling:
			await journey.map_entered
		var bank = stage.get_node("Pieces/annex/Skin").house.get_node("Bank")
		for i in ticks:
			await physics_frame
		var count := 0
		for child in bank.get_children():
			if child is MultiMeshInstance3D:
				count += child.multimesh.instance_count
		if ticks == 4 and count == 0:
			push_error("Missing plants beside the D pavilion")
			quit(1)
			return
		if change_scene_to_file("res://main.tscn") != OK:
			quit(2)
			return
		await scene_changed
		for i in 4:
			await physics_frame
		if is_instance_valid(bank):
			quit(1)
			return
		for paint: ShaderMaterial in originals:
			if _paint_state(paint) != originals[paint]:
				push_error("D changed shared paint " + paint.resource_path)
				quit(1)
				return
		print("D_EXIT ticks=", ticks, " planted=", count, " freed=true originals=", originals.size())
	quit()
