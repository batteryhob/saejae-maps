extends "res://tests/ridge/nook.gd"
## Follow the old entry from i_f12 to the inland hollow and try to run back.

func _start() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	var args: Dictionary = JSON.parse_string(OS.get_environment("NOOK"))
	change_scene_to_file("res://maps/%s.tscn" % args.field)
	await process_frame
	while not current_scene:
		await process_frame
	var level = current_scene
	if not level._open:
		await level.playable
	player = level.player
	await physics_frame
	var goal := Vector2(167.2,-5.2)
	var pos:Vector3=await _rest(_top(level,153,-21)+Vector3.UP*0.1,50)
	var checks:=[]
	var report:={"origin":_vec(pos),"floor":level.ground.floor_at(pos.x,pos.z),"steps":checks,"returned":false}
	var stream:=Vector2(170.22,2.36)
	var points:=[Vector2(154,-10),Vector2(154,3),stream,goal,stream,Vector2(154,3),Vector2(154,-10),Vector2(153,-21)]
	for n in points.size():
		var target:Vector2=points[n]
		var first:=_vec(player.global_position)
		var walk_ticks:=0
		var reached:=false
		for i in 420:
			pos=player.global_position
			var diff:=target-Vector2(pos.x,pos.z)
			if diff.length()<0.45:
				reached=true
				break
			var a:=_run(diff.normalized(),i)
			a.erase("jump")
			await _press(a)
			walk_ticks+=1
		if n==3 or n==points.size()-1 or not reached:
			for k in 70:await _press({})
		pos=player.global_position
		var delta:=target.distance_to(Vector2(pos.x,pos.z))
		var step:={"index":n,"target":[target.x,target.y],"from":first,"pos":_vec(pos),"floor":level.ground.floor_at(pos.x,pos.z),"grounded":player.is_on_floor(),"horizontal_error":delta,"ticks":walk_ticks,"reached":reached}
		checks.append(step)
		print("RETURN ",step)
		if not reached:break
		if n==3 and (not player.is_on_floor() or delta>1.0):break
		if n==points.size()-1:report.returned=step.floor==report.floor and step.grounded and delta<=1.0
	FileAccess.open(OS.get_environment("NOOK_OUT"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	quit(0 if report.returned else 1)
