extends SceneTree

var m
var p
var frame = 0
var tops = []
var errs = []
var successes = []
var gaze_total = 0
var gaze_unseen = []
var hold_checks = []
var task = ""
const HANG = 3
const ARC = 4
const GROUND = 0
const KEYS = {
	"move_left": KEY_A,
	"move_right": KEY_D,
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"gaze": KEY_V,
	"jump": KEY_SPACE,
	"dodge": KEY_C
}
const VIA = {
	"K1X": [3, 4, 6, 4, 5],
	"K2X": [0, 4, 5, 8, 5, 6, 7],
	"K3X": [0, 1, 2, 10, 2, 3, 4],
	"K4X": [7, 8, 9, 14, 9, 10, 11, 12, 13],
	"K6X": [0, 1, 2, 14, 2, 3, 4, 5, 6],
}
const ROUTES = {
	"K1L": [0, 1, 2],
	"K1R": [3, 4, 5],
	"K2L": [0, 1, 2, 3, 7],
	"K2R": [0, 4, 5, 6, 7],
	"K3L": [0, 1, 2, 3, 4],
	"K3R": [5, 6, 7, 8, 9],
	"K4L": [0, 1, 2, 3, 4, 5, 6],
	"K4R": [7, 8, 9, 10, 11, 12, 13],
	"K5L": [0, 1],
	"K6L": [0, 1, 2, 3, 4, 5, 6],
	"K6R": [7, 8, 9, 10, 11, 12, 13]
}


func _initialize():
	begin.call_deferred()


func advance(n = 1):
	for _tick in range(n):
		await process_frame
		frame += 1


func action(k, on):
	if on == Input.is_action_pressed(k):
		return
	var ev = InputEventKey.new()
	ev.physical_keycode = KEYS[k]
	ev.keycode = KEYS[k]
	ev.pressed = on
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func release_all():
	for k in KEYS:
		action(k, false)


func describe(h):
	if h == null:
		return "null"
	return "%s:%s@%.2f" % [h.cliff, "TOP" if h.top else "lip", h.lip.y]


func fail(s):
	errs.append(task + " " + s)
	print(
		(
			"STOP %s %s pos=%s state=%s target=%s hold=%s"
			% [task, s, p.global_position, p.state, describe(p._target), describe(p._hold)]
		)
	)
	return false


func in_camera(pos):
	var camera: Camera3D = p.view.camera
	var screen: Vector2 = camera.unproject_position(pos)
	var rect: Rect2 = camera.get_viewport().get_visible_rect()
	if not rect.has_point(screen) or camera.is_position_behind(pos):
		return "offscreen"
	var origin: Vector3 = camera.global_position
	var ray = PhysicsRayQueryParameters3D.create(origin, pos, 7)
	var hit = p.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.position.distance_to(pos) > 0.10:
		return "occluded"
	return "visible"


func survey(h):
	if OS.get_cmdline_user_args().has("blind"):
		await advance(3)
		return
	var point = h.lip + Vector3.UP * 0.04 + h.out * 0.05
	var prior = in_camera(point)
	action("gaze", true)
	await advance(30)
	var after = in_camera(point)
	var msg = "%s %.2f => %s gaze=%s(%.2f)" % [task, h.lip.y, prior, after, p.view.gaze]
	hold_checks.append(msg)
	gaze_total += 1
	if after != "visible":
		gaze_unseen.append(msg)
	action("gaze", false)
	await advance(12)


func jump_up(k = ""):
	if k != "":
		action(k, true)
	action("jump", true)
	await advance(2)
	action("jump", false)
	if k != "":
		action(k, false)
	for n in range(70):
		if p.state != ARC:
			break
		await advance()
	await advance(5)


func leg(h):
	var side = (h.lip - p._hold.at(p._grip)).dot(p._hold.side)
	var key = "move_left" if side < 0 else "move_right"
	var vertical = "move_forward" if h.lip.y > p._hold.lip.y else "move_back"
	var aim = "neutral"
	if OS.get_cmdline_user_args().has("blind"):
		aim = "neutral"
	elif p._target != h or OS.get_cmdline_user_args().has("directional"):
		for n in range(70):
			if n == 0:
				action(key, true)
			if n % 5 == 0:
				action(vertical, true)
			if n % 5 == 2:
				action(vertical, false)
			await advance()
			if p._target == h:
				break
		if p._target != h:
			return fail("no target %s" % describe(h))
		aim = (key + "+" + vertical) if Input.is_action_pressed(vertical) else key
	var old = p._hold
	await jump_up()
	action(key, false)
	action(vertical, false)
	await advance(4)
	print("  %s => %s keys=%s jump" % [describe(old), describe(p._hold), aim])
	if p.state != HANG:
		return fail("no hang")
	if p._hold != h and not OS.get_cmdline_user_args().has("blind"):
		return fail("wrong leap to %s" % describe(h))
	return true


