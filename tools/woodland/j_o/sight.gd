extends SceneTree
## 게임이 비워 둔 공간을 선분으로 내보낸다. Land는 나무를 원통으로 어림하므로, 실제 모델의 면은 sight.cpp가 이 선분으로 다시 잰다.
## 시선은 관찰 지점의 눈과 카메라, 걸으며 내다보는 길, 구성표의 조망이다. 나머지는 몸이나 공이 드는 자리에 세운 기둥이다.
const Land = preload("res://src/geo/land.gd")
const Ground = preload("res://src/geo/ground.gd")
var stage
var land
var bundles := {}  # 이름 → [ax, ay, az, bx, by, bz, 굵기, ...]


func _initialize():
	_run.call_deferred()


func _run():
	var arg := OS.get_cmdline_user_args()
	var table = load(get_script().resource_path.get_base_dir().path_join("scenes.gd"))
	if arg.size() != 2 or not table.MAPS.has(arg[0]) or change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(2)
		return
	await scene_changed
	stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	await physics_frame
	land = Land.of(stage)
	for row in table.MAPS[arg[0]].views:
		var goal: Vector3 = land._target(stage, row[2]) if row[2] is String else row[2]
		land._add_sight(Vector3(row[0], _h(Vector2(row[0], row[1])), row[1]), goal)
	land._look()
	for line: Array in land._lines:
		_ray(line[0], line[1], line[2], 0.)
	_roads()
	_yards()
	_walls()
	_gaps(table, arg[0])
	var out := FileAccess.open(arg[1], FileAccess.WRITE)
	if not out:
		quit(3)
		return
	# 맵이 세운 소나무는 검사할 장식이 아니다.
	var fixed := PackedFloat32Array()
	for row in stage.data.solids:
		if row.kind == "pine":
			for at in row.at:
				fixed.append_array([at[0], at[2]])
	out.store_32(fixed.size() / 2)
	out.store_buffer(fixed.to_byte_array())
	out.store_32(bundles.size())
	for key: String in bundles:
		out.store_pascal_string(key)
		out.store_32(bundles[key].size() / 7)
		out.store_buffer(bundles[key].to_byte_array())
		print("RAYS ", key, " ", bundles[key].size() / 7)
	out.close()
	quit()


func _h(p: Vector2) -> float:
	return stage.ground.height(p.x, p.y)


func _ray(key: String, a: Vector3, b: Vector3, thick: float):
	if not bundles.has(key):
		bundles[key] = PackedFloat32Array()
	bundles[key].append_array([a.x, a.y, a.z, b.x, b.y, b.z, thick])


func _post(key: String, p: Vector2, low: float, high: float, thick: float):
	var y := _h(p)
	_ray(key, Vector3(p.x, y + low, p.y), Vector3(p.x, y + high, p.y), thick)


## 길의 폭 안에는 몸이, 길 둘레의 원에는 카메라가 든다.
func _roads():
	for road in land._roads:
		if not road.poly.is_empty():
			for x in range(int(road.box.position.x), int(road.box.end.x) + 1):
				for z in range(int(road.box.position.y), int(road.box.end.y) + 1):
					if road.edge(Vector2(x, z)) < -.3:
						_post("walk", Vector2(x, z), .35, 2.6, .5)
			continue
		var a := Vector2(road.a.x, road.a.z)
		var b := Vector2(road.b.x, road.b.z)
		var side := (b - a).normalized().orthogonal()
		var wide := maxf(maxf(road.left.x, road.right.x), 1.)
		for i in range(-ceili(wide), ceili(wide) + 1):
			for t in [0., .5]:
				var p: Vector2 = a.lerp(b, t) + side * i
				if road.edge(p) < -.3:
					_post("walk", p, .35, 2.6, .5)
		for eye: Vector2 in Land.EYES:
			for k in 12:
				var q := a + Vector2.from_angle(TAU * k / 12.) * eye.x
				_ray("camera", Vector3(q.x, road.a.y + eye.y - .15, q.y), Vector3(q.x, road.a.y + eye.y + .15, q.y), .2)


func _disc(key: String, c: Vector2, r: float, step: float, low: float, high: float):
	var n := ceili(r / step)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			var d := Vector2(x, z) * step
			if d.length() <= r:
				_post(key, c + d, low, high, step * .5)


## 전투터의 비우는 원은 높은 가지까지, 물건 곁은 몸 높이까지 비운다. 잎과 눈더미를 차는 부채꼴은 전투터 안에 있다.
func _yards():
	var heaps := {}
	for row in stage.data.props:
		if row.kind in ["leaf", "snow", "fire", "kickrock", "splash"]:
			heaps[row.arena] = Vector2(row.pos.x, row.pos.z)
	for row in stage.data.arenas:
		_disc("arena", Vector2(row.center.x, row.center.z), row.clear, 1.5, .3, 9.)
	for row in stage.data.props:
		var p: Vector3 = stage.where(row)
		if row.kind == "dummy" and heaps.has(row.arena):
			# 공이 7 m까지 구르며 넓어지는 자리
			var from: Vector2 = heaps[row.arena]
			var way := (Vector2(p.x, p.z) - from).normalized()
			for i in range(0, 8):
				for j in range(-4, 5):
					if absf(j) <= 1.3 + .55 * i:
						_post("kick", from + way * i + way.orthogonal() * j, .1, 3., .5)
		elif row.kind != "hint" and not row.pos is String:
			_disc("prop", Vector2(p.x, p.z), 4.5 if row.kind == "portal" else 2.6, .9, .3, 2.6)


## 벽 앞에서 오르는 몸과 물러난 카메라, 벽 위로 올라서는 자리
func _walls():
	for row in stage.data.walls:
		for n in range(1, row.line.size()):
			var a := Vector2(row.line[n - 1][0], row.line[n - 1][1])
			var b := Vector2(row.line[n][0], row.line[n][1])
			var way := (b - a).normalized()
			var back := way.orthogonal() if way.orthogonal().cross(way) > 0. else -way.orthogonal()
			for i in ceili(a.distance_to(b) / 1.5):
				var t := minf(1., i * 1.5 / a.distance_to(b))
				var p := a.lerp(b, t)
				var foot := lerpf(row.line[n - 1][2], row.line[n][2], t)
				var rim := lerpf(row.line[n - 1][3], row.line[n][3], t)
				for away: float in [1., 3., 5., 7., 9.]:
					var q := p - back * away
					_ray("climb", Vector3(q.x, foot + .4, q.y), Vector3(q.x, rim + 1.5, q.y), .7)
				for away: float in [.7, 1.8, 2.7]:
					var q := p + back * away
					_ray("climb", Vector3(q.x, rim + .3, q.y), Vector3(q.x, rim + 2.6, q.y), .5)


## 빠져나오는 틈과 걷는 언 개울
func _gaps(table, m: String):
	for row in table.MAPS[m].gaps:
		var from := Vector2(row[0], row[1])
		var to := Vector2(row[-3], row[-2])
		for t in ceili(from.distance_to(to) / 2.) + 1:
			_disc("gap", from.move_toward(to, 2. * t), row[-1], 1., .25, 2.4)
	var fills: Array = table.FILLS.get(m, [])
	for ridge in stage.data.ridges:
		var number := str(ridge.id).trim_prefix(m + "_r_f")
		if fills.is_empty() or not number.is_valid_int() or int(number) < fills[0] or int(number) > fills[1]:
			continue
		for i in range(1, ridge.pts.size()):
			var a := Vector2(ridge.pts[i - 1][0], ridge.pts[i - 1][2])
			var b := Vector2(ridge.pts[i][0], ridge.pts[i][2])
			for t in ceili(a.distance_to(b)) + 1:
				for j in range(-2, 3):
					_post("gap", a.move_toward(b, t) + (b - a).normalized().orthogonal() * j, .25, 2.4, .5)
	if not land.water.rivers().is_empty():
		return
	for row in stage.data.floors:
		if row.kind != "stream":
			continue
		var track: Array = Ground.trace(row.pts, 1.)
		for i in range(1, track.size()):
			var a := Vector2(track[i - 1][0], track[i - 1][2])
			var side := (Vector2(track[i][0], track[i][2]) - a).normalized().orthogonal()
			for j in range(-ceili(track[i][4]), ceili(track[i][5]) + 1):
				_post("ice", a + side * j, .1, 8., .5)
