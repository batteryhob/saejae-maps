# Independent QA process. Only startup selects a scene. All subsequent changes,
# saves, interactions, and movement use project actions consumed by the game.
extends SceneTree

const HZ := 60
const ALLOWED := ["move_left", "move_right", "move_forward", "move_back",
	"look_left", "look_right", "look_up", "look_down", "jump", "dodge", "kick",
	"attack", "run", "interact", "map", "menu"]
const DEFAULT_LIMIT := 12000
const START_LIMIT := 900
const CONTROL_RADIUS := 0.35
const REACH := 0.5
const Y_TOL := 1.5
# Expected placement per stage, written from the brief and not read from game data.
# KICKED: prop kind of the arena gimmick. QUEST: loot id -> item that opens the gate.
const KICKED := {2: "kickrock", 3: "splash", 4: "leaf", 5: "snow"}
const QUEST := {2: {"f_skirt": "skirt"}, 3: {"g_trace": "trace_g", "h_trace": "trace_h", "i_trace": "trace_i"},
	4: {"j_story": "story", "l_help": "help"}, 5: {}}

var config: Dictionary
var out: String
var journal: FileAccess
var frames: FileAccess
var journey: Node
var world: Node3D
var actor: CharacterBody3D
var held := {}
var failure := ""
var request := {}
var arrival := {}
var scene_id := ""
var trips := []
var saved := []
var at_save := {}
var notices := []
var boss := 0
var step := -1
var tick := 0
var deadline := 0
var travel_m := 0.0
var travel_xz := 0.0
var carry_m := 0.0
var last_frame := {}
var map_count := 0

func _quest_items() -> Array:
	return QUEST.get(int(config.stage), {}).keys()


func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	if failure.is_empty():
		failure = reason
		_note("stop", reason)

func _note(event: String, data: Variant) -> void:
	if journal:
		journal.store_line(JSON.stringify({"tick": tick, "step": step, "map": scene_id,
			"event": event, "data": data}))

func _xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _finish() -> void:
	_input_actions({})
	var report := {"error": failure, "step": step, "ticks": tick, "seconds": tick / float(HZ),
		"distance_m": travel_m, "distance_xz": travel_xz, "carry_m": carry_m,
		"portals": trips, "saves": saved, "boss_events": boss, "last_frame": last_frame}
	_note("result", report)
	var file := FileAccess.open(out + "/result.json", FileAccess.WRITE)
	if file:
		file.store_line(JSON.stringify(report, "  "))
		file.close()
	if journal:
		journal.close()
	if frames:
		frames.close()
	print(JSON.stringify(report))
	quit(0 if failure.is_empty() and file != null else 2)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--log="):
			out = arg.trim_prefix("--log=")
	if out.is_empty():
		quit(2)
		return
	journal = FileAccess.open(out + "/events.jsonl", FileAccess.WRITE)
	frames = FileAccess.open(out + "/frames.jsonl", FileAccess.WRITE)
	journey = root.get_node_or_null("Journey")
	if not journal or not frames or not journey:
		_fail("missing output files or Journey autoload")
		_finish()
		return
	config = JSON.parse_string(FileAccess.get_file_as_string(out + "/run.json"))
	for a in ALLOWED:
		if not InputMap.has_action(a):
			_fail("missing action " + a)
	if Engine.physics_ticks_per_second != HZ or Engine.time_scale != 1.0:
		_fail("clock must be unscaled 60 Hz")
	journey.connect("travel_started", _travel)
	journey.connect("map_entered", _entered)
	journey.connect("saved", _prayed)
	journey.connect("changed", _changed)
	journey.connect("notice", _notice)
	journey.connect("boss_reached", _boss)
	deadline = START_LIMIT
	await _next_boundary()
	if failure.is_empty():
		await _boot()
	for command: Dictionary in config.steps:
		if not failure.is_empty():
			break
		step += 1
		deadline = tick + int(command.get("limit", DEFAULT_LIMIT))
		var initial := tick
		var distance := travel_m
		_note("begin", command)
		await _dispatch(command)
		if failure.is_empty() and command.has("want"):
			_check(command.want)
		_note("end", {"ticks": tick - initial, "metres": travel_m - distance,
			"failure": failure, "frame": last_frame})
		journal.flush()
		frames.flush()
	if config.has("portals") and trips != config.portals:
		_fail("ordered portal history does not match")
	if config.get("no_prayer", false) and (journey.call("has_save") or not saved.is_empty()):
		_fail("unexpected save")
	_finish()

