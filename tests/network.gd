extends SceneTree
# Isolated motor tests. place() only at the start of each case.
var w
var a
var journey
var held = {}
var logf
var stone = ""
var lost = false
var failed = false
var select = ""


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


func walk(id, points, direction):
	var delta = points[1] - points[0]
	delta.y = 0
	if delta.length() < 0.01:
		delta = Vector3.FORWARD
	await put(points[0], delta)
	var failure = ""
	var air = 0
	var reach = 0
	var path = 0.0
	var max_underfoot := 0.0
	var steep_at := Vector3.ZERO
	var n = 0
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
			var span = a.global_position - prev
			path += span.length()
			if span.length() > 1.0:
				failure = "reset"
				break
			var pose = a.snapshot()
			if not a.is_on_floor():
				air += 1
			elif pose.slope > max_underfoot:
				max_underfoot = pose.slope
				steep_at = a.global_position
			if pose.state in ["climb", "mantle"]:
				failure = "wall"
				break
		if failure != "":
			break
		reach += 1
	record(
		{
			"id": id,
			"direction": direction,
			"ok": failure == "" and not lost,
			"why": failure,
			"hit": reach,
			"samples": points.size(),
			"m": snapped(path, 0.01),
			"air": air,
			"max_underfoot": max_underfoot,
			"steep_at": str(steep_at),
			"ticks": n,
			"at": str(a.global_position),
			"goal": str(points[min(reach, points.size() - 1)])
		}
	)


func test_floor(row):
	var pts = []
	if "fang_" in row.id:
		return  # skyline only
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
			if row.id == "b_p20" and axis == Vector3.FORWARD:
				# The centre transect crosses the solid cave side. Check it is
				# still solid, then traverse the same span on the open apron.
				var ray = PhysicsRayQueryParameters3D.create(
					p + Vector3.UP - axis * 3, p + Vector3.UP + axis * 3, 1
				)
				var hit = w.get_world_3d().direct_space_state.intersect_ray(ray)
				var body = hit.get("collider")
				var cave = w.piece("b_cave")
				if not body or not (body == cave or cave.is_ancestor_of(body)):
					push_error("Missing b_cave side at b_p20")
					failed = true
				origin += Vector3.LEFT * 2.5
				direction = "NS west 2.5m"
			for i in range(-ceil(dist), ceil(dist) + 1):
				var pos = origin + axis * i
				pos.y = w.ground.height(pos.x, pos.z)
				pts.append(pos)
			await walk(row.id, pts, direction)
			if direction == "NS west 2.5m":
				pts.reverse()
				await walk(row.id, pts, "SN west 2.5m")
		return
	if row.has("pts"):
		for q in w.ground.get_script().trace(row.pts, 1.0):
			pts.append(Vector3(q[0], q[1], q[2]))
	else:
		if OS.get_environment("CLOSED") != "yes":
			journey.mark("opened", row.id)
		for k in 17:
			pts.append(row.from.lerp(row.to, k / 16.0))
	# 오르막 진행 방향에서 본 횡방향 거리다. 음수는 왼쪽, 양수는 오른쪽이다.
	var slope_case: bool = row.id == "b_f20" and OS.get_environment("MODE") == "slope"
	if row.id == "c_f6" or slope_case:
		var offsets := [-1.0, -0.5, 0.5, 1.0] if slope_case else [-1.4, -0.75, 0.75, 1.4]
		for offset in offsets:
			var xx = []
			for i in pts.size():
				var dir = pts[min(i + 1, pts.size() - 1)] - pts[max(i - 1, 0)]
				var pp = pts[i] + Vector3(-dir.z, 0, dir.x).normalized() * offset
				pp.y = w.ground.height(pp.x, pp.z)
				xx.append(pp)
			if slope_case:
				await walk(row.id, xx, str(offset) + " ascent")
				xx.reverse()
				await walk(row.id, xx, str(offset) + " descent")
			else:
				await walk(row.id, xx, str(offset))
	await walk(row.id, pts, "+")
	pts.reverse()
	await walk(row.id, pts, "-")


