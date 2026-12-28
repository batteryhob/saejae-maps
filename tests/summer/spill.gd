extends "res://tests/spring/qa-ground/segments.gd"
## Follow the lip in both directions. Never teleport between descent and return.
const GULLIES = {
	"g": [Vector2(-33,278),Vector2(-33,303)],
	"h": [Vector2(-36,308),Vector2(-36,331)],
	"i": [Vector2(57,233),Vector2(57,252)],
}

func go():
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280,720)
	var args = OS.get_cmdline_user_args()
	field = args[0]
	journey = root.get_node("Journey")
	change_scene_to_file("res://maps/" + field + ".tscn")
	await scene_changed
	w = current_scene
	if not w._open:
		await w.playable
	a = w.player
	var line = GULLIES[field]
	var start = Vector3(line[0].x,w.ground.height(line[0].x,line[0].y)+0.1,line[0].y)
	var rows = []
	var probe = args.size() > 2 and args[2] == "lanes"
	var lanes = [0,2.5,-2.5,3.5,-3.5,1.8,-1.8,4.5,-4.5,6.0,-6.0]
	for n in range(lanes.size() if probe else 10):
		await put(start, Vector3.BACK)
		for t in 45:
			await tick()
		var dx = [0,-1.2,1.2,-2.5,2.5][n%5]
		if probe:
			dx = 0.0
		var jump = (field == "g") if probe else n>=5
		var out = {"return_side":lanes[n] if probe else dx,"side":dx,"jump":jump,"first":vec(a.global_position),"floor":a.is_on_floor(),"down":true,"trace":[]}
		var high = start.z
		var crest = -INF
		var last = a.global_position
		var reset = false
		for leg in [1,0]:
			var p = line[leg]
			var low = Vector2(p.x+(lanes[n] if probe and leg==0 else dx),p.y)
			for t in (360 if leg == 1 else 480):
				var direction = Vector3(low.x - a.global_position.x,0,low.y - a.global_position.z)
				if direction.length() < 0.6:
					break
				var ctrl = aim(direction)
				if (jump or leg==0) and t%40 == 19:
					ctrl["jump"] = 1.0
				await tick(ctrl)
				if t%60 == 0:
					out.trace.append(vec(a.global_position))
				if last.distance_to(a.global_position)>2:
					reset = true
				last = a.global_position
				if leg==1:
					high = max(high,a.global_position.z)
				else:
					crest = max(crest,a.global_position.y)
			for f in 45:
				await tick()
			if leg == 1:
				out.low = vec(a.global_position)
				out.safe = vec(a.snapshot().safe)
				out.down = high > p.y-5
		out.final = vec(a.global_position)
		out.highest_z = high
		out.crest_y = crest
		out.reset = reset
		out.back = a.global_position.z <= start.z+3 and a.is_on_floor() and abs(a.global_position.y-start.y)<1.9
		rows.append(out)
		print(n," ",out.down," ",out.low," ",out.back," ",out.final)
	FileAccess.open(args[1],FileAccess.WRITE).store_string(JSON.stringify(rows,"  ",true)+"\n")
	quit()

func vec(p: Vector3):
	return [snappedf(p.x,0.01),snappedf(p.y,0.01),snappedf(p.z,0.01)]