func _travel(from: String, to: String, portal: String) -> void:
	if not request.is_empty():
		_fail("duplicate transition before destination was ready")
	request = {"from": from, "to": to, "portal": portal}
	_note("travel_started", request)

func _entered(map_id: String, entry: String) -> void:
	map_count += 1
	scene_id = map_id
	arrival = {"map": map_id, "entry": entry, "journey": journey.call("snapshot")}
	_note("map_entered", arrival)

func _prayed(prayer: String) -> void:
	saved.append(prayer)
	at_save = journey.call("snapshot")
	_note("saved", prayer)
	if config.get("no_prayer", false):
		_fail("prayer on a no-prayer route")

func _changed(key: String, id: String) -> void:
	if key != "fog":
		_note("changed", [key, id])
	if config.get("quest_only", false) and (key in ["stones","found","met","opened"] or (key == "taken" and id not in _quest_items())):
		_fail("unexpected optional collection")
	if config.get("no_collection", false) and key in ["stones", "taken"]:
		_fail("collection on a no-collection route")

func _notice(message: String) -> void:
	notices.append(message)
	_note("notice", message)

func _boss() -> void:
	boss += 1
	_note("boss_reached", boss)

func _input_actions(actions: Dictionary) -> void:
	for a in held:
		if not actions.has(a) or float(actions[a]) == 0.0:
			Input.action_release(a)
	for a in actions:
		var strength := float(actions[a])
		if a not in ALLOWED or not is_finite(strength) or strength < 0.0 or strength > 1.0:
			_fail("invalid action or strength " + str(a))
			return
		if strength > 0.0 and held.get(a, 0.0) != strength:
			Input.action_press(a, strength)
		if absf(Input.get_action_strength(a) - strength) > 0.001:
			_fail("action readback failed " + str(a))
			return
	held = actions.duplicate()

func _pulse(actions: Dictionary, allow_cross := false) -> void:
	if not failure.is_empty():
		return
	if tick >= deadline:
		_fail("tick limit")
		return
	var tracked: bool = is_instance_valid(actor) and actor.is_inside_tree() and not journey.get("traveling")
	var before := actor.global_position if tracked else Vector3.ZERO
	var holding: String = journey.call("carried")
	var prior_physics := Engine.get_physics_frames()
	_input_actions(actions)
	if not failure.is_empty():
		return
	tick += 1
	await _next_boundary()
	var physical := Engine.get_physics_frames()
	if physical != prior_physics + 1:
		_fail("expected one physics tick per input")
	var frame := {"tick": tick, "physics": physical, "step": step, "map": scene_id, "hold": actions, "paused": paused}
	if tracked and is_instance_valid(actor) and actor.is_inside_tree() and is_instance_valid(world):
		var pos := actor.global_position
		var delta := pos - before
		var player: Dictionary = actor.call("snapshot")
		var floor_id: String = world.get("ground").call("floor_at", pos.x, pos.z)
		frame.merge({"pos": _xyz(pos), "state": player.state, "floor": floor_id,
			"on_floor": actor.is_on_floor(), "focus": player.focus, "armed": player.armed,
			"stamina": player.stamina, "carrying":player.carrying, "slope":player.slope,
			"cam_yaw": player.cam_yaw, "wall": player.wall, "carried": journey.call("carried"),
			"vel": _xyz(player.vel), "yaw": player.yaw, "cam_pitch": player.cam_pitch})
		if _xz(delta).length() > 1.0 or absf(delta.y) > maxf(1.0, absf(actor.velocity.y) / HZ + 0.5):
			_fail("unexpected displacement or respawn")
		else:
			travel_m += delta.length()
			travel_xz += _xz(delta).length()
			if holding != "":
				carry_m += delta.length()
	else:
		frame["between_scenes"] = true
	last_frame = frame
	frames.store_line(JSON.stringify(frame))
	if not allow_cross and (not request.is_empty() or journey.get("traveling")):
		_fail("unexpected transition at step " + str(step))

func _idle(count: int, allow_cross := false) -> void:
	for i in count:
		if not failure.is_empty():
			break
		await _pulse({}, allow_cross)

