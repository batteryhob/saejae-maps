extends SceneTree
# QA driver. Never calls any gameplay method or mutates any game state.
var g
var p
var frame = 0
var tops = []
var maps = []
var paths = {}
var kicks = 0
var bosses = 0
var gazes = 0
var length_m = 0.0
var climb_m = 0.0
var before: Vector3
var stopped = false
const actions = ["move_left", "move_right", "move_forward", "move_back"]
const HANG = 3
const ARC = 4


func _initialize():
	boot.call_deferred()


func note(s):
	print("%6.2fs | %7.2fm | %s %s" % [frame / 60.0, length_m, p.position, s])


func fail(s):
	if not stopped:
		note("FAIL " + str(s))
		stopped = true
		quit(1)
	return false


func step(n = 1):
	for i in range(n):
		await physics_frame
		frame += 1
		var dist = before.distance_to(p.position)
		if dist > 1.5 or g._since_rescue < 3.99:
			fail("discontinuity or rescue distance %f" % dist)
		length_m += dist
		if p.mode == "climb":
			climb_m += dist
		before = p.position
		if g.state.placed.size() or g.state.carried != "" or g.state.done.has("carried"):
			fail("nonzero wish")
		if maps.is_empty() or maps.back() != g.state.map:
			maps.append(g.state.map)
			note("MAP " + g.state.map)


func steer(dir: Vector3):
	var rel = Basis(Vector3.UP, -p.view.yaw) * dir
	var strengths = [-rel.x, rel.x, -rel.z, rel.z]
	for i in range(4):
		if strengths[i] > 0.0001:
			Input.action_press(actions[i], strengths[i])
		else:
			Input.action_release(actions[i])


func goto_pt(pt, label, eps = 0.85):
	var best = INF
	var stalled = 0
	for i in range(3000):
		var d = Vector3(pt.x - p.position.x, 0, pt.z - p.position.z)
		if d.length() < eps:
			return true
		if d.length() < best - 0.18:
			best = d.length()
			stalled = 0
		if stalled > 80:
			for j in p.get_slide_collision_count():
				var c = p.get_slide_collision(j)
				var owner = c.get_collider()
				var k = owner.shape_find_owner(c.get_collider_shape_index())
				print(
					"OBSTACLE ",
					owner.get_path(),
					" layer ",
					owner.collision_layer,
					" type ",
					owner.shape_owner_get_shape(k, 0),
					" at ",
					owner.shape_owner_get_transform(k).origin,
					" normal ",
					c.get_normal(),
					" hit pos ",
					c.get_position()
				)
			return fail(
				(
					"BLOCK %s towards %s mode %s collider %s"
					% [
						label,
						pt,
						p.mode,
						(
							p.get_last_slide_collision().get_collider().name
							if p.get_last_slide_collision() != null
							else ""
						)
					]
				)
			)
		stalled += 1
		steer(d.normalized())
		await step()
	return fail("TIMEOUT " + label)


func path(id, s = 0, e = 0):
	var pts = paths[id]
	for i in range(s, e if e else pts.size()):
		if not await goto_pt(pts[i], id):
			return false
	note("walked " + id)
	return true


func press(action, wait):
	Input.action_press(action)
	await step(2)
	Input.action_release(action)
	await step(wait)


func fire(id):
	var pt = g._spots[id].at
	var dir = g.points.target(id) - pt
	dir.y = 0
	dir = dir.normalized()
	if not await goto_pt(pt - dir * 4.2, "fire approach", 0.26):
		return false
	if not await goto_pt(pt - dir * 1.6, "fire kick", 0.3):
		return false
	steer(Vector3.ZERO)
	await step(15)
	note("aim " + id + " dir=" + str(-p.global_basis.z) + " prompt=" + str(g._prompt))
	await press("kick", 80)
	if not g.state.done.has("stun"):
		return fail("stun missing")
	note("stun confirmed " + str(g.state.done))
	return true


func sight(h):
	var point = h.lip + Vector3.UP * 0.04 + h.out * 0.05
	var cam = p.view.camera
	var rect = cam.get_viewport().get_visible_rect()
	if not rect.has_point(cam.unproject_position(point)) or cam.is_position_behind(point):
		return false
	var hit = p.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(cam.global_position, point, 7)
	)
	return hit.is_empty() or hit.position.distance_to(point) < 0.1


func gaze(h):
	Input.action_press("gaze")
	await step(32)
	gazes += 1
	var seen = sight(h) if h else false
	note("gaze %.2f holds %s visible %s" % [p.view.gaze, h.lip if h else null, seen])
	Input.action_release("gaze")
	await step(10)


