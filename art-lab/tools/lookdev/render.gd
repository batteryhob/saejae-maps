extends SceneTree
## Global knobs are injected in a disposable capture copy only. Set them
## between draws in one game tick, so animation, HUD and camera are paired.
var keys = ["crown", "grass", "stone", "air", "edge", "bark"]
var prefix := "look_"
var stage
var folder: String
var plan: Dictionary
var id: String

func _initialize():
	var args = OS.get_cmdline_user_args()
	id = args[0]
	folder = args[1]
	plan = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
	if plan.get("palette","")=="chae":
		keys=["rock","crown","grass","air","light"]
		prefix="wash_"
	for key in keys:
		RenderingServer.global_shader_parameter_add(prefix+key, RenderingServer.GLOBAL_VAR_TYPE_INT, 0)
	_run.call_deferred()

func _run():
	if change_scene_to_file("res://maps/"+id+".tscn") != OK:
		quit(2)
		return
	await scene_changed
	stage = current_scene
	if not stage.snapshot().playable: await stage.playable
	for startup in 6: await physics_frame
	var layer = stage.piece("ground").get_node("Skin/Dressing" if id == "d" else "Skin/SeasonStudy")
	if not layer or (id == "d" and layer.brush_layer.visible):
		quit(3)
		return
	var p = stage.player
	for tick in range(1, 1 + int(plan.get("ticks", 100))):
		await physics_frame
		if tick == 101: Input.action_press("move_forward")
		if tick == 190: Input.action_release("move_forward")
		if tick == 211: Input.action_press("look_left",.86)
		if tick == 245: Input.action_release("look_left")
		await process_frame
		if float(tick) in plan.get("entries",[]): capture("road"+str(tick))
	Input.action_release("move_forward")
	Input.action_release("look_left")
	for r in plan.get("sites",[]):
		var x = float(r[1])
		var z = float(r[2])
		var y = float(r[5]) if r.size()>=6 else stage.ground.height(x,z)
		var action = "look_up" if r[4]>0 else "look_down"
		for tick in range(1,84):
			await physics_frame
			if tick==1: p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(r[3])),Vector3(x,y,z)))
			if tick==6 and r[4]!=0: Input.action_press(action,.55)
			if tick==6+abs(r[4]) and r[4]!=0: Input.action_release(action)
			await process_frame
		capture(r[0])
		if plan.has("frames"):
			for t in range(int(plan.frames)*int(plan.stride)):
				await physics_frame
				if t==0: Input.action_press("look_right",float(plan.get("pan",.20)))
				await process_frame
				if t%int(plan.stride)==0: capture("%s%03d"%[r[0],t/int(plan.stride)])
			Input.action_release("look_right")
	print("FINISH ",id)
	quit()

func capture(label):
	var cam=stage.player.camera
	if root.get_camera_3d()!=cam or root.msaa_3d!=Viewport.MSAA_4X or not stage.get_node("Hud").visible:
		push_error("Camera, HUD or MSAA changed")
		quit(4)
		return
	print("VIEW ",JSON.stringify([id,label,str(cam.global_transform),cam.fov,str(stage.player.global_transform),stage.player.is_on_floor()]))
	for variant in plan.variants:
		for i in keys.size():
			RenderingServer.global_shader_parameter_set(prefix+keys[i],int(variant[1][i]))
		var dt = float(plan.get("stride", 0))/60. if variant == plan.variants[0] else 0.
		RenderingServer.force_draw(false,dt)
		var image=root.get_texture().get_image()
		if image.save_png(folder.path_join("%s-%s-%s.png"%[id,label,variant[0]]))!=OK:
			quit(5)
			return