func _boot() -> void:
	var mode: String = config.start
	var direct := mode == "map"
	var file: String = ProjectSettings.get_setting("application/run/main_scene")
	var disk := {}
	if direct:
		file = "res://maps/%s.tscn" % config.map
	elif mode == "resume":
		if not journey.call("has_save"):
			_fail("no save to resume")
			return
		disk = _disk()
		if not failure.is_empty():
			return
	elif mode != "new":
		_fail("unknown initial mode")
		return
	if config.get("no_prayer", false) and journey.call("has_save"):
		_fail("no-prayer run must begin in a clean profile")
		return
	if change_scene_to_file(file) != OK:
		_fail("cannot load initial scene " + file)
		return
	if not direct:
		while failure.is_empty() and (not current_scene or not current_scene.is_node_ready()):
			await _pulse({}, true)
		await _idle(2, true)
		var select := "move_forward" if mode == "resume" else "move_back"
		await _pulse({select: 1.0}, true)
		await _idle(1, true)
		await _pulse({"interact": 1.0}, true)
	var wanted_map: String = config.map if direct else disk.map if mode == "resume" else str(config.first_map)
	var wanted_entry: String = config.entry if direct else disk.prayer if mode == "resume" else "start"
	await _arrive(wanted_map, wanted_entry, 0)
	if failure.is_empty() and mode == "resume":
		_check_save(disk, arrival.journey, true)

func _arrive(map_id: String, entry: String, old_count: int) -> void:
	_input_actions({})
	while failure.is_empty() and (map_count == old_count or journey.get("traveling")):
		await _pulse({}, true)
	if not failure.is_empty():
		return
	if map_count != old_count + 1 or scene_id != map_id or arrival.entry != entry:
		_fail("wrong destination or duplicate arrival")
		return
	world = get_first_node_in_group("map") as Node3D
	if not world or world != current_scene:
		_fail("map group does not match active scene")
		return
	var scene: Dictionary = world.call("snapshot")
	actor = world.get("player") as CharacterBody3D
	if not scene.playable or scene.entry != entry or scene.map != map_id or not actor:
		_fail("map not playable or incorrect entry")
		return
	var current: Dictionary = arrival.journey
	if config.get("quest_only", false):
		if not current.stones.is_empty() or not current.marks.found.is_empty() or not current.marks.met.is_empty() or not current.marks.opened.is_empty():
			_fail("optional progress present on quest-only arrival")
		for item in current.marks.taken:
			if item not in _quest_items():
				_fail("optional loot present on quest-only arrival")
	if config.get("no_collection", false) and (not current.stones.is_empty() or not current.marks.taken.is_empty()):
		_fail("existing collection on a no-collection route")
		return
	if current.carried != "" and scene.pieces.get(current.carried, {}).get("state") != "carried":
		_fail("carried stone absent from destination scene")
		return
	for piece in scene.pieces.values():
		if piece.kind == "plinth" and piece.state != str(current.stacked):
			_fail("plinth display lost count across transition")
			return
	request = {}
	await _idle(5)
	while failure.is_empty() and (not actor.is_on_floor() or actor.call("snapshot").state != "ground"):
		await _idle(1)
	if failure.is_empty() and not root.get_camera_3d():
		_fail("no active player camera")
	var fire_skin := world.get_node_or_null("Props/" + map_id + "_fire1/Skin")
	if fire_skin and not fire_skin.scene_file_path.is_empty():
		print("SKIN_LOADED ", fire_skin.scene_file_path)
	_note("arrival_ready", last_frame)

func _dispatch(c: Dictionary) -> void:
	if c.has("map") and c.map != scene_id:
		_fail("unexpected source map")
		return
	match c.op:
		"go":
			await _move(c.at, c)
		"path":
			for point in c.points:
				if not failure.is_empty():
					break
				await _move(point, c)
		"floor":
			await _floor(c)
		"bridge":
			await _bridge(c)
		"portal":
			await _portal(c)
		"gate":
			await _gate(c)
		"use", "kick", "drop":
			await _object(c)
		"hold":
			for n in int(c.get("ticks", 1)):
				if not failure.is_empty():
					break
				await _pulse(c.get("hold", {}))
		"climb":
			await _climb(c)
		"face":
			await _face(c)
		"assert":
			if not c.has("want"):
				_fail("missing assertion")
		_:
			_fail("unknown command " + str(c.op))

func _point(at: Variant) -> Vector3:
	if at is String:
		return world.call("anchor", at)
	if at is Vector3:
		return at
	if at is Array and at.size() == 3:
		return Vector3(at[0], at[1], at[2])
	_fail("expected id or [x,y,z]")
	return Vector3.ZERO

