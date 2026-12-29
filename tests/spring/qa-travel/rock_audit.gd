extends RefCounted
# Test-only observer. Movement and kicks go through the running player's input
# mappings. Object transforms, state, timers, Journey and game data are read-only.

const CASES := ["outside_left","outside_right","outside_back","target_left","target_right","target_back","front","reuse"]
const ANGLES := {"outside_left":-90, "outside_right":90, "outside_back":180,
	"target_left":-90, "target_right":90, "target_back":180, "front":0, "reuse":0}
var driver
var rock: Node3D
var target: Node3D
var rock_name: String
var target_name: String
var targets := []
var begin := 0
var started := -1
var ended := -1
var fired := []
var recovered := {}
var history := []
var accepted := 0


func execute(qa, c: Dictionary) -> void:
	driver = qa
	rock_name = str(c.id)
	target_name = str(c.target)
	rock = qa.world.call("piece",rock_name)
	target = qa.world.call("piece",target_name)
	var expected: String = qa.KICKED[int(qa.config.stage)]
	if not rock or rock.get_meta("kind","") != expected or not target or target.get_meta("kind","") != "dummy":
		qa._fail("rock_suite must name a live stage-specific kicker and dummy")
		return
	if rock.get("row").arena != target.get("row").arena:
		qa._fail("rock_suite dummy is in a different arena")
		return
	if _horizontal(qa.actor.global_position - rock.global_position).length() > 8.5:
		qa._fail("first follow an input route to within 8.5 m of the kickrock")
		return
	var before: Dictionary = qa.journey.call("snapshot")
	targets = qa.world.call("props_of","dummy")
	var observed := [rock] + targets
	for item: Node3D in observed:
		item.connect("state_changed",_observe.bind(str(item.name)))
	for label: String in CASES:
		await _case(label)
		if qa.failure:
			break
	for item: Node3D in observed:
		if is_instance_valid(item):
			item.disconnect("state_changed",_observe.bind(str(item.name)))
	if qa.failure:
		return
	var after: Dictionary = qa.journey.call("snapshot")
	if before.carried != after.carried or before.stacked != after.stacked or not qa._same(before.stones,after.stones) or not qa._same(before.marks.taken,after.marks.taken):
		qa._fail("kicking changed carried, stacked or collected items")
	if accepted != 5:
		qa._fail("expected exactly five accepted rock kicks")
	if not qa.failure:
		qa.n_kick += accepted
		qa._note("rock_suite",{"id":rock_name,"target":target_name,"cases":CASES,
			"accepted":accepted,"carried":before.carried,"end_tick":qa.tick})
		if int(qa.config.stage) >= 3:
			await _space()


func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x,0.0,v.z)


func _observe(state: String, id: String) -> void:
	var stamp := int(driver.tick)
	var note := {"tick":stamp,"id":id,"state":state}
	history.append(note)
	driver._note("rock_change",note)
	if id == rock_name:
		if state == "out":
			if started >= 0:
				driver._fail("rock activated twice before reset")
			started = stamp
		elif state == "set":
			ended = stamp
	elif state == "stunned":
		if id in fired:
			driver._fail("stun was repeated before rock reset")
		fired.append(id)
	elif state == "idle":
		recovered[id] = stamp


func _position(label: String) -> void:
	var lane := _horizontal(target.global_position - rock.global_position).normalized()
	var face := lane.rotated(Vector3.UP,deg_to_rad(float(ANGLES[label])))
	var approach := lane if label.begins_with("outside_") else face
	var stop := rock.global_position - approach * 1.25
	# A run-up and a short walking finish orient the actual character. No rotation writes.
	await driver._move(stop - face * 3.2,{"run":true,"r":0.30,"dy":3.0})
	await driver._idle(18)
	if driver.failure:
		return
	await driver._move(stop,{"run":false,"r":0.20,"dy":1.1})
	await driver._idle(18)


