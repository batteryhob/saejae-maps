extends SceneTree
# Isolated motor tests. place() only at the start of each case.

# Floor pairs that end in an authored one-way drop, not a walkable ramp.
const DROPS := ["f_f11~f_f1", "f_f19~f_f1", "f_f17~f_p6"]

var w
var a
var journey
var held = {}
var logf
var footprints: FileAccess
var stone = ""
var lost = false
var failed = false
var select = ""

# External QA adapted from S1 tests/network.gd, with IDs derived from the runtime.
var count = 0
var mode
var field
var book
var schema
var by_id = {}
var original_anchors = {}
var pinned_start = Vector3.ZERO



func _initialize():
	call_deferred("go")


func tick(actions = {}):
	for k in held:
		if not actions.has(k):
			Input.action_release(k)
	for k in actions:
		Input.action_press(k, actions[k])
	held = actions
	await process_frame
	if stone != "" and journey.carried() != stone:
		lost = true


func record(d):

	count += 1
	d.mode = mode
	d.field = field
	d.carried = stone
	d.opened = OS.get_environment("CLOSED") != "yes"
	d.lost = lost
	if not d.ok:
		failed = true
	logf.store_line(JSON.stringify(d))
	logf.flush()
	print(d.id, " ", d.get("direction", ""), " ", d.ok, " ", d.get("why", ""))


func put(p, axis):
	await tick()
	a.place(Transform3D(Basis.looking_at(axis.normalized(), Vector3.UP), p))
	for k in 6:
		await tick()


func aim(delta):
	var fw = -root.get_camera_3d().global_basis.z
	var f = Vector2(fw.x, fw.z).normalized()
	var goal = Vector2(delta.x, delta.z).normalized()
	var x = f.cross(goal)
	var y = f.dot(goal)
	var input = {"run": 1.0}
	if abs(x) > 0.001:
		input["move_right" if x > 0 else "move_left"] = abs(x)
	if abs(y) > 0.001:
		input["move_forward" if y > 0 else "move_back"] = abs(y)
	return input


func walk(id, points, direction, emit=true):
	var delta = points[1] - points[0]
	delta.y = 0
	if delta.length() < 0.01:
		delta = Vector3.FORWARD
	# At overlaps, a declared height can sit above the physical merged floor.
	# Sample the spawn once. Keep all original targets throughout the walk.
	var spawn = points[0]
	if mode == "joins":
		var hit = w._floor_near(spawn, 1.0)
		if not hit.is_empty():
			spawn = hit.position
	await put(spawn, delta)
	var failure = ""
	var air = 0
	var reach = 0
	var path = 0.0
	var max_underfoot := 0.0
	var steep_at := Vector3.ZERO
	var n = 0
	var by_floor = {}
	var air_first = null
	var history: Array = []
	if footprints:
		var start_foot = a.global_position
		history.append([0,start_foot.x,start_foot.y,start_foot.z,a.is_on_floor()])
	for target in points:
		var attempts = 0
		while true:
			var prev = a.global_position
			var gap = target - prev
			if Vector2(gap.x, gap.z).length() <= 0.52 and abs(gap.y) < 2.0:
				break
			attempts += 1
			if attempts > 160:
				failure = "blocked"
				break
			await tick(aim(gap))
			n += 1
			if footprints:
				var foot = a.global_position
				history.append([n,foot.x,foot.y,foot.z,a.is_on_floor()])
			var span = a.global_position - prev
			path += span.length()
			if span.length() > 1.0:
				failure = "reset"
				break
			var pose = a.snapshot()
			if (n-1)%5 == 0 or mode == "joins":
				var pid = contact_id(pose.pos)
				by_floor[pid] = by_floor.get(pid,0)+1
			if not a.is_on_floor():
				if air_first == null:
					air_first = str(pose.pos)
				air += 1
			elif pose.state == "ground" and pose.slope > max_underfoot:
				max_underfoot = pose.slope
				steep_at = a.global_position
			if pose.state in ["climb", "mantle"]:
				failure = "wall"
				break
		if failure != "":
			break
		reach += 1
	var result={
			"id": id,
			"direction": direction,
			"ok": failure == "" and not lost,
			"why": failure,
			"hit": reach,
			"from": str(points[0]),
			"spawn": str(spawn),
			"start_offset_y": spawn.y - points[0].y,
			"sampled_floors": by_floor, "every_n_ticks": 1 if mode == "joins" else 5,
			"air_first": air_first,
			"samples": points.size(),
			"m": snapped(path, 0.01),
			"air": air,
			"max_underfoot": max_underfoot,
			"steep_at": str(steep_at),
			"ticks": n,
			"at": str(a.global_position),
			"goal": str(points[min(reach, points.size() - 1)])
	}
	if failure == "blocked":
		# Keep the failed trace. Distinguish a spring rock or cave entrance
		# at the end of a synthetic line from a blocked player route.
		var contacts := []
		for i in a.get_slide_collision_count():
			var slide = a.get_slide_collision(i)
			var body = slide.get_collider()
			var tag = body
			while tag is Node and not tag.has_meta(&"id"):
				tag = tag.get_parent()
			contacts.append({
				"id": str(tag.get_meta(&"id")) if tag is Node else "",
				"body": str(body.get_path()) if body is Node else "",
				"position": str(slide.get_position()),
				"normal": str(slide.get_normal()),
			})
		result.contacts = contacts
	if emit:
		record(result)
		if footprints:
			footprints.store_line(JSON.stringify({"id": id, "direction": direction, "points": history}))
	return result


