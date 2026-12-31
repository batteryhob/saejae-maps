extends "pad.gd"
# Never write actor, camera, fog or map. Only force a render at named input steps.
const Probe = preload("probe.gd")


func _next_boundary() -> void:
	await process_frame


func _dispatch(c: Dictionary) -> void:
	await super(c)
	if failure or not c.has("view"):
		return
	_capture(c.view)


func _note(event: String,data: Variant) -> void:
	super(event,data)
	if event == "climb" and not failure:
		var plan: Dictionary = config.steps[step]
		for check: Dictionary in plan.get("views",[]):
			if data.name == check.name and data.step_tick == check.tick:
				_capture(check.label)


func _capture(label:String) -> void:
	var cam := root.get_camera_3d()
	if not cam or not is_instance_valid(actor) or cam != actor.get("camera") or not label.is_valid_filename():
		_fail("Wrong gameplay camera " + label)
		return
	var atlas: Control = world.get_node("Hud").get("_atlas")
	var full := label.ends_with("-atlas")
	if full != bool(atlas.get("full")) or full != paused or not atlas.is_visible_in_tree():
		_fail("Unexpected atlas state " + label)
		return
	var pins := {}
	for p: Dictionary in atlas.get("_pins"):
		pins[p.id] = {"kind":p.kind, "pos":_xyz(p.pos)}
	var info: Dictionary = Probe.observe(world,cam,config.targets)
	info.merge({"label":label,"field":scene_id,"frame":last_frame,"actor":_xyz(actor.global_position),
		"distance_m":travel_m,"pins":pins,"full":full,"tick":tick,"step":step})
	if not Probe.render_view(root,out.path_join(label+".png")):
		_fail("Render failed "+label)
		return
	_note("view",info)