func go():
	var field = OS.get_environment("FIELD")
	logf = FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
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
	for prop in w._folder("Props").get_children():
		if prop.row.kind == "portal":
			prop.collision_layer = 0
	if OS.get_environment("CARRY") == "yes":
		stone = field + "_stone1"
		journey.lift(stone)
	if OS.get_environment("MODE") == "joins":
		await junctions()
		logf.close()
		quit(1 if failed else 0)
		return
	if OS.get_environment("MODE") == "tops":
		for row in w.data.walls:
			if select == "" or row.id in select.split(","):
				await test_rim(row)
		logf.close()
		quit(1 if failed else 0)
		return
	if OS.get_environment("MODE") == "walls":
		for row in w.data.walls:
			if select == "" or row.id in select.split(","):
				await test_wall(row)
		logf.close()
		quit(1 if failed else 0)
		return
	if OS.get_environment("MODE") == "opened":
		journey.mark("opened", "a_l1")
	for row in w.data.floors + w.data.links:
		if select != "" and not row.id in select.split(","):
			continue
		await test_floor(row)
	await tick()
	logf.close()
	quit(1 if failed else 0)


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
		if OS.get_environment("CLOSED") != "yes":
			journey.mark("opened", row.id)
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
		var p = w.anchor(row.id)
		props[row.id] = [p.x, p.y, p.z, row.kind]
	for id in paths:
		drawn[id] = []
		for p in paths[id]:
			drawn[id].append([p.x, p.y, p.z])
	var defs = w.data.routes.duplicate(true)
	if paths.has("b_p18"):
		defs.append({"id": "qa_outcrop", "via": ["b_f2", "b_p18"]})
	if paths.has("b_p19"):
		defs.append({"id": "qa_apron", "via": ["b_p4", "b_p19", "b_f8"]})
	if paths.has("c_p6"):
		defs.append({"id": "qa_shoulder", "via": ["c_p6", "c_f7"]})
	for row in w.data.props:
		if (
			row.kind not in ["loot", "stone", "fox", "prayer", "plinth", "fire", "npc", "lever"]
			or row.pos is String
		):
			continue
		var p = w.anchor(row.id)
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
			{"routes": defs, "paths": drawn, "pads": pads, "walls": walls, "props": props}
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
			if best < 0.24:
				record({"id": id, "ok": true, "why": "overlap", "m": sqrt(best)})
				continue
			if to.ends_with("_prayer"):
				# 굴마다 방향이 다르므로 옆 암벽을 가로지르지 않고 입구를 통과한다.
				var bent = [first]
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
			if to == "c_loot3":
				continue  # Reached from c_w5, not via a path through the wall.
			if id == "b_f8~b_p4":
				var bent = [
					first,
					Vector3(64, 47, -384),
					Vector3(65, 46.6, -390),
					Vector3(73, 45, -400),
					second
				]
				await walk(id + "~bend", bent, "+")
				bent.reverse()
				await walk(id + "~bend", bent, "-")
			if id == "a_f8~a_f3":
				if OS.get_environment("CLOSED") == "yes":
					await walk(id, [first, second], "down")
				continue
			if id == "a_l1~a_f3":
				second = Vector3(-216, 1.8, -8)
				var tip = Vector3(-214.3, 1.5, -15.4)
				tip.y = w.ground.height(tip.x, tip.z)
				await walk(id, [first, tip, second], "+")
				await walk(id, [second, tip, first], "-")
				continue
			var pts = []
			var steps = ceili(sqrt(best))
			for n in steps + 1:
				var p = first.lerp(second, float(n) / steps)
				if n != 0 and n != steps:
					p.y = w.ground.height(p.x, p.z)
				pts.append(p)
			await walk(id, pts, "+")
			pts.reverse()
			await walk(id, pts, "-")