func test_floor(row):
	var pts = []
	if row.get("kind") == "pad":
		var p = w.anchor(row.id)
		var r = INF
		for i in row.poly.size():
			var u = row.poly[i]
			var v = row.poly[i - 1]
			var at = Vector2(p.x, p.z)
			r = min(
				r,
				at.distance_to(
					Geometry2D.get_closest_point_to_segment(
						at, Vector2(u[0], u[1]), Vector2(v[0], v[1])
					)
				)
			)
		for axis in [Vector3.RIGHT, Vector3.FORWARD]:
			pts = []
			var dist = clamp(r * 0.68, 1.0, 12.0)
			var origin = p
			var direction = "EW" if axis.x else "NS"
			for i in range(-ceil(dist), ceil(dist) + 1):
				var pos = origin + axis * i
				pos.y = w.ground.height(pos.x, pos.z)
				pts.append(pos)
			await walk(row.id, pts, direction)

			pts.reverse()
			await walk(row.id, pts, "WE" if direction == "EW" else "SN")
		return
	if row.has("pts"):
		for q in w.ground.get_script().trace(row.pts, 1.0):
			pts.append(Vector3(q[0], q[1], q[2]))
	else:
		for k in 17:
			pts.append(row.from.lerp(row.to, k / 16.0))

	if mode=="floors" and field=="f" and row.id=="f_f9":
		await test_rock(row.id,pts)
		return
	if mode == "slope":
		for offset in [-1.0, -0.5, 0.5, 1.0]:
			var xx = []
			for i in pts.size():
				var dir = pts[min(i + 1, pts.size() - 1)] - pts[max(i - 1, 0)]
				var pp = pts[i] + Vector3(-dir.z, 0, dir.x).normalized() * offset
				var surface = w._floor_near(pp, 1.8)
				if not surface.is_empty():
					pp.y = surface.position.y
				xx.append(pp)
			await walk(row.id, xx, str(offset) + " +")
			xx.reverse()
			await walk(row.id, xx, str(offset) + " -")
	await walk(row.id, pts, "+")
	pts.reverse()
	await walk(row.id, pts, "-")