func _actions(direction: Vector2, run: bool) -> Dictionary:
	var f := _xz(-root.get_camera_3d().global_basis.z).normalized()
	var stick := Vector2(f.cross(direction), f.dot(direction)).normalized()
	var actions := {}
	if absf(stick.x) > 0.00001:
		actions["move_right" if stick.x > 0 else "move_left"] = minf(1.0, absf(stick.x))
	if absf(stick.y) > 0.00001:
		actions["move_forward" if stick.y > 0 else "move_back"] = minf(1.0, absf(stick.y))
	if run:
		actions["run"] = 1.0
	return actions

func _move(at: Variant, c: Dictionary, crossing := false) -> void:
	var pos := _point(at)
	var r := float(c.get("r", REACH))
	var y_tol := float(c.get("dy", Y_TOL))
	var best := INF
	var progress := tick
	var begin := tick
	while failure.is_empty():
		if not request.is_empty():
			if not crossing:
				_fail("unexpected map change")
			return
		var gap := pos - actor.global_position
		var dist := _xz(gap).length()
		var state: String = actor.call("snapshot").state
		if state in ["climb", "mantle"]:
			_fail("unplanned wall attachment")
			return
		if dist <= r and absf(gap.y) <= y_tol and state == "ground" and actor.is_on_floor():
			_note("reached", {"at": _xyz(pos), "pos": _xyz(actor.global_position), "ticks": tick - begin})
			return
		if best - gap.length() >= CONTROL_RADIUS:
			best = gap.length()
			progress = tick
		if tick - progress >= 3 * HZ:
			var collisions := []
			for i in actor.get_slide_collision_count():
				var hit := actor.get_slide_collision(i)
				var node := hit.get_collider() as Node
				collisions.append([str(node.get_path()) if node else "", _xyz(hit.get_normal())])
			_note("obstruction", {"goal": _xyz(pos), "collisions": collisions})
			_fail("no approach progress")
			return
		var input := _actions(_xz(gap).normalized(), c.get("run", true)) if dist > 0.05 else {}
		await _pulse(input, crossing)

# Turn the camera with the stick to where it points on a fresh arrival at the start row.
# Look steps are relative, so a plan written for that arrival needs this after a walk back.
func _face(c: Dictionary) -> void:
	var row := _row("props", c.id)
	if failure or row.kind != "start":
		_fail("face needs the start row")
		return
	var began := tick
	while failure.is_empty():
		var off := rad_to_deg(angle_difference(deg_to_rad(last_frame.cam_yaw), deg_to_rad(row.get("yaw", 0.0))))
		if absf(off) < 0.15:
			break
		if tick - began > 6 * HZ:
			_fail("camera did not reach the start direction")
			return
		await _pulse({"look_left" if off > 0.0 else "look_right": clampf(absf(off) / 20.0, 0.35, 1.0)})
	await _idle(10)
	_note("faced", {"id": c.id, "ticks": tick - began, "cam_yaw": last_frame.cam_yaw})

func _row(section: String, id: String) -> Dictionary:
	for row in world.get("data").get(section, []):
		if row.id == id:
			return row
	_fail("unknown " + section + " id " + id)
	return {}

func _floor(c: Dictionary) -> void:
	var row := _row("floors", c.id)
	if row.is_empty():
		return
	if row.kind == "pad":
		await _move(c.id, c)
		return
	var ground_script: Script = world.get("ground").get_script()
	var curve: Array = ground_script.call("trace", row.pts, 1.0)
	var from := float(c.get("from", 0.0))
	var to := float(c.get("to", 1.0))
	if minf(from, to) < 0.0 or maxf(from, to) > 1.0 or curve.is_empty():
		_fail("invalid floor span")
		return
	var end: float = curve.back()[3]
	if from > to:
		curve.reverse()
	var count := 0
	for point in curve:
		if not failure.is_empty():
			return
		if point[3] < minf(from, to) * end or point[3] > maxf(from, to) * end:
			continue
		count += 1
		await _move(Vector3(point[0], point[1], point[2]), c)
	if count == 0:
		_fail("floor span has no samples")

func _bridge(c: Dictionary) -> void:
	var link := _row("links", c.id)
	if link.is_empty():
		return
	if world.call("snapshot").pieces[c.id].state != "open":
		_fail("bridge is shut")
		return
	var ends := [link.from, link.to]
	if c.get("reverse", false):
		ends.reverse()
	await _move(ends[0], c)
	if failure.is_empty():
		await _move(ends[1], c)