func _kick() -> void:
	await driver._pulse({"kick":1.0})
	if driver.failure:
		return
	if driver.last_frame.get("state","") != "kick":
		driver._fail("no kick state from button press")
		return
	await driver._idle(28)
	if not driver.failure and driver.last_frame.get("state","") != "ground":
		driver._fail("kick did not return to standing")


func _case(label: String) -> void:
	var evidence := {"id":rock_name,"target":target_name,"case":label}
	history = []
	fired = []
	recovered = {}
	started = -1
	ended = -1
	if label != "reuse":
		await _position(label)
	if driver.failure:
		return
	if rock.call("state") != "set" or target.call("state") != "idle" or rock.call("prompt") != "":
		driver._fail("rock/dummy precondition or collectible prompt")
		return
	var offset: Vector3 = rock.global_position - driver.actor.global_position
	var ahead := _horizontal(-driver.actor.global_transform.basis.z).normalized()
	var to_rock := _horizontal(offset)
	var to_dummy := _horizontal(target.global_position - rock.global_position)
	var arc := rad_to_deg(ahead.angle_to(to_rock))
	var direction := rad_to_deg(ahead.angle_to(to_dummy))
	var outside := label.begins_with("outside_")
	var expected := absf(float(ANGLES[label]))
	var should_stun := label in ["front","reuse"]
	begin = driver.tick
	evidence.merge({"actor":driver.last_frame,"distance":offset.length(),"horizontal":to_rock.length(),
		"angle_to_rock":arc,"angle_to_dummy_from_rock":direction,"start":begin})
	driver._note("rock_setup",evidence)
	if offset.length() >= 2.0 or to_rock.length() <= 0.6:
		driver._fail("invalid test distance, must be in reach and outside the underfoot exception")
		return
	if absf(arc - (expected if outside else 0.0)) > 10.0 or absf(direction - expected) > 10.0:
		driver._fail("could not establish required facing via movement")
		return
	await _kick()
	if driver.failure:
		return
	if outside:
		if not history.is_empty() or rock.call("state") != "set" or target.call("state") != "idle":
			driver._fail("rock was kicked from outside the player's strike arc")
			return
	else:
		if started < 0 or rock.call("state") != "out" or (target_name in fired) != should_stun:
			driver._fail("unexpected kickrock activation or selected dummy stun")
			return
		var path: PackedVector3Array = rock.get("path")
		evidence["run_m"] = rock.get("run")
		evidence["path_count"] = path.size()
		evidence["roll_yaw"] = rad_to_deg(rock.rotation.y)
		if path.size() < 2:
			driver._fail("rock activated but did not roll")
			return
		evidence["from"] = driver._xyz(path[0])
		evidence["to"] = driver._xyz(path[-1])
		for item: Node3D in targets:
			if str(item.name) in fired and item.get("row").arena != rock.get("row").arena:
				driver._fail("stun crossed arena boundary")
				return
		if label == "front":
			# Wait until the target is actionable but the rock is still unavailable.
			await driver._idle(started + 210 - driver.tick)
			if driver.failure:
				return
			if target.call("state") != "idle" or rock.call("state") != "out":
				driver._fail("invalid cooldown window")
				return
			var count := history.size()
			evidence["retry_tick"] = driver.tick + 1
			await _kick()
			if driver.failure:
				return
			if history.size() != count or target.call("state") != "idle":
				driver._fail("cooldown retry caused a stun or a new roll")
				return
		await driver._idle(started + 486 - driver.tick)
		if driver.failure:
			return
		evidence["reset_ticks"] = ended - started
		if abs(ended - started - 480) > 1 or rock.call("state") != "set":
			driver._fail("rock did not reset after 8 s at 60 Hz")
			return
		for id in fired:
			if not recovered.has(id) or abs(int(recovered[id]) - started - 180) > 1:
				driver._fail("stun recovery did not match 3 s at 60 Hz")
				return
		accepted += 1
	evidence["changes"] = history
	evidence["stunned"] = fired
	evidence["end"] = driver.tick
	driver._note("rock_case",evidence)