func go():

	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280,720)
	field = OS.get_environment("FIELD")
	mode = OS.get_environment("MODE")
	logf = FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
	if mode == "floors" and field in ["g","h","i"]:
		footprints = FileAccess.open(OS.get_environment("REPORT") + ".positions", FileAccess.WRITE)
	select = OS.get_environment("ONLY")
	journey = root.get_node("Journey")
	change_scene_to_file("res://maps/" + field + ".tscn")
	await process_frame
	while not current_scene:
		await process_frame
	w = current_scene
	if not w._open:
		await w.playable
	a = w.player

	pinned_start = a.global_position
	if w.data.map != field or journey.stage != int(OS.get_environment("STAGE")):
		push_error("Wrong map")
		quit(2)
		return
	for p in w.data.props:
		by_id[p.id] = p
		original_anchors[p.id] = w.anchor(p.id)
	for prop in w._folder("Props").get_children():
		if prop.row.kind in ["portal", "gate"]:
			prop.collision_layer = 0
	if OS.get_environment("CARRY") == "yes":
		for p in w.data.props:
			if p.kind == "stone":
				stone = p.id
				break
		if stone == "":
			push_error("Cannot carry, no local stone")
			quit(2)
			return
		journey.lift(stone)
	if OS.get_environment("CLOSED") != "yes":
		for link in w.data.links:
			journey.mark("opened",link.id)
	await tick()
	match mode:
		"joins":
			await junctions()
		"walls", "tops", "ledges":
			schema = load("res://src/schema.gd")
			book = schema._survey(w.data)
			for row in w.data.walls:
				if select != "" and not row.id in select.split(","):
					continue
				if mode == "walls":
					await test_wall(row)
				else:
					await test_rim(row)
		"straight":
			await straight()
		"floors", "slope":
			if mode == "slope" and select == "":
				select = steepest()
				# F-10 had a local motor snag away from the steepest authored line.
				if field == "f" and select != "f_f8":
					select += ",f_f8"
				# The old east approach could be climbed on its centreline
				# in one direction while the return failed along the edge.
				if field == "g" and select != "g_f4":
					select += ",g_f4"
			for row in w.data.floors + w.data.links:
				if select != "" and not row.id in select.split(","):
					continue
				if mode == "slope" and not row.has("pts"):
					continue
				await test_floor(row)
	await tick()
	logf.close()
	if footprints:
		footprints.close()
	print("QA_DONE ",field," ",mode," rows=",count)
	quit(1 if failed or not count else 0)


func steepest():
	var worst = -1.0
	var result = ""
	for row in w.data.floors:
		if not row.has("pts"):
			continue
		var prev = null
		for q in w.ground.get_script().trace(row.pts, 1.0):
			var at = Vector3(q[0], q[1], q[2])
			if prev != null:
				var dv = at - prev
				var slope = atan2(abs(dv.y),Vector2(dv.x,dv.z).length())
				if slope > worst:
					worst = slope
					result = row.id
			prev = at
	print("STEEPEST authored ",result," grade=",rad_to_deg(worst))
	return result


func test_wall(row):
	var wall = w.walls[row.id]
	for i in row.ways.size():
		var start = row.ways[i][0]
		var s = float(start.x) if start is Vector2 else 0.0
		for grip in row.relief:
			if grip.id == start:
				s = float(grip.u)
		var rise = 0.0
		var hits = 0
		var u = s
		var grasp = ""
		var foot
		var waist = ""
		for step in [0, -1, 1, -2, 2, -3, 3, -4, 4, -6, 6]:
			u = s + step
			if u < 0.7 or u > wall._reach[-2] - 0.7:
				continue
			var y = wall._level(wall._foot, u)
			var outer = wall._outward(u)
			var out = Vector3(outer.x, 0, outer.y)
			var pos = wall.point(u, y + 1.15) + out * 2.15
			pos.y = w.ground.height(pos.x, pos.z)
			if abs(pos.y - y) > 1.5:
				continue
			foot = pos
			await put(pos, -out)
			for k in 50:
				await tick()
			rise = 0.0
			hits = 0
			for j in 153:
				await tick({"move_forward": 1.0})
				var snap = a.snapshot()
				if snap.wall == row.id:
					rise = max(rise, snap.pos.y - pos.y)
					hits = 0
					for contact in snap.contacts:
						if contact.held:
							hits += 1
					grasp = snap.state
					waist = str(a.global_transform.affine_inverse() * a.carry_point().origin)
					if rise >= 3 and hits >= 3:
						break
			if rise >= 3 and hits >= 3:
				break
		var good = rise >= 3 and hits >= 3
		var belt_gap = a.carry_point().origin.distance_to(a._chest())
		if stone != "":
			good = good and abs(belt_gap - Vector3(-0.1, -0.3, 0.06).length()) < 0.015
		await tick({"dodge": 1.0})
		for k in 55:
			await tick()
		if stone != "":
			good = (
				good
				and (
					(a.global_transform.affine_inverse() * a.carry_point().origin).distance_to(
						Vector3(-0.3, 1, -0.2)
					)
					< 0.015
				)
			)
		record(
			{
				"id": row.id,
				"direction": i + 1,
				"ok": good and not lost,
				"first": str(start),
				"u": u,
				"requested": s,
				"rise": rise,
				"contacts": hits,
				"state": grasp,
				"foot": str(foot),
				"waist": waist,
				"after": a.snapshot().state,
				"hand": str(a.global_transform.affine_inverse() * a.carry_point().origin)
			}
		)


