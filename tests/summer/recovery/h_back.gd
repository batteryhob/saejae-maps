extends "res://tests/spring/qa-ground/segments.gd"
var rt
var at_tick
var fh
var trace_all = false
var logfid

func vec(p: Vector3):
	return [snappedf(p.x,0.001),snappedf(p.y,0.001),snappedf(p.z,0.001)]

func xz(v:Vector3):
	return Vector2(v.x,v.z)

func sample():
	var p = a.global_position
	return {"t":at_tick,"p":vec(p),"floor":contact_id(p),"ground":a.is_on_floor(),"safe":vec(a.snapshot().safe),"state":a.snapshot().state}

func watch(cmd={}):
	var last = a.global_position
	await tick(cmd)
	at_tick += 1
	var d = a.global_position.distance_to(last)
	rt.max_step = max(rt.max_step,d)
	rt.m += d
	if not a.is_on_floor():
		rt.air+=1
	if cmd.has("jump"):
		rt.jump.append(sample())
	if d>1:
		rt.resets.append(sample())
	if trace_all:
		logfid.store_line(JSON.stringify([rt.id,at_tick,cmd,vec(a.global_position),a.is_on_floor(),contact_id(a.global_position)]))
	if at_tick%30==0:
		rt.steps.append(sample())

func encounter(at,params):
	var p = Vector2(at[0],at[1])
	var limit = int(params.get("limit",400))
	var start_t = at_tick
	var jump = int(params.get("jump",0))
	var phase = int(params.get("phase",10))
	var gap = 100.0
	for n in limit:
		var step_axis = p-xz(a.global_position)
		gap = step_axis.length()
		if gap <= 0.26:
			break
		var cmd=aim(Vector3(step_axis.x,0,step_axis.y))
		if jump>0 and n%jump==phase:
			cmd.jump=1.0
		if params.has("jumps") and n in params.jumps:
			cmd.jump=1.0
		await watch(cmd)
		if rt.resets.size()>0:
			break
	var end = sample()
	end.target=at
	end.gap=gap
	end.ticks=at_tick-start_t
	if params.get("hold",0)>0:
		for n in int(params.hold):
			await watch()
		end.held=sample()
	rt.stops.append(end)
	return gap<0.55 and rt.resets.is_empty()

func go():
	RenderingServer.render_loop_enabled=false
	var args=OS.get_cmdline_user_args()
	field="h"
	journey=root.get_node("Journey")
	change_scene_to_file("res://maps/h.tscn")
	await scene_changed
	w=current_scene
	if not w._open:
		await w.playable
	a=w.player
	trace_all=args.size()>2 and args[2]=="all"
	if trace_all:
		logfid=FileAccess.open(args[1]+".ticks",FileAccess.WRITE)
	fh=FileAccess.open(args[1],FileAccess.WRITE)
	var entries=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for cfg in entries:
		var p = Vector3(cfg.start[0],0,cfg.start[1])
		p.y=w.ground.height(p.x,p.z)+0.1
		var axis=Vector3(cfg.legs[0].to[0]-p.x,0,cfg.legs[0].to[1]-p.z)
		await put(p,axis)
		for n in 45:
			await tick()
		at_tick=0
		rt={"id":cfg.id,"first":sample(),"stops":[],"steps":[],"air":0,"max_step":0.0,"m":0.0,"jump":[],"resets":[]}
		for leg in cfg.legs:
			var ok=await encounter(leg.to,leg)
			if not ok:
				break
		for n in 45:
			await watch()
		rt.final=sample()
		rt.ok=rt.stops.size()==cfg.legs.size() and rt.stops[-1].gap<0.55 and rt.resets.is_empty() and rt.final.ground and rt.final.floor in ["h_f3","h_f23","h_f2","h_p1","h_f4","h_f1"]
		print(rt.id," ",rt.ok," legs ",rt.stops.size()," end ",rt.final.p," ",rt.final.floor," air ",rt.air," maxstep ",rt.max_step)
		fh.store_line(JSON.stringify(rt))
		fh.flush()
	fh.close()
	if trace_all:
		logfid.close()
	quit()