func path_run(label):
	release_all()
	await advance(4)
	task = label
	var cid = label.substr(0, 2)
	var route = ROUTES[label] if ROUTES.has(label) else VIA[label]
	var data
	for source in m.data.cliffs:
		if source.id == cid:
			data = source
	if not data:
		return fail("no data")
	var hits = []
	for idx in route:
		var hf = data.ledges[idx].y
		var point
		for e in m.terrain.ledges:
			if e.id == "%s/%d" % [cid, idx]:
				point = e.xf.origin
		if point == null:
			return fail("missing ledge ID")
		var sel
		for h in p._holds:
			if h.cliff != cid or h.top:
				continue
			if point.distance_to(h.lip) < 0.035:
				if sel:
					return fail("ambiguous y")
				sel = h
		if not sel:
			return fail("missing y %.2f" % hf)
		hits.append(sel)
	var start = hits.front()
	var pos: Vector3 = start.lip + start.out * 1.55
	pos.y = m.terrain.height(pos.x, pos.z)
	var heading = atan2(-start.out.x, -start.out.z)
	var ref = frame
	p.spawn(Transform3D(Basis(Vector3.UP, heading), pos))
	tops.clear()
	await advance(30)
	print(
		(
			"START %s p=%s first=%s stand=%s"
			% [task, p.global_position, describe(start), p.is_on_floor()]
		)
	)
	if not p.is_on_floor() or p.locked:
		return fail("invalid start")
	await survey(start)
	if p._target != start:
		action("move_forward", true)
		for n in 23:
			await advance()
			if p._target == start:
				break
		action("move_forward", false)
	await jump_up()
	if p.state != HANG or p._hold != start:
		return fail("cannot reach first lip")
	for i in range(1, hits.size()):
		await survey(hits[i])
		var ok = await leg(hits[i])
		if not ok:
			return false
	if not p._target or not p._target.top:
		return fail("no top selected")
	var top = p._target
	await survey(top)
	await jump_up()
	if p.state != HANG or not p._hold.top:
		return fail("cannot grip top")
	action("move_forward", true)
	await advance(15)
	action("move_forward", false)
	await advance(85)
	print(
		(
			"  SUMMIT %s pos=%s topY=%.2f floor=%s event=%s"
			% [task, p.global_position, top.lip.y, p.is_on_floor(), tops]
		)
	)
	if (
		p.state != GROUND
		or not p.is_on_floor()
		or absf(p.global_position.y - top.lip.y) > 1.3
		or tops != [cid]
	):
		return fail("summit unstable")
	successes.append(task)
	print("PASS %s ticks=%d" % [task, frame - ref])
	return true


func begin():
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	if OS.get_cmdline_user_args().has("subset"):
		var data = load("res://data/stage1.gd").get_data()
		var terrain = load("res://stage/terrain.gd").new()
		root.add_child(terrain)
		terrain.build(data)
		p = load("res://player/player.gd").new()
		root.add_child(p)
		p.setup(data, terrain)
		m = {"data": data, "terrain": terrain}
	else:
		var packed = load("res://main.tscn")
		if packed == null:
			quit(3)
			return
		m = packed.instantiate()
		m.save_path = ""
		root.add_child(m)
		current_scene = m
		p = m.player
	if not p or not p.get("_holds"):
		print("EARLY: missing holds")
		quit(3)
		return
	p.topped.connect(func(cid): tops.append(cid))
	await advance(10)
	var args = OS.get_cmdline_user_args()
	print(
		(
			"VERSION %s count=%d viewport=%s"
			% [Engine.get_version_info().string, p._holds.size(), root.get_visible_rect()]
		)
	)
	for k in VIA if args.has("via") else ROUTES:
		if args.is_empty() or args.has("all") or args.has(k):
			await path_run(k)
	release_all()
	print("SUCCESS %d %s" % [successes.size(), successes])
	print("FAILURES %d %s" % [errs.size(), errs])
	print("GAZE misses=%d/%d %s" % [gaze_unseen.size(), gaze_total, gaze_unseen])
	print("GAZE all=", hold_checks)
	if args.has("blind"):
		# Blind mashing should not be enough. Proper observed runs are asserted separately.
		print("BLIND REACHED ", successes.size(), " of ", successes.size() + errs.size())
		var ok = not errs.is_empty()
		for issue in errs:
			if (
				"wrong leap" not in issue
				and "no top" not in issue
				and "no hang" not in issue
				and "cannot grip top" not in issue
			):
				ok = false
		for reached in successes:
			if reached.begins_with("K2") or reached.begins_with("K4") or reached.begins_with("K6"):
				ok = false
		quit(0 if ok else 1)
	else:
		quit(0 if errs.is_empty() and not successes.is_empty() else 1)