func junctions():
	var paths = {}
	var pads = {}
	var walls = {}
	var drawn = {}
	var pairs = {}
	for row in w.data.links:
		paths[row.id] = [row.from, row.to]
	for row in w.data.floors:
		if row.get("kind") == "pad":
			paths[row.id] = [w.anchor(row.id)]
			pads[row.id] = row.poly
		else:
			paths[row.id] = []
			for q in w.ground.get_script().trace(row.pts, 1.0):
				paths[row.id].append(Vector3(q[0], q[1], q[2]))
	for row in w.data.walls:
		walls[row.id] = row.line
	var props = {}
	for row in w.data.props:
		var p = original_anchors[row.id]
		props[row.id] = [p.x, p.y, p.z, row.kind]
	for id in paths:
		drawn[id] = []
		for p in paths[id]:
			drawn[id].append([p.x, p.y, p.z])
	var defs = w.data.routes.duplicate(true)
	for pair in OS.get_environment("EXTRA_JOINS").split(",",false):
		var pieces = pair.split("~")
		if pieces.size()!=2 or not (paths.has(pieces[0]) and paths.has(pieces[1])):
			push_error("Not a floor pair: " + pair)
			continue
		defs.append({"id":"qa_extra_"+pair,"via":[pieces[0], pieces[1]]})

	var omit = []
	for row in w.data.props:
		if row.pos is String:
			omit.append([row.id, "wall perch", row.pos])
			continue
		if row.kind in ["dummy", "target", "enemy"]:
			omit.append([row.id, "encounter"])
			continue
		var p = original_anchors[row.id]
		var closest = ""
		var gap = INF
		for key in drawn:
			for q in paths[key]:
				if p.distance_to(q) < gap:
					gap = p.distance_to(q)
					closest = key
		paths[row.id] = [p]
		defs.append({"id": "qa_" + row.id, "via": [closest, row.id]})
	var file = FileAccess.open(OS.get_environment("REPORT") + ".net", FileAccess.WRITE)
	file.store_line(
		JSON.stringify(

			{"routes": defs, "paths": drawn, "pads": pads, "walls": walls, "props": props, "excluded": omit}
		)
	)
	file.close()
	for row in defs:
		for i in range(1, row.via.size()):
			var fr = row.via[i - 1]
			var to = row.via[i]
			if not paths.has(fr) or not paths.has(to):
				continue
			if (not drawn.has(fr) or not drawn.has(to)) and not row.id.begins_with("qa_"):
				continue
			if pairs.has(to + "~" + fr) or pairs.has(fr + "~" + to):
				continue
			var id = fr + "~" + to
			pairs[id] = 1
			if select != "" and not id in select.split(","):
				continue
			var best = INF
			var first
			var second
			for p in paths[fr]:
				for q in paths[to]:
					var dist = p.distance_squared_to(q)
					if dist < best:
						best = dist
						first = p
						second = q
			if id in DROPS:
				await one_way(id,paths[fr][-8],second,paths[fr][-1],fr,to)
				continue
			if best < 0.81:
				# A shared endpoint alone proves no motion. Approach it from interior samples.
				var overlap = bridge_overlap(paths[fr], paths[to],first,second,fr,to,pads)
				if overlap.is_empty():
					record({"id": id,"ok": false,"why":"overlap","m":sqrt(best)})
					continue
				await walk(id,overlap,"+")
				overlap.reverse()
				await walk(id,overlap,"-")
				continue

			if by_id.has(to) and by_id[to].kind == "prayer":
				# 굴마다 방향이 다르므로 옆 암벽을 가로지르지 않고 입구를 통과한다.
				var bent = [first]
				var apron_from = interior(paths[fr],first,fr)
				if apron_from.distance_to(first)>0.6:
					bent.push_front(apron_from)
				for solid in w.data.solids:
					if solid.kind != "cave":
						continue
					var pose = solid.at[0]
					var outward = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(pose[3]))
					var mouth = w.anchor(solid.id) + outward * (solid.size.z * 0.5 + 1.0)
					mouth.y = w.ground.height(mouth.x, mouth.z)
					bent.append(mouth)
				bent.append(second)
				await walk(id, bent, "+")
				bent.reverse()
				await walk(id, bent, "-")
				continue
			var pts = []
			var before = interior(paths[fr],first,fr)
			var after = interior(paths[to],second,to)
			if before.distance_to(first) > 0.6:
				pts.append(before)
			var steps = ceili(sqrt(best))
			for n in steps + 1:
				var p = first.lerp(second, float(n) / steps)
				if n != 0 and n != steps:
					p.y = w.ground.height(p.x, p.z)
				pts.append(p)
			if after.distance_to(second) > 0.6:
				pts.append(after)
			await walk(id, pts, "+")
			pts.reverse()
			await walk(id, pts, "-")


