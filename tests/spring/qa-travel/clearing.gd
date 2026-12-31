extends RefCounted
# Test-only observer. Only the player's normal movement controls can move the body.
var driver
var feature: Node3D


func execute(qa, c: Dictionary) -> void:
	driver = qa
	feature = qa.world.call("piece", c.id)
	var expected: String = qa.SCENERY[int(qa.config.stage)]
	if not feature or feature.get_meta("kind", "") != expected or not feature.is_visible_in_tree() or feature.call("state") != "on":
		qa._fail("expected a visible seasonal feature")
		return
	var row: Dictionary = feature.get("row")
	var site: Dictionary = qa._row("props", c.target)
	if site.get("kind") != "dummy" or site.get("arena") != row.arena:
		qa._fail("enemy candidate does not belong to this clearing")
		return
	var pos: Vector3 = qa.world.call("anchor", c.target)
	if not pos.is_equal_approx(qa.world.call("where", site)) or qa.world.call("piece", c.target) or qa.world.call("snapshot").pieces.has(c.target):
		qa._fail("enemy candidate must remain a data-only anchor")
		return
	var gap: float = qa._xz(qa.actor.global_position - feature.global_position).length()
	if gap > 8.5 or feature.collision_layer or feature.collision_mask:
		qa._fail("reach a non-blocking clearing feature within 8.5 m")
		return
	var before: Dictionary = qa.journey.call("snapshot")
	qa.visited[c.id] = true
	qa._note("clearing", {"id": c.id, "target": c.target, "arena": row.arena, "meters": gap,
		"carried": before.carried, "site": qa._xyz(pos)})
	if int(qa.config.stage) >= 3:
		await _space()
	var after: Dictionary = qa.journey.call("snapshot")
	if before.carried != after.carried or before.stacked != after.stacked or not qa._same(before.stones,after.stones) or not qa._same(before.marks.taken,after.marks.taken) or feature.call("state") != "on":
		qa._fail("visiting clearing changed a feature or collected items")


func _space() -> void:
	var arena: Dictionary = driver._row("arenas", feature.get("row").arena)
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