func _portal(c: Dictionary) -> void:
	var portal := _row("props", c.id)
	if portal.is_empty() or portal.kind != "portal" or portal.to != c.to:
		_fail("portal data mismatch")
		return
	var old_map := scene_id
	var old_count := map_count
	var before: Dictionary = journey.call("snapshot")
	await _move(c.id, c, true)
	for n in 10:
		if not request.is_empty() or not failure.is_empty():
			break
		await _pulse({}, true)
	if request != {"from": old_map, "to": c.to, "portal": c.id}:
		_fail("incorrect or absent travel_started")
		return
	await _arrive(c.to, c.id, old_count)
	if not failure.is_empty():
		return
	var after: Dictionary = arrival.journey
	if not _same(before.marks, after.marks):
		_fail("marks lost at portal")
		return
	if before.carried != after.carried or before.stacked != after.stacked or before.stones != after.stones:
		_fail("stone state lost at portal")
		return
	trips.append("%s>%s>%s" % [old_map, c.id, c.to])
	_note("crossed", trips.back())

func _gate(c: Dictionary) -> void:
	var prior := boss
	var count := notices.size()
	await _move("BOSS", c)
	await _idle(3)
	if not failure.is_empty():
		return
	var now: String = world.call("snapshot").pieces["BOSS"].state
	if c.get("expect", "open") == "open":
		if now != "open" or boss != prior + 1:
			_fail("gate approach without boss_reached")
	elif c.expect == "shut":
		var missing := false
		for i in range(count, notices.size()):
			if ("치마" in notices[i]) if int(config.stage) == 2 else notices[i].begins_with("아직 할 일이 남았다."):
				missing = true
		if now != "shut" or boss != prior or not missing:
			_fail("shut gate feedback missing")
	else:
		_fail("unknown gate expectation")

func _object(c: Dictionary) -> void:
	var dropping: bool = c.op == "drop"
	var old: Dictionary = journey.call("snapshot")
	var count := saved.size()
	var id: String = old.carried if dropping else c.id
	if id.is_empty() or world.call("piece", id) == null:
		_fail("missing object or no stone in hand")
		return
	var before: Dictionary = world.call("snapshot").pieces[id]
	var kind: String = before.kind
	if not dropping and c.get("approach", true):
		var approach := c.duplicate()
		approach["r"] = c.get("r", 1.35)
		await _move(id, approach)
	if kind == "fox":
		await _idle(20)  # let the player finish revealing cells before a stationary comparison
	var button := "attack" if dropping else "kick" if c.op == "kick" else "interact"
	await _idle(2)
	if not failure.is_empty():
		return
	_note("before_action", {"id": id, "kind": kind, "button": button, "frame": last_frame})
	await _pulse({button: 1.0})
	await _idle(int(c.get("settle", 4)))
	while failure.is_empty() and actor.call("snapshot").state in ["kick", "swing"]:
		await _idle(1)
	if not failure.is_empty():
		return
	var after: Dictionary = journey.call("snapshot")
	var scene: Dictionary = world.call("snapshot")
	var now: String = scene.pieces.get(id, {}).get("state", "")
	_note("after_action", {"id": id, "state": now, "carried": after.carried,
		"stacked": after.stacked, "pins": _pin_ids(), "marks": after.marks})
	if dropping:
		var record: Dictionary = after.stones.get(id, {})
		if after.carried != "" or now != "rest" or not actor.call("snapshot").armed \
				or record.get("at") != "ground" or record.get("map") != scene_id:
			_fail("drawing weapon did not drop carried stone here")
		return
	if c.op == "kick":
		if kind in KICKED.values():
			if before.state != "set" or now != "out" or after.stones != old.stones:
				_fail("kickable did not change independently of wishing stones")
		elif kind != "fire" or before.state != "lit" or now != "out":
			_fail("kick did not extinguish fire")
		return
	match kind:
		"stone":
			if old.carried != "" or now != "carried" or after.carried != id or actor.call("snapshot").armed:
				_fail("did not lift stone and sheathe weapon")
		"plinth":
			if old.carried == "" or after.carried != "" or after.stacked != old.stacked + 1 \
					or now != str(after.stacked) or after.stones.get(old.carried, {}).get("at") != "plinth":
				_fail("stone not added to stack")
		"prayer":
			if saved.size() != count + 1 or saved.back() != id or not journey.call("has_save") \
					or old.carried != after.carried:
				_fail("missing prayer confirmation or hand contents changed")
			else:
				_check_save(_disk(), at_save, false)
		"fox":
			if before.state != "hidden" or now != "found" or id not in after.marks.found:
				_fail("fox not discovered")
				return
			var fox := _row("props", id)
			if not fox.is_empty():
				for pin in fox.reveals:
					if pin not in _pin_ids() and after.stones.get(pin, {}).get("at", "") not in ["carried", "plinth"] and after.stones.get(pin, {}).get("map", scene_id) == scene_id:
						_fail("fox did not reveal " + str(pin))
		"lever":
			var lever := _row("props", id)
			if not lever.is_empty() and (before.state != "shut" or now != "open" or lever.link not in after.marks.opened):
				_fail("lever did not open bridge")
		"loot", "npc":
			if before.state == now or now not in ["taken", "met"]:
				_fail("loot or NPC not activated")
		_:
			_fail("unsupported interaction " + kind)