func bridge_overlap(left, right, first, second, fr, to, pads):
	var before = interior(left,first,fr)
	var after = interior(right,second,to)
	if before.distance_to(first) < 0.6 and pads.has(fr):
		var heading = (first-after)*Vector3(1,0,1)
		if heading.length() < 0.5:
			heading = Vector3.RIGHT
		before = first + heading.normalized()*1.8
		before.y = w.ground.height(before.x,before.z)
	if after.distance_to(second) < 0.6 and pads.has(to):
		var heading = (second-before)*Vector3(1,0,1)
		if heading.length() < 0.5:
			heading = Vector3.LEFT
		after = second+heading.normalized()*1.8
		after.y = w.ground.height(after.x,after.z)
	if before.distance_to(first)<0.6 and after.distance_to(second)<0.6:
		return []
	var result = [before]
	for p in [first,second,after]:
		if result[-1].distance_to(p)>0.05:
			result.append(p)
	return result


func interior(path,spot,id):
	var i = path.find(spot)
	if i<0 or path.size()<2:
		return spot
	var dir = 1 if i < path.size()/2.0 else -1
	var current = spot
	var seen = 0
	while i+dir >=0 and i+dir < path.size() and spot.distance_to(current)<13.0:
		i+=dir
		current = path[i]
		if w.ground.floor_at(current.x,current.z) == id:
			seen+=1
		else:
			seen=0
		if seen >= 3 and spot.distance_to(current) >= 2.0:
			break
	return spot.move_toward(current,13.0)


func get_u(wall, p):
	var at = Vector2(p.x, p.z)
	var d = INF
	var u = 0.0
	for i in range(1, wall._knots.size()):
		var last = wall._knots[i - 1]
		var q = Geometry2D.get_closest_point_to_segment(at, last, wall._knots[i])
		if q.distance_to(at) < d:
			d = q.distance_to(at)
			u = wall._reach[i - 1] + q.distance_to(last)
	return u


func straight():
	var dests = {}
	for row in w.data.routes:
		if row.kind == "main":
			dests[row.via[-1]] = 1
	for p in w.data.props:
		if p.kind == "prayer":
			dests[p.id] = 1
	for id in dests:
		if select != "" and not id in select.split(","):
			continue
		var goal = w.anchor(id)
		for fix in [false, true]:
			await line_run(id, goal, fix)


func line_run(id, goal, correction):
	var start = pinned_start
	var dir = (goal-start) * Vector3(1,0,1)
	var span = dir.length()
	dir = dir.normalized()
	await put(start,dir)
	var trace = []
	var near = INF
	var last = a.global_position
	var worst_deviation = 0.0
	var path = 0.0
	var air = 0
	var n = 0
	var status = "timeout"
	var stale = 0
	var peak = 0.0
	var controls = {"move_forward":1.0, "run":1.0}
	var outside = 0
	var target = by_id.get(id,{})
	for k in range(ceili(span * 60 / 3.0) + 360):
		var prev = a.global_position
		if correction:
			controls = aim(goal-prev)
		await tick(controls)
		n += 1
		var d = a.global_position-prev
		if d.length() > 1:
			status = "reset"
			break
		path += d.length()
		var snap = a.snapshot()
		if not a.is_on_floor():
			air += 1
		elif snap.state == "ground":
			peak = max(peak, snap.slope)
		var dev = abs((a.global_position-start).dot(Vector3(-dir.z,0,dir.x)))
		worst_deviation = max(worst_deviation,dev)
		var gap = goal - a.global_position
		var left = gap.length()
		near = min(near, left)
		if k % 60 == 0:
			trace.append([k,str(a.global_position),snap.state,snap.slope])
			if w.ground.floor_at(a.global_position.x,a.global_position.z) == "":
				outside += 1
		# A hillside can steer the runner sideways without closing the gap.
		if last.distance_to(a.global_position) > 0.25:
			last = a.global_position
			stale = 0
		else:
			stale += 1
		var local_gap = gap.rotated(Vector3.UP, -deg_to_rad(target.get("yaw", 0.0)))
		if left < 1.5 or (target.get("kind") in ["portal","gate"] and abs(local_gap.y)<2 and abs(local_gap.z)<2 and abs(local_gap.x)<target.w*0.5):
			status = "reached"
			break
		if snap.state in ["climb","mantle"]:
			status = "forced_climb"
			break
		if stale > 180:
			status = "stalled"
			break
	var ok = not lost and status in ["forced_climb","stalled","reset"]
	record({"id": id, "ok": ok, "direction": "steer" if correction else "straight", "why": status,
		"m":path, "straight_m":span, "y":goal.y-start.y,"remaining":near, "deviation":worst_deviation,
		"max_underfoot":peak, "ticks":n,"air":air, "at":str(a.global_position), "from":str(start),
		"to":str(goal), "off_floor_samples":outside, "sample_every_60":trace})