# Start from the actual kick location and reach the center using stick movement.
# Try 16 radial dodges, then follow each declared exit 5 m onto the connected trail, farther if that is still
# inside the clear radius, and return.
func _space() -> void:
	var arena: Dictionary = driver._row("arenas", rock.get("row").arena)
	var center: Vector3 = arena.center
	var back: Vector3 = driver.actor.global_position
	await _recenter(center)
	if driver.failure: return
	for i in 16:
		var v := Vector2.RIGHT.rotated(i*TAU/16.0)
		var start: Vector3 = driver.actor.global_position
		var d: Dictionary = driver._actions(v,false)
		d["dodge"]=1.0
		var tick0: int = driver.tick
		driver.measure()
		await driver._pulse(d)
		if driver.failure: return
		if driver.last_frame.state != "dodge":
			driver._fail("Dodge input ignored")
			return
		await driver._idle(20)
		if driver.failure: return
		var dx: Vector2 = driver._xz(driver.actor.global_position-start)
		var end_state: String = driver.last_frame.state
		await _recenter(center)
		driver.report("evasion", {"arena":arena.id,"index":i,"start":tick0,"meters":dx.length(),
			"advance":dx.dot(v),"end_state":end_state,"returned":not driver.failure})
		if driver.failure: return
	for exit_id in arena.exits:
		if not _walkable(exit_id):
			# A wall or a bridge is a legal exit too. Name it here, a climb plan has to cover it.
			driver._note("exit_not_walked", {"arena":arena.id,"exit":exit_id})
			continue
		var floor_row: Dictionary = driver._row("floors",exit_id)
		var gs: Script = driver.world.get("ground").get_script()
		var curve: Array = gs.call("trace",floor_row.pts,1.0)
		if center.distance_squared_to(_vec(curve[0])) > center.distance_squared_to(_vec(curve[-1])):
			curve.reverse()
		var near: Vector3 = _vec(curve[0])
		var first: int = mini(5,curve.size()-1)
		var turn: int = first
		var tick0: int = driver.tick
		driver.measure()
		await driver._move(near,{"r":0.30,"dy":1.5})
		await driver._move(_vec(curve[turn]),{"r":0.25,"dy":1.5})
		var crossed: Vector3 = driver.actor.global_position
		var actual_dist: float = driver._xz(crossed-center).length()
		# A trail that starts deep inside the arena is still within the clear radius here. Stay on it until the
		# body itself is outside. If the trail ends first, "beyond" is not positive and review fails as before.
		while not driver.failure and actual_dist <= float(arena.clear) and turn < curve.size()-1:
			turn += 1
			await driver._move(_vec(curve[turn]),{"r":0.25,"dy":1.5})
			crossed = driver.actor.global_position
			actual_dist = driver._xz(crossed-center).length()
		var reached_tick: int = driver.tick
		var crossed_floor: String=driver.last_frame.floor
		for i in range(turn-1,first-1,-1): # Come back over the same extra points.
			await driver._move(_vec(curve[i]),{"r":0.25,"dy":1.5})
		await driver._move(near,{"r":0.30,"dy":1.5})
		await _recenter(center)
		driver.report("exit_roundtrip", {"arena":arena.id,"exit":exit_id,"start":tick0,"cross":reached_tick,
			"floor":crossed_floor,"pos":driver._xyz(crossed),"meters":actual_dist,"clear":arena.clear,
			"beyond":actual_dist-float(arena.clear),"returned":not driver.failure})
		if driver.failure: return
	await _recenter(back)

func _walkable(id: String) -> bool:
	for row: Dictionary in driver.world.get("data").floors:
		if row.id == id:
			return row.has("pts")
	return false

func _vec(point) -> Vector3:
	return Vector3(point[0],point[1],point[2])

func _recenter(center: Vector3) -> void:
	await driver._move(center,{"run":false,"r":0.15,"dy":1.5})
	await driver._idle(10)
