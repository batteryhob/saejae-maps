extends SceneTree
## Actual spawn and camera. Never assign the player transform in this check.
func _initialize():
	_run.call_deferred()

func _run():
	var args=OS.get_cmdline_user_args()
	var id=args[0]
	var out=args[1]
	var study=args[2]=="study"
	if change_scene_to_file("res://maps/"+id+".tscn")!=OK:
		quit(2)
		return
	await scene_changed
	var stage=current_scene
	if not stage.snapshot().playable:await stage.playable
	var player=stage.player
	var layer=stage.piece("ground").get_node_or_null("Skin/"+("Dressing" if id=="d" else "SeasonStudy"))
	if (layer!=null)!=study:
		push_error("Wrong seasonal state")
		quit(2)
		return
	for tick in range(1,270):
		await physics_frame
		if tick==101:Input.action_press("move_forward")
		if tick==190:Input.action_release("move_forward")
		if tick==211:Input.action_press("look_left",.86)
		if tick==245:Input.action_release("look_left")
		await process_frame
		if tick >= 89 and tick % 4 == 1:
			var a = player.global_position
			var b = player.camera.global_position
			print("SWEEP ", JSON.stringify([tick, a.x, a.z, b.x, b.z]))
		if not tick in [100,209,269]:continue
		var camera=player.camera
		if root.get_camera_3d()!=camera or root.msaa_3d!=Viewport.MSAA_4X or not stage.get_node("Hud").visible:
			push_error("Wrong gameplay camera, MSAA or HUD")
			quit(3)
			return
		if root.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED or not is_equal_approx(root.scaling_3d_scale, 1.0):
			push_error("Unexpected screen AA or resolution scaling")
			quit(3)
			return
		var filename="%s-%03d.png"%[id,tick]
		RenderingServer.force_draw(false,0.)
		# The headless dummy renderer returns identity transforms for all
		# MultiMeshes. Read the actual root positions with the game renderer.
		if study and id=="c" and not _check_gully(layer,tick):
			push_error("Unexpected roots or stones on the open gully axis")
			quit(5)
			return
		var image=root.get_texture().get_image()
		if image.get_size()!=Vector2i(1280,720) or image.save_png(out.path_join(filename))!=OK:
			quit(4)
			return
		print("ENTRY ",JSON.stringify({"image":filename,"tick":tick,"camera":str(camera.global_transform),
			"actor":str(player.global_transform),"grounded":player.is_on_floor(),"fov":camera.fov}))
	quit()

func _check_gully(study:Node,tick:int) -> bool:
	# Inspect the actual generated roots. Direct children hold trees and
	# rocks, nested tile batches hold the herbs around the traveller.
	var blocked := 0
	var tested := 0
	var mask: Image = study.get("mask")
	var bounds: Rect2 = study.get("bounds")
	for item in study.find_children("*", "MultiMeshInstance3D", true, false):
		var batch: MultiMesh = item.multimesh
		var limit := .60 if item.get_parent() == study else .83
		for i in batch.instance_count:
			var p := batch.get_instance_transform(i).origin
			var at := Vector2(p.x, p.z)
			if not bounds.has_point(at):
				continue
			tested += 1
			if mask.get_pixelv(Vector2i(at - bounds.position)).a > limit:
				blocked += 1
	print("GULLY ",JSON.stringify({"tick":tick,"tested":tested,"blocked":blocked}))
	return tested>0 and blocked==0
