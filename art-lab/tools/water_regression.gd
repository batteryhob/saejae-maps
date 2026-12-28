extends SceneTree
## Inspect the installed D surface and walk the real ford. The rehearsal
## runs in an isolated process and does not change the project or the map.
const Water = preload("res://src/geo/water.gd")
const SurfaceArt = preload("res://art/shared/hydro/d_water.gd")

func _initialize():
	_run.call_deferred()

func _run():
	if change_scene_to_file("res://maps/d.tscn") != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	for tick in 5:
		await physics_frame
	var model = stage.find_child("Yeoul", true, false)
	if not model is SurfaceArt.Channel or model.player != stage.player:
		push_error("Missing live D water channel")
		quit(3)
		return
	var water = Water.of(stage)
	var ford: Vector3 = water.section("d_s6", water.reach("d_s6").length).center
	var error := _verify(model, water, ford)
	if not error.is_empty():
		push_error(error)
		quit(4)
		return
	if not await _walk(stage, model, ford):
		push_error("Walking through the D ford did not leave a trail")
		quit(5)
		return
	print("WATER REGRESSION OK: two pool eddies, mist, ballistic spray, four wakes and ford crossing")
	quit()

func _verify(model: SurfaceArt.Channel, water, ford: Vector3) -> String:
	# A file name alone does not guarantee a live draw call or a matching bake.
	if model.mesh.resource_path != SurfaceArt.CACHE or not model.is_visible_in_tree():
		return "D channel must use the visible, baked surface"
	var mesh := model.mesh as ArrayMesh
	for key in SurfaceArt.SHADERS:
		var index := mesh.surface_find_by_name(key)
		if index < 0:
			return "Missing D water surface " + key
		var mat := model.get_surface_override_material(index) as ShaderMaterial
		if not mat or not mat.shader or mat.shader.resource_path != SurfaceArt.SHADERS[key]:
			return "Missing D shader for " + key
		if not mat.get_shader_parameter("paper"):
			return "Missing hanji texture for " + key
	var channel := mesh.surface_find_by_name("channel")
	var pearls := mesh.surface_find_by_name("pearls")
	var mist := mesh.surface_find_by_name("spray")
	if model.get_surface_override_material(channel) != model.water:
		return "Lost channel material binding"
	if mesh.surface_get_array_len(mist) < 48 * 4 or mesh.surface_get_array_len(pearls) < 392 * 4:
		return "D spray density fell below the restored reference"
	var spray := model.get_surface_override_material(pearls) as ShaderMaterial
	if spray.get_shader_parameter("kind") != 1:
		return "Lost ballistic droplets"
	var code := model.water.shader.code
	var shared := FileAccess.get_file_as_string("res://art/shared/hydro/current.gdshaderinc")
	if shared.count("footprints[") < 2 or shared.count("eddy(") < 2 or code.count("pools[") < 2 or not code.contains("foot_wash(") or not code.contains("receiving_pool("):
		return "Channel shader no longer reads its footfalls or eddies"
	var anchors: PackedVector4Array = model.water.get_shader_parameter("pools")
	var drops: Array = water.falls()
	if anchors.size() != 2 or anchors.size() != drops.size():
		return "A drop has lost its eddy"
	for i in drops.size():
		var jet := anchors[i]
		var point := Vector3(jet.x, jet.y, jet.z)
		var below: Dictionary = water.sections(drops[i].to)[0]
		var sample: Dictionary = water.at(jet.x, jet.z)
		if not sample.get("wet", false) or absf(jet.y - sample.surface) > 0.3:
			return "Eddy on dry land or above the receiving pool at " + drops[i].id
		if jet.w < 1.0 or jet.w > below.width or point.distance_to(drops[i].foot) > jet.w * 0.5:
			return "Eddy no longer matches " + drops[i].id
	# Feed the real, surveyed ford with a deterministic walking cadence.
	var pace := Vector3.RIGHT * 2.0
	model.track(1.0, ford, Vector3.ZERO, -1)
	for i in 4:
		var step := i % 2
		model.track(0.13, ford + Vector3.RIGHT * (0.25 * i - 0.5), pace, step)
		model.track(0.01, ford, pace, step)
	var marks: PackedVector4Array = model.water.get_shader_parameter("footprints").duplicate()
	if marks.size() != 4:
		return "Four footfalls must be retained"
	for i in 4:
		if marks[i].w <= 0.0 or (i > 0 and (marks[i].w <= marks[i-1].w or marks[i].x <= marks[i-1].x)):
			return "Missing, overwritten or badly ordered footfalls"
	model.track(0.05, ford + Vector3.RIGHT, Vector3.ZERO, -1)
	var fading: PackedVector4Array = model.water.get_shader_parameter("footprints")
	for i in 4:
		var shift := fading[i] - marks[i]
		if shift.w >= 0.0 or fading[i].w <= 0.0 or Vector3(shift.x, shift.y, shift.z) != Vector3.ZERO:
			return "Footfalls moved with the traveller or failed to fade"
	model.track(1.0, ford, Vector3.ZERO, -1)
	model.track(0.02, model.player.global_position, pace, 0)
	var dry: PackedVector4Array = model.water.get_shader_parameter("footprints")
	for mark in dry:
		if mark.w != 0.0:
			return "Expired wake or dry ground produced a splash"
	return ""

func _walk(stage, model: SurfaceArt.Channel, ford: Vector3) -> bool:
	# Detect changes in the game's actual player binding or animation cadence.
	# A synthetic four-step test alone cannot catch a disconnected _process.
	ford.y = stage.ground.height(ford.x, ford.z)
	model.player.place(Transform3D(Basis.IDENTITY, ford))
	for tick in 14:
		await physics_frame
	var peak := 0
	Input.action_press("move_forward")
	for tick in 64:
		await physics_frame
		var live := 0
		for mark in model.water.get_shader_parameter("footprints"):
			if mark.w > 0.0:
				live += 1
		peak = maxi(peak, live)
	Input.action_release("move_forward")
	return peak >= 2
