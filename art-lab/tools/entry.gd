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
		if study and tick in [209,269]:
			if not _prove_paint(stage,layer,out.path_join("probes"),filename):
				push_error("Missing or disabled surface controls on "+filename)
				quit(6)
				return
		print("ENTRY ",JSON.stringify({"image":filename,"tick":tick,"camera":str(camera.global_transform),
			"actor":str(player.global_transform),"grounded":player.is_on_floor(),"fov":camera.fov}))
	quit()

func _check_gully(study:Node,tick:int) -> bool:
	# Both trees and herbs now stream in nested cells. Only the meadow
	# tile sets are entitled to the looser threshold, including mid LOD.
	var herbs := {}
	for table: Dictionary in [study.get("tiles"),study.get("mid_tiles")]:
		for tile in table.values():herbs[tile]=true
	var blocked := 0
	var tested := 0
	var mask: Image = study.get("mask")
	var bounds: Rect2 = study.get("bounds")
	for item in study.find_children("*", "MultiMeshInstance3D", true, false):
		var batch: MultiMesh = item.multimesh
		var limit := .83 if herbs.has(item.get_parent()) else .60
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

# Exercise the materials attached to real draws while the gameplay clock is
# stationary. No camera, world, HUD, wind or player edits between samples.
func _enabled(mat: ShaderMaterial, param: StringName) -> bool:
	var setting=mat.get_shader_parameter(param)
	if setting==null:
		setting=RenderingServer.shader_get_parameter_default(mat.shader.get_rid(),param)
	return setting==true

func _redraw(path: String) -> bool:
	RenderingServer.force_draw(false,0.)
	var image=root.get_texture().get_image()
	return image.get_size()==Vector2i(1280,720) and image.save_png(path)==OK

func _prove_paint(stage: Node, layer: Node, folder: String, filename: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:return false
	var ground := {}
	var meadow := {}
	var skin=stage.piece("ground").get_node("Skin")
	for node in skin.find_children("*","MeshInstance3D",true,false):
		var mat=node.material_override
		if not mat is ShaderMaterial or mat.get_shader_parameter("wall")==true:continue
		if mat.shader.resource_path.get_file() in ["hills.gdshader","pigment.gdshader"]:
			ground[mat]=true
	for node in layer.find_children("*","MultiMeshInstance3D",true,false):
		if not node.is_visible_in_tree() or not node.multimesh:continue
		var mesh: Mesh=node.multimesh.mesh
		for i in mesh.get_surface_count():
			var mat=mesh.surface_get_material(i)
			if mat is ShaderMaterial and mat.shader.resource_path.ends_with("/herbs.gdshader"):
				meadow[mat]=true
	if ground.is_empty() or meadow.is_empty():return false
	var path=folder.path_join(filename.get_basename())
	for test in [["verge",ground,&"chae_verge_enabled"],["exposure",ground,&"chae_exposure_enabled"],
				["herbs",meadow,&"chae_exposure_enabled"]]:
		var param: StringName=test[2]
		var restore := {}
		for mat: ShaderMaterial in test[1]:
			if not _enabled(mat,param):return false
			restore[mat]=mat.get_shader_parameter(param)
		for mat in restore:mat.set_shader_parameter(param,false)
		var wrote=_redraw(path+"-"+test[0]+".png")
		for mat in restore:mat.set_shader_parameter(param,restore[mat])
		if not wrote:return false
	if not _redraw(path+"-restore.png"):return false
	print("PROBE ",JSON.stringify({"image":filename,"ground":ground.size(),"herbs":meadow.size()}))
	return true