func test_rim(row):
	var wall = w.walls[row.id]
	var attempts = []
	var landed = []
	var required = []
	var thorough = OS.get_environment("ALL_WAYS") == "yes"
	for i in row.ways.size():
		var route = schema._way(book,row,row.ways[i])
		if route.wrong != "":
			push_error(route.wrong)
			break
		if mode != "ledges" and not route.rim:
			continue
		required.append(i+1)
		for off in OS.get_environment("OFFSETS").split(","):
			var result = await pilot(row,wall,route.spots,float(off),route.rim)
			result.way = i + 1
			attempts.append(result)
			if result.landed:
				landed.append(i+1)
				break
		if mode != "ledges" and not thorough and not landed.is_empty():
			break
	var ok = not landed.is_empty() and landed==required
	record({"id":row.id,"ok":ok and not lost,"attempts":attempts,"tested":required,"landed":landed,
			"all_ways":thorough, "why": "landed" if ok else "pilot failed"})


func pilot(row,wall,spots,offset,rim=true):
	var u = spots[0].x + offset
	var result = {"initial":u, "landed":false,"offset":offset,"why":"bad approach"}
	if u < 0.7 or u > wall._reach[-2] - 0.7:
		return result
	var y = wall._level(wall._foot,u)
	var edge = wall._outward(u)
	var out = Vector3(edge.x,0,edge.y)
	var pos = wall.point(u, y + 1.15) + out * 2.15
	pos.y = w.ground.height(pos.x,pos.z)
	if abs(pos.y-y) > 1.5:
		return result
	await put(pos,-out)
	for k in 170:
		if a.snapshot().stamina >= 99.95:
			break
		await tick()
	var next = 1
	var waiting = 0
	var high = pos.y
	var min_stamina = 100.0
	var rested = pos.y
	var resets = []
	var stale = 0
	var beats = 0
	var caught = false
	var why = "timeout"
	var best = INF
	for j in 9000:
		var s = a.snapshot()
		var q = get_u(wall,s.pos)
		var cmd = {"move_forward":1.0}
		if waiting > 0:
			cmd = {}
			waiting -= 1
		elif s.state == "climb":
			while next+1 < spots.size() and s.pos.y >= spots[next].y-0.18:
				next += 1
				best = INF
			var goal = spots[next]
			var du = goal.x - q
			var dy = goal.y - s.pos.y
			var dist = Vector2(du,dy).length()
			if dist < best - 0.1:
				best = dist
				stale = 0
			# Traverse low-angle ledges first. Raising the stick too early stalls at the side of the lip.
			var reach=goal-spots[next-1]
			if field=="f" and abs(reach.x)>=14 and reach.y<7:
				if abs(du)>0.5:
					cmd={"move_forward":0.11,"move_right" if du > 0 else "move_left":0.994}
			elif abs(du)>0.42:
				var side = clamp(abs(du)/max(0.1,dy-0.75),0.2,6.0)
				cmd = {"move_forward":min(1.0,1.0/side),"move_right" if du > 0 else "move_left":min(1.0,side)}
		await tick(cmd)
		beats += 1
		var snap = a.snapshot()
		min_stamina = min(min_stamina, snap.stamina)
		if snap.wall == row.id:
			caught = true
		if snap.pos.y > high+0.08:
			high = snap.pos.y
			stale = 0
		elif waiting == 0:
			stale += 1
		if OS.get_environment("DEBUGTOP")=="yes" and j%45==0:
			print(row.id," tick=",j," u=",q," pos=",snap.pos," state=",snap.state," target=",spots[next]," stamina=",snap.stamina)
		var target_y = wall._level(wall._rim,q) if rim else spots[-1].y
		if caught and snap.state == "ground" and snap.pos.y > target_y-1.5:
			for settle in 15:
				await tick()
			var after = a.snapshot()
			result.landed = after.state == "ground" and a.is_on_floor() and after.pos.y >= (wall._level(wall._rim,q) if rim else target_y)-1.5
			if mode == "ledges":
				# A summit alone does not demonstrate that the declared rests work.
				var observed = resets.duplicate()
				observed.append([j,get_u(wall,after.pos),after.pos.y])
				var missed = []
				for index in range(1,spots.size()-int(rim)):
					var goal = spots[index]
					var half = 0.0
					for feature in row.relief:
						if feature.kind in ["cone","fan"] and feature.u == goal.x and feature.y == goal.y:
							half = feature.half
					var found = false
					for sample in observed:
						if abs(sample[1]-goal.x) <= half and abs(sample[2]-goal.y) < 0.8:
							found = true
							break
					if not found:
						missed.append(str(goal))
				result.missed = missed
				result.rim = rim
				result.landed = result.landed and missed.is_empty()
			why = "landed" if result.landed else ("missed rest" if result.get("missed", []) else "unstable landing")
			break
		if snap.state == "ground" and caught and waiting == 0 and snap.pos.y > rested+3:
			rested = snap.pos.y
			resets.append([j,q,rested])
			waiting = 162
		if stale>180 or (snap.state == "air" and caught) or snap.pos.distance_to(s.pos)>2:
			why = "stalled" if stale>180 else ("fell" if snap.state == "air" else "reset")
			break
	result.merge({"why":why, "rise":high-pos.y, "stamina_low":min_stamina,
		"pos":str(a.global_position), "initial_pos":str(pos), "caught":caught, "rest":resets,
		"u":get_u(wall,a.global_position), "ticks":beats,"target":str(spots[next])}, true)
	return result