func leap():
	await press("jump", 0)
	for i in range(70):
		if p.state != ARC:
			break
		await step()
	await step(5)


func climb(id, ids):
	var hits = []
	for idx in ids:
		for e in g.terrain.ledges:
			if e.id == "%s/%d" % [id, idx]:
				for h in p._holds:
					if h.cliff == id and not h.top and h.lip.distance_to(e.xf.origin) < 0.035:
						hits.append(h)
	if hits.size() != ids.size():
		return fail("hold count")
	var start = hits[0]
	var pos = start.lip + start.out * 3.4
	if not await goto_pt(pos, "wall approach", 0.45):
		return false
	if not await goto_pt(start.lip + start.out * 1.55, "wall foot", 0.3):
		return false
	steer(Vector3.ZERO)
	await step(14)
	var yaw = atan2(start.out.x, start.out.z)
	for j in 100:
		var err = angle_difference(p.view.yaw, yaw)
		if abs(err) < 0.05:
			break
		await press("look_left" if err > 0 else "look_right", 0)
	note("climb " + id + " from floor " + str(p.is_on_floor()))
	await gaze(start)
	if p._target != start:
		Input.action_press("move_forward")
		for i in range(20):
			await step()
			if p._target == start:
				break
		Input.action_release("move_forward")
	await leap()
	if p.state != HANG or p._hold != start:
		return fail("first lip " + id)
	for h in hits.slice(1):
		await gaze(h)
		var side = (h.lip - p._hold.at(p._grip)).dot(p._hold.side)
		var k = "move_left" if side < 0 else "move_right"
		if p._target != h:
			Input.action_press(k)
			for n in range(70):
				if n % 5 == 0:
					Input.action_press("move_forward")
				if n % 5 == 2:
					Input.action_release("move_forward")
				await step()
				if p._target == h:
					break
		if p._target != h:
			return fail("no next hold")
		await leap()
		Input.action_release(k)
		Input.action_release("move_forward")
		await step(4)
		if p.state != HANG or p._hold != h:
			return fail("missed edge")
	var next = null
	for h in p._holds:
		if (
			h.cliff == id
			and h.top
			and (next == null or h.lip.distance_to(p.position) < next.lip.distance_to(p.position))
		):
			next = h
	await gaze(next)
	if not p._target or not p._target.top:
		return fail("top unavailable " + id)
	await leap()
	if p.state != HANG or not p._hold.top:
		return fail("top missed " + id)
	Input.action_press("move_forward")
	await step(15)
	Input.action_release("move_forward")
	await step(70)
	note("summit " + str(tops) + " on floor " + str(p.is_on_floor()))
	if p.state != 0 or not p.is_on_floor() or tops.back() != id:
		return fail("summit unstable")
	return true


func west():
	if not await path("m1_A1_A2"):
		return false
	var forest = OS.get_cmdline_user_args().has("forest")
	if forest:
		if not await path("m1_A2_K1"):
			return false
		if OS.get_cmdline_user_args().has("right"):
			if not await climb("K1", [3, 4, 5]):
				return false
		elif not await climb("K1", [0, 1, 2]):
			return false
		if not await path("m1_K1_A3"):
			return false
		if not await path("m1_A3_A7"):
			return false
		if not await path("m1_A7_G"):
			return false
		var route = paths["m1_L1_G"].duplicate()
		route.reverse()
		for pt in route:
			if not await goto_pt(pt, "G towards L1"):
				return false
	elif not await path("m1_A2_L1"):
		return false
	if not await path("m2_L1_B2"):
		return false
	if not await goto_pt(Vector3(-216, 52, -183), "go around dummy"):
		return false
	if not await fire("m2_fire_west"):
		return false
	if not await goto_pt(Vector3(-224, 52, -182), "back away from fire"):
		return false
	if not await goto_pt(Vector3(-215, 52, -182), "circle the fire"):
		return false
	var overhang = OS.get_cmdline_user_args().has("overhang")
	if not forest and not overhang:
		if not await path("m2_B2_K3"):
			return false
	if overhang:
		if not await goto_pt(Vector3(-215, 52, -195), "B2"):
			return false
		if not await goto_pt(Vector3(-180, 52, -199), "K4 access"):
			return false
		if OS.get_cmdline_user_args().has("right"):
			if not await climb("K4", [7, 8, 9, 10, 11, 12, 13]):
				return false
		elif not await climb("K4", [0, 1, 2, 3, 4, 5, 6]):
			return false
		if not await reverse_path("m2_B3_B5"):
			return false
	elif forest:
		if not await path("m2_B2_B3"):
			return false
		if not await path("m2_K3_B3", 4):
			return false
	elif OS.get_cmdline_user_args().has("right"):
		if not await climb("K3", [5, 6, 7, 8, 9]):
			return false
		if not await path("m2_K3_B3", 2):
			return false
	else:
		if not await climb("K3", [0, 1, 2, 3, 4]):
			return false
		if not await path("m2_K3_B3"):
			return false
	if not await path("m2_B3_K5"):
		return false
	if not await climb("K5", [0, 1]):
		return false
	if not await path("m3_K5_C5"):
		return false
	return await path("m3_C5_C7")


