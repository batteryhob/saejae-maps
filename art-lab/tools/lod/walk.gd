extends SceneTree
## A short forward and reverse pass over a D meadow seam. No scripted camera.
func _initialize():
	_run.call_deferred()

func _run():
	var target=OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://maps/d.tscn")
	await scene_changed
	var stage=current_scene
	if not stage.snapshot().playable:await stage.playable
	var player=stage.player
	var field=stage.piece("ground").get_node("Skin/Dressing")
	for i in 235:await process_frame
	var start=Vector3(-15.,stage.ground.height(-15.,33.),33.)
	var switches=[]
	var last=Vector2i.ZERO
	for tick in range(-82,241):
		await physics_frame
		if tick==-82:player.place(Transform3D(Basis.IDENTITY,start))
		if tick==12:Input.action_press("move_forward")
		if tick==103:Input.action_release("move_forward")
		if tick==128:Input.action_press("move_back")
		if tick==219:Input.action_release("move_back")
		await process_frame
		if tick<1:continue
		if tick>1 and last!=field.last:switches.append(tick)
		last=field.last
		if tick%3!=0:continue
		if player.camera!=root.get_camera_3d() or root.msaa_3d!=Viewport.MSAA_4X or field.brush_layer.visible:
			quit(2)
			return
		RenderingServer.force_draw(false,0.)
		var image=root.get_texture().get_image()
		if image.save_png(target.path_join("%04d.png"%(tick/3)))!=OK:
			quit(3)
			return
		print("WALK ",JSON.stringify({"tick":tick,"xyz":str(player.global_position),
			"tile":str(field.last),"camera":str(player.camera.global_transform),"floor":player.is_on_floor()}))
	print("SEAM ",JSON.stringify(switches))
	quit(0 if switches.size()==2 else 4)