func contact_id(p):
	# A bridge and the river beneath it share XZ coordinates. Prefer the actual
	# collision under the feet, not the terrain label on the river bed.
	if not w.data.links.is_empty():
		var hit=w._floor_near(p,0.5)
		if not hit.is_empty():
			var body=hit.collider
			if body.has_meta("kind") and body.get_meta("kind")=="link":
				return body.get_meta("id")
	return w.ground.floor_at(p.x,p.z)


# Pairs in DROPS end at a one-way drop, not a walkable ramp.
# Test the downward traversal and two separate negative controls. Neither an
# arbitrary stall nor a respawn is accepted as evidence that the cliff worked.
# The way up must also stay 1 m or more below the lip the whole time.
func one_way(id,high,low,tip,upper,lower):
	var fall=await test_drop(high,low,tip,"drop",upper,lower)
	fall.merge({"id":id,"one_way":"down","direction":"+"})
	record(fall)
	var run=await test_drop(low,high,tip,"run",upper,lower)
	var jump=await test_drop(low,high,tip,"jump",upper,lower)
	var ok=run.ok and jump.ok
	record({"id":id,"one_way":"blocked_up","direction":"-","ok":ok,
		"why":"both approaches stopped below lip" if ok else "inspect attempted ascent",
		"sampled_floors":run.sampled_floors,"m":run.m+jump.m,"air":run.air+jump.air,
		"attempts":[run,jump]})


