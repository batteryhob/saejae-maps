extends SceneTree
## Force D's exposure map to remain resident while loading adjacent studies.
## Direct scene changes exercise the cached materials, not the playable portals.

func _initialize():
	_run.call_deferred()

func _fail(reason:String):
	push_error(reason)
	quit(2)

func _run():
	OS.set_environment("D_STYLE","light")
	var blade: ShaderMaterial = load("res://art/shared/plants/blade.tres")
	var site: Texture2D
	for id in ["d","e","f","c"]:
		if change_scene_to_file("res://maps/"+id+".tscn")!=OK:
			_fail("Cannot load "+id)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:await stage.playable
		for i in 4:await physics_frame
		if id=="d":
			site=blade.get_shader_parameter("site")
			if not site:
				_fail("No exposure map in D")
				return
			continue
		var layer=stage.piece("ground").get_node_or_null("Skin/SeasonStudy")
		if not layer or not layer.built or blade.get_shader_parameter("site")!=site:
			_fail("Uninitialized study or shared material changed on "+id)
			return
		var checked=0
		for mat in layer.paints.values():
			if not mat.shader.resource_path.ends_with("/herbs.gdshader"):continue
			if mat==blade or mat.get_shader_parameter("site")!=null or mat.get_shader_parameter("spring")!=(id!="c"):
				_fail("Foreign grass map or season on "+id)
				return
			checked+=1
		if not checked:
			_fail("No grass materials found on "+id)
			return
		print("CACHE_CHECK ",JSON.stringify({"map":id,"herb_materials":checked,"inherited_d_site":false}))
	quit()
