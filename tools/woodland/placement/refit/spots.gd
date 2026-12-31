extends SceneTree
## 옮겨야 할 나무마다 근처에서 게임 규칙(Land.bars)이 허용하는 자리를 가까운 순서로 적는다. 고르는 일은 refit.py가 한다.
## godot --headless --path <사본> --script spots.gd -- <맵> <일감.json> <후보.json>
## 일감은 [{"id","key","scale","angle","x","z","r","h","reach"}...], 결과는 id마다 {"here": 지금 자리, "spots": [자리...]}다.
## 자리는 [x, z, y, 경사, 길까지, 표시, 길 바탕, 비운 자리, 물가까지, 뿌리 당김, 뿌리 깊이]다.
const Land = preload("res://src/geo/land.gd")
const STEP := .5
var done := false

func _initialize():
	_run.call_deferred()

func _run():
	if change_scene_to_file("res://maps/%s.tscn" % OS.get_cmdline_user_args()[0]) != OK:
		quit(2)
		return
	await scene_changed
	if not current_scene.snapshot().playable:await current_scene.playable
	for tick in 4:await physics_frame
	quit(0 if done else 3)

# 나무를 세우는 높이와 뿌리 맞춤은 grove.gd의 _woodland, _submit과 같다.
func _spot(site, land, task: Dictionary, q: Vector2) -> Array:
	var here: Dictionary = land.at(q.x, q.y)
	var slope: float = site._slope(q).length()
	var mask: Color = site._reserve_cell(q)
	var pose := Transform3D(Basis(Vector3.UP, task.angle).scaled(Vector3.ONE * task.scale),
		Vector3(q.x, site.ground.height(q.x, q.y) - .10 - minf(.72, slope * .53), q.y))
	var shape: String = task.key.get_slice("_", 0) + "_" + task.key.get_slice("_", 2)
	var root := Color(0, 0, 0)
	if site.root_fitter.ROOT_ENDS.has(shape):root = site.root_fitter.fit(shape, pose, site.ground)
	return [q.x, q.y, pose.origin.y, slope, minf(here.edge, 99.), here.area, mask.r, mask.b,
		minf(here.water.get("shore", 99.), 99.), root.r, root.g]

# 정자는 맵 데이터에 없어 Land.bars가 모른다. 이미 놓인 지물로 알려 주면 수관이 지붕에 닿을 자리가 solid로 빠진다.
func _add_annex(land, house: Node3D):
	var box := AABB()
	for part in house.find_children("*", "CollisionShape3D", true, false):
		box = box.merge(part.transform * part.shape.get_debug_mesh().get_aabb())
	var half := box.position.abs().max(box.end.abs())
	land._solids.append([Vector2(house.global_position.x, house.global_position.z), house.global_rotation_degrees.y, half.x, half.z])

func plan_sites(site):
	var arg := OS.get_cmdline_user_args()
	var land = Land.of(site.stage)
	var built = site.get("footprint") # 관문과 기도굴이 지키는 자리에 옮기면 게임이 심지 않는다
	var house: Node3D = site.stage.piece("annex")
	if house:_add_annex(land, house)
	var tasks: Array = JSON.parse_string(FileAccess.get_file_as_string(arg[1]))
	var out := {}
	for task: Dictionary in tasks:
		var from := Vector2(task.x, task.z)
		var ring := []
		var n := ceili(task.reach / STEP)
		for j in range(-n, n + 1):
			for i in range(-n, n + 1):
				var off := Vector2(i, j) * STEP
				if off.length() <= task.reach:ring.append(off)
		ring.sort_custom(func(a, b): return [a.length_squared(), a.angle()] < [b.length_squared(), b.angle()])
		var rows := []
		for off: Vector2 in ring:
			var q := from + off
			if site.bounds.grow(-1.6).has_point(q) and land.bars(q.x, q.y, "tree", Vector2(task.r, task.h)).is_empty():
				var spot := _spot(site, land, task, q)
				if not built or not built.takes(Vector3(q.x, spot[2], q.y)):rows.append(spot)
		out[str(int(task.id))] = {"here": _spot(site, land, task, from), "spots": rows}
	var f := FileAccess.open(arg[2], FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "", true, true))
	f.close()
	done = true
	print("SPOTS ", site.index, " ", tasks.size())