func test_rim(row):
	var wall = w.walls[row.id]
	var best = 0.0
	var best_u = 0.0
	var landed = false
	# Five long climbs are covered from spawn by tests/plans instead.
	var starts = {
		"a_w4": 5.0,
		"a_w5": 5.5,
		"a_w6": 13.0,
		"b_w2": 6.5,
		"b_w3": 28.5,
		"b_w4": 33.0,
		"b_w5": 12.0,
		"b_w6": 8.0,
		"b_w7": 20.0,
		"c_w0": 11.0,
		"c_w2": 30.0,
		"c_w3": 9.0,
		"c_w4": 14.0,
		"c_w5": 25.0,
		"c_w6": 6.0
	}
	if not starts.has(row.id):
		return
	var us = [starts[row.id]]
	for u in us:
		var y = wall._level(wall._foot, u)
		var outer = wall._outward(u)
		var out = Vector3(outer.x, 0, outer.y)
		var pos = wall.point(u, y + 1.15) + out * 2.15
		pos.y = w.ground.height(pos.x, pos.z)
		if abs(pos.y - y) > 1.5:
			continue
		await put(pos, -out)
		for k in 170:
			if a.snapshot().stamina >= 99.95:
				break
			await tick()
		var gain = 0.0
		var caught = false
		var stuck = 0
		var high = pos.y
		var topped = pos.y
		var waiting = 0
		for j in 3700:
			var btn = {"move_forward": 1.0}
			if waiting > 0:
				btn = {}
				waiting -= 1
			if (
				row.id == "c_w2"
				and u < 20
				and a.global_position.y > 67
				and a.global_position.y < 85
				and a.global_position.z > -270
				and a.snapshot().state == "climb"
			):
				btn = {"move_forward": 0.83, "move_right": 1.0}
			if (
				row.id == "c_w2"
				and u >= 26
				and a.global_position.y > 79
				and a.global_position.y < 94
				and a.global_position.z > -270
				and a.snapshot().state == "climb"
			):
				btn = {"move_forward": 0.84, "move_right": 1.0}
			if (
				row.id == "c_w4"
				and a.snapshot().state == "climb"
				and a.global_position.y > 79
				and a.global_position.y < 93
			):
				if a.global_position.z > -278:
					btn = {"move_forward": 0.23, "move_right": 1.0}
				elif a.global_position.z < -282:
					btn = {"move_forward": 0.18, "move_left": 1.0}
			if (
				row.id in ["a_w4", "a_w5", "a_w6", "b_w2", "b_w4", "b_w5", "b_w7"]
				and a.snapshot().state == "climb"
			):
				btn = lateral(row.id, get_u(wall, a.global_position), a.global_position.y, u)
			await tick(btn)
			var snap = a.snapshot()
			if OS.get_environment("DEBUGTOP") == "yes" and j % 45 == 0:
				print(
					row.id,
					" u",
					u,
					" ",
					j,
					" ",
					snapped(get_u(wall, snap.pos), 0.1),
					" ",
					snap.pos,
					" ",
					snap.state,
					" ",
					int(snap.stamina)
				)
			if (
				snap.state == "ground"
				and caught
				and waiting <= 0
				and snap.pos.y > pos.y + 3
				and snap.pos.y > topped + 3
				and snap.pos.y < wall._level(wall._rim, u) - 1.5
			):
				topped = snap.pos.y
				waiting = 162
			if waiting > 0:
				stuck = 0
				continue
			if snap.wall == row.id:
				caught = true
			if snap.pos.y > high + 0.08:
				high = snap.pos.y
				stuck = 0
			else:
				stuck += 1
			if stuck > 150:
				break
			if snap.state == "air" and caught:
				break
			gain = max(gain, snap.pos.y - pos.y)
			if caught and snap.state == "ground" and snap.pos.y > wall._level(wall._rim, u) - 1.5:
				landed = true
				break
		if gain > best:
			best = gain
			best_u = u
		if landed:
			if row.id == "c_w5":
				var to = w.anchor("c_loot3")
				await walk("c_loot3", [a.global_position, to], "+")
			break
	record(
		{
			"id": row.id,
			"ok": landed and not lost,
			"rise": best,
			"u": best_u,
			"at": str(a.global_position)
		}
	)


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


func lateral(id, u, y, start):
	var target = u
	var k = 0.23
	match id:
		"a_w5":
			if y >= 6.28:
				target = 14.1
				k = 0.06
		"a_w6":
			if y >= 12.0:
				target = 7.1
				k = 0.41
		"a_w4":
			if y >= 83.4:
				target = 11.8 if start < 15 else 15.0
				k = 0.55
		"b_w2":
			if y >= 76.55 and y < 89:
				target = 20.0
				k = 0.09
			if y >= 92.5 and y < 95.0:
				target = 13.7
				k = 0.22
			if y >= 95.0:
				target = 7.4
				k = 0.1
		"b_w4":
			if y >= 63.15 and y < 71.5:
				target = 24
				k = 0.19
			if y >= 72.25:
				target = 12
				k = 0.145
		"b_w5":
			if y >= 116.75:
				target = 30.8
				k = 0.145
		"b_w7":
			if y >= 29:
				target = 13.8 if start < 20 else 26.2
	if abs(target - u) < 0.36:
		return {"move_forward": 1.0}
	return {"move_right" if target > u else "move_left": 1.0, "move_forward": k}