func test_drop(start,target,tip,trial,upper,lower):
	var up=trial!="drop"
	start.y=w.ground.height(start.x,start.z)
	target.y=w.ground.height(target.x,target.z)
	var axis=(target-start)*Vector3(1,0,1)
	await put(start,axis)
	var air=0
	var samples={}
	var ticks=0
	var reset=false
	var reached=false
	var climbed=false
	var highest=start.y
	var min_horizontal=INF
	var first_air=null
	var land=null
	var length=0.0
	for i in 470:
		var old=a.global_position
		var cmd=aim(target-old)
		if trial=="jump" and i%47==20:
			cmd["jump"]=1.0
		await tick(cmd)
		ticks+=1
		var s=a.snapshot()
		var delta=s.pos.distance_to(old)
		if delta>1:
			reset=true
			break
		length+=delta
		highest=maxf(highest,s.pos.y)
		min_horizontal=minf(min_horizontal,((s.pos-tip)*Vector3(1,0,1)).length())
		if a.is_on_floor():
			var floor_id=contact_id(s.pos)
			samples[floor_id]=samples.get(floor_id,0)+1
			if air>0 and land==null:
				land=str(s.pos)
			if floor_id==upper and s.pos.y>=tip.y-1:
				climbed=true
			if s.pos.distance_to(target)<0.6:
				reached=true
				break
		else:
			if air==0:
				first_air=str(s.pos)
			air+=1
	var settled=0
	for j in 35:
		await tick()
		if j>=25 and a.is_on_floor():
			settled+=1
	var after=a.snapshot()
	var endpoint=contact_id(after.pos)
	var success=false
	if up:
		success=not reached and not climbed and samples.has(lower) and endpoint==lower and settled==10
		success=success and highest<tip.y-1.0
		success=success and min_horizontal<((start-tip)*Vector3(1,0,1)).length()-2.0
	else:
		success=reached and settled==10 and endpoint==lower and air>0 and tip.y-after.pos.y>5.0
		success=success and samples.has(lower) and samples.has(upper)
	var result={"ok":success and not reset and not lost,"trial":trial,"air":air,"air_first":first_air,"land":land,
		"reached":reached,"touched_upper":climbed,"reset":reset,"max_y":highest,"near_tip_m":min_horizontal,
		"tip":str(tip),"start":str(start),"goal":str(target),"settled":settled,"at":str(after.pos),"end_floor":endpoint,
		"sampled_floors":samples,"m":length,"ticks":ticks}
	if up:
		result["recovery"]=await recover(start,lower)
	return result


# Record only. The verdict above is already fixed at tick 35 and this never feeds "ok".
# Keep waiting where the ascent ended, then walk back with the stick from that same pose, no
# placement, until the declared lower floor holds the feet for ten consecutive ticks.
func recover(home,lower):
	var still=0
	for j in 25:
		await tick()
		still=still+1 if a.is_on_floor() else 0
	var from=a.snapshot()
	var steps=0
	var length=0.0
	var air=0
	var held_on=0
	var first=null
	var climb=false
	for j in 240:
		var old=a.global_position
		await tick(aim(home-old))
		steps+=1
		length+=a.global_position.distance_to(old)
		climb=climb or a.snapshot().state in ["climb","mantle"]
		if not a.is_on_floor():
			air+=1
			held_on=0
			continue
		if contact_id(a.global_position)!=lower:
			held_on=0
			continue
		if first==null:
			first=str(a.global_position)
		held_on+=1
		if held_on==10:
			break
	await tick()
	return {"waited":60,"settled_after_wait":still,"from":str(from.pos),"from_floor":contact_id(from.pos),
		"back":held_on==10 and not climb and not lost,"ticks":steps,"m":length,"air":air,"first_on_floor":first,
		"at":str(a.global_position),"at_floor":contact_id(a.global_position)}

# F-11 puts the hiding boulder across the stream centreline. Keep both
# centreline failures as collision controls and test the actual Carry 2 line.
func test_rock(id,center):
	var detour=[center[0]]
	for x in [-54.0,-58.5,-62.0]:
		detour.append(Vector3(x,w.ground.height(x,-362),-362))
	for p in center:
		if p.x<=-65.4:
			detour.append(p)
	for direction in ["+","-"]:
		var direct=await walk(id,center,direction,false)
		var origin=a.global_position+Vector3.UP*0.65
		var hit=w._ray(origin,Vector3(-58.5,origin.y,-358))
		var blocker=""
		if not hit.is_empty():
			blocker=hit.collider.get_meta("id","")
		var near=not hit.is_empty() and origin.distance_to(hit.position)<1.5
		direct["obstacle"]=blocker
		direct["hit_position"]=str(hit.position) if not hit.is_empty() else ""
		var control_ok=direct.why=="blocked" and blocker=="f_rock3" and near and direct.air==0
		var result=await walk(id,detour,direction,false)
		result["centerline"]=direct
		result["expected_block"]=control_ok
		result["via"]="north of f_rock3, z=-362"
		if not control_ok:
			result["ok"]=false
			result["why"]="incorrect centreline control "+direct.why+" "+blocker
		record(result)
		center.reverse()
		detour.reverse()
