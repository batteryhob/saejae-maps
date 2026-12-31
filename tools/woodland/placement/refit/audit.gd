extends SceneTree
## 장부에 적힌 나무, 돌, 하층 식생을 연 맵의 규칙(Land.bars)에 대 본다. 장부와 장면은 바꾸지 않는다.
## godot --headless --path <사본> --script audit.gd -- <맵> <결과.json>
## 지면 격자는 <결과.json>.ground에 float32로 적는다. 물이 흐르는 맵은 실제 물가 단면도 함께 적는다.
const Land = preload("res://src/geo/land.gd")
const Siting = preload("res://art/shared/siting.gd")
const Water = preload("res://src/geo/water.gd")
var out := {}

func _initialize():
	_run.call_deferred()

func _run():
	var arg := OS.get_cmdline_user_args()
	if arg.size() != 2 or change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(2)
		return
	await scene_changed
	if not current_scene.snapshot().playable:await current_scene.playable
	for tick in 4:await physics_frame
	var f := FileAccess.open(arg[1], FileAccess.WRITE)
	if out.is_empty() or not f:
		push_error("No forest to audit on " + arg[0])
		quit(3)
		return
	f.store_string(JSON.stringify(out, "", true, true))
	f.close()
	f = FileAccess.open(arg[1] + ".ground", FileAccess.WRITE)
	f.store_buffer(current_scene.ground.heights.to_byte_array())
	f.close()
	print("AUDIT ", arg[0], " ", out.trees.size(), " ", out.stones.size(), " ", out.herbs.size())
	quit()

func _sections(stage) -> Array:
	var cuts := []
	var water = Water.of(stage)
	for river in water.rivers():
		for reach in river.reaches:
			var prev := {}
			for cut in water.sections(reach):
				var a: Vector3 = cut.left
				var b: Vector3 = cut.right
				var steps := 1 if prev.is_empty() else maxi(1, ceili(maxf(a.distance_to(prev.left), b.distance_to(prev.right)) / .25))
				for i in steps:
					var l := a.lerp(prev.get("left", a), float(i) / steps)
					var r := b.lerp(prev.get("right", b), float(i) / steps)
					cuts.append([l.x, l.z, r.x, r.z])
				prev = cut
	return cuts

# 관찰 지점의 눈과 카메라에서 단서까지. land.gd의 _add_sight과 같은 선이고 어느 쌍인지 이름을 남긴다.
func _sights(stage, land) -> Array:
	var rows := []
	for beat: Dictionary in stage.data.beats:
		for id: String in beat.see:
			var goal: Vector3 = land._target(stage, id)
			var feet: Vector3 = beat.pos
			var way := Vector3(goal.x - feet.x, 0., goal.z - feet.z).normalized()
			var lens: Vector3 = feet - way * Land.EYES[1].x + Vector3.UP * Land.EYES[1].y
			var eyes := [[feet.x, feet.y + 1.6, feet.z]]
			if land._clear(lens, goal):eyes.append([lens.x, lens.y, lens.z])
			rows.append({"pair": beat.id + "-" + id, "goal": [goal.x, goal.y, goal.z], "eyes": eyes})
	return rows

# 이 자리에 두면 안 되는 까닭. built는 관문이나 기도굴이 지키는 자리라 장부에 적혀 있어도 게임이 심지 않는다는 뜻이다.
func _why(land, built, at: Vector3, what: String, size: Vector2) -> Array:
	var why := Array(land.bars(at.x, at.z, what, size))
	if built and built.takes(at):why.append("built")
	return why

func plan_sites(site):
	var land = Land.of(site.stage)
	var built = site.get("footprint") # art/shared/footprint.gd. 건물을 합치기 전 판에는 없다
	var guard = Siting.new(land)
	var ground = site.ground
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % site.index))
	site.layout = preload("res://art/shared/grove_layout.gd").new(site.index, site.clearance)
	var pinned := []
	for row in site.stage.data.solids:
		if row.kind == "pine":
			for at in row.at:pinned.append(Vector2(at[0], at[2]))
	var family := {}
	var trees := []
	for n in plan.trees.size():
		var row = plan.trees[n]
		var key: String = row[0]
		var p := Vector2(row[1], row[2])
		var h: float = ground.height(p.x, p.y) - .10 - minf(.72, site._slope(p).length() * .53)
		var pose: Transform3D = site.layout.pose(Transform3D(Basis(Vector3.UP, row[4]).scaled(Vector3.ONE * row[3]), Vector3(p.x, h, p.y)))
		if not family.has(key):
			var most := Vector2.ZERO
			for lod in 3:
				most = most.max(guard._size(site._mesh("%s_%d_%s" % [key.get_slice("_", 0), lod, key.get_slice("_", 2)]), true))
			family[key] = most
		var at := Vector2(pose.origin.x, pose.origin.z)
		var wide: float = Vector2(pose.basis.x.x, pose.basis.x.z).length()
		var size := Vector2(family[key].x * wide, family[key].y * pose.basis.y.y)
		var fixed := false
		for q: Vector2 in pinned:fixed = fixed or q.distance_to(p) < .05
		trees.append({"key": key, "row": n, "fixed": fixed,
			"src": [row[1], row[2]], "scale": row[3], "angle": row[4], "x": at.x, "y": pose.origin.y, "z": at.y, "r": size.x, "h": size.y,
			"full": [family[key].x * float(row[3]), family[key].y * float(row[3])], "ground": ground.height(at.x, at.y),
			"moved": site.layout.moves.has(p), "why": _why(land, built, pose.origin, "tree", size)})
	var stones := []
	for n in plan.stones.size():
		var row = plan.stones[n]
		var p := Vector2(row[1], row[2])
		var amount: float = site.clearance.stones.get(p, 1.)
		if row[0] == "berry" or amount <= 0.:continue
		var size: Vector2 = guard._size(site._mesh(row[0]), false) * float(row[3]) * amount
		stones.append({"key": row[0], "row": n, "src": [row[1], row[2]], "x": p.x, "z": p.y, "r": size.x,
			"ground": ground.height(p.x, p.y), "why": _why(land, built, Vector3(p.x, ground.height(p.x, p.y), p.y), "rock", size)})
	var herbs := []
	var plants: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/shared/edge/%s.json" % site.index))
	for n in plants.herbs.size():
		var row = plants.herbs[n]
		var size: Vector2 = guard._size(site._mesh(row[0]), true) * float(row[4])
		herbs.append({"key": row[0], "row": n, "x": row[1], "y": row[2], "z": row[3], "ground": ground.height(row[1], row[3]),
			"why": Array(land.bars(row[1], row[3], "low", size))})
	out = {"map": site.index, "trees": trees, "stones": stones, "herbs": herbs, "banks": _sections(site.stage), "sights": _sights(site.stage, land),
		"ground": [ground.origin.x, ground.origin.y, ground.cell, ground.size.x, ground.size.y]}