func reverse_path(id):
	var route = paths[id].duplicate()
	route.reverse()
	for pt in route:
		if not await goto_pt(pt, id + " reversed"):
			return false
	note("walked " + id + " reversed")
	return true


func bypass():
	if not await path("m1_A1_A6"):
		return false
	if not await reverse_path("m1_G_A6"):
		return false
	if not await reverse_path("S2"):
		return false
	if not await reverse_path("C9"):
		return false
	if not await reverse_path("m3_K6_C8"):
		return false
	return await path("m3_K6_C7")


func east():
	if not await path("m1_A1_A6", 0, 7):
		return false
	if not await fire("m1_fire"):
		return false
	if not await path("m1_A1_A6", 7):
		return false
	if not await path("m1_A6_K2"):
		return false
	if OS.get_cmdline_user_args().has("right"):
		if not await climb("K2", [0, 4, 5, 6, 7]):
			return false
	elif not await climb("K2", [0, 1, 2, 3, 7]):
		return false
	if not await path("m3_C1_C4"):
		return false
	if not await path("m3_C4_K6"):
		return false
	if OS.get_cmdline_user_args().has("right"):
		if not await climb("K6", [7, 8, 9, 10, 11, 12, 13]):
			return false
	elif not await climb("K6", [0, 1, 2, 3, 4, 5, 6]):
		return false
	return await path("m3_K6_C7")


func boot():
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	g = load("res://main.tscn").instantiate()
	g.save_path = ""
	root.add_child(g)
	current_scene = g
	p = g.player
	if not p:
		return fail_at_boot()
	for path_d in g.data.paths:
		paths[path_d.id] = path_d.pts
	g.boss_requested.connect(
		func():
			bosses += 1
			note("boss callback")
	)
	p.topped.connect(
		func(cid):
			tops.append(cid)
			note("topped " + cid)
	)
	p.kicked.connect(
		func(_at, dir):
			kicks += 1
			note("kick " + str(dir))
	)
	before = p.position
	note("new game " + str(g.state.done))
	print("args ", OS.get_cmdline_user_args())
	if not g.state.done.is_empty() or p.position.distance_to(g._start.at) > 0.1:
		return fail("dirty spawn")
	await step(16)
	var args = OS.get_cmdline_user_args()
	if args.has("run"):
		Input.action_press("run")
	if args.has("bypass"):
		if not await bypass():
			return
	elif args.has("west"):
		if not await west():
			return
	else:
		if not await east():
			return
	steer(Vector3.ZERO)
	Input.action_release("run")
	await step(15)
	note("C7 prompt=" + str(g._prompt))
	await press("interact", 18)
	note(
		(
			"result physics_ticks=%d maps=%s specials=%s carried=%s placed=%s kicks=%d climbs=%s in_climb_m=%.2f gazes=%d boss_requested=%d"
			% [
				frame,
				maps,
				g.state.done,
				g.state.carried,
				g.state.placed,
				kicks,
				tops,
				climb_m,
				gazes,
				bosses
			]
		)
	)
	if args.has("bypass"):
		if (
			bosses != 0
			or g.state.done.has("gate")
			or g.state.done.has("stun")
			or g.state.done.has("climb")
			or kicks != 0
			or tops.size() != 0
			or not g._focus
			or g._focus.id != "C7"
		):
			return fail("gate bypass")
		print("PASS correctly denied gate")
		quit()
		return
	var expected = 3 if args.has("forest") and args.has("overhang") else 2
	if (
		bosses != 1
		or not g.state.done.has("gate")
		or not g.state.done.has("stun")
		or not g.state.done.has("climb")
		or kicks != 1
		or tops.size() != expected
	):
		return fail("incorrect progress")
	if args.has("west") and not maps.has("m2"):
		return fail("west missed map 2")
	print("PASS")
	quit()


func fail_at_boot():
	print("FAIL setup")
	quit(3)