func _disk() -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://s%d.json" % int(config.stage)))
	if not raw is Dictionary:
		_fail("no readable primary save")
		return {}
	return raw

func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) < 0.0001
	return typeof(a) == typeof(b) and a == b

func _check_save(disk: Dictionary, live: Dictionary, resumed: bool) -> void:
	_note("resume_check" if resumed else "save_check", disk)
	for key in ["v", "map", "prayer", "marks", "fog", "stones"]:
		if not _same(disk.get(key), live[key]):
			_fail("save mismatch " + str(key))
	var carried := ""
	for id in disk.get("stones", {}):
		if disk.stones[id].at == "carried":
			if carried != "":
				_fail("multiple stones in hand in save")
			carried = id
	if live.carried != carried:
		_fail("carried stone differs from save")

func _pin_ids() -> Array:
	var ids := []
	for p in world.call("pins"):
		ids.append(p.id)
	return ids

func _check(want: Dictionary) -> void:
	var scene: Dictionary = world.call("snapshot")
	var progress: Dictionary = journey.call("snapshot")
	var avatar: Dictionary = actor.call("snapshot")
	var facts := {"map": scene_id, "entry": scene.entry, "state": avatar.state, "armed": avatar.armed,
		"wall": avatar.wall, "focus": avatar.focus, "floor": last_frame.get("floor"),
		"carried": progress.carried, "stacked": progress.stacked, "prayer": progress.prayer,
		"boss": boss, "save": journey.call("has_save"), "portals": trips, "paused": paused}
	_note("assert", {"facts": facts, "marks": progress.marks, "stones": progress.stones, "pins": _pin_ids()})
	for k in want:
		match k:
			"marks":
				for group in want[k]:
					for id in want[k][group]:
						if not progress.marks.has(group) or id not in progress.marks[group]:
							_fail("missing mark " + group + "/" + id)
			"pieces", "stones":
				for id in want[k]:
					var item: Variant = scene.pieces.get(id, {}).get("state") if k == "pieces" else progress.stones.get(id, {}).get("at")
					if item != want[k][id]:
						_fail("state mismatch " + id)
			"pins", "hidden":
				for id in want[k]:
					if (id in _pin_ids()) != (k == "pins"):
						_fail("incorrect pin visibility " + id)
			_:
				if not facts.has(k) or not _same(facts[k], want[k]):
					_fail("assertion failed " + k)

func _climb(c: Dictionary) -> void:
	var path := out.get_base_dir() + "/adapter.gd"
	if not FileAccess.file_exists(path):
		_fail("missing external climb adapter")
		return
	var adapter: Script = load(path)
	if not adapter or not adapter.can_instantiate():
		_fail("cannot load external climb adapter")
		return
	var mod: RefCounted = adapter.new()
	var spec := c.duplicate(true)
	spec["log_dir"] = out + "/climb-%04d" % step
	if DirAccess.make_dir_recursive_absolute(spec.log_dir) != OK:
		_fail("cannot create climb log directory")
		return
	mod.call("begin", world, spec)
	while failure.is_empty():
		var reply: Dictionary = mod.call("step")
		if reply.get("error", "") != "":
			_fail(str(reply.error))
			break
		if reply.get("done", false):
			break
		if reply.has("info"):
			_note("climb", reply.info)
		await _pulse(reply.get("hold", {}))
	_input_actions({})

# Input.action_press records is_action_just_pressed for the upcoming physics tick.
# Schedule edges between ticks so the instantaneous held state and the tap coincide.
func _next_boundary() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw
