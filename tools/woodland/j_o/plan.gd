extends SceneTree
## 4스테이지 가을 J–L과 5스테이지 겨울 M–O의 나무, 돌, 덤불, 낮은 포기를 한 번에 정한다.
## 어디에 모으고 어디를 비울지는 scenes.gd의 구성표가, 놓아도 되는지는 실제 맵의 Land가 정한다. 뒤의 맞춤은 다시 옮기지 않고 빼기만 한다.
const Land = preload("res://src/geo/land.gd")
const Siting = preload("res://art/shared/siting.gd")
const FIT = preload("res://art/shared/grove_layout.gd")
const CELL := 10.
const BIN := 24.
const TAKEN := Land.KEEP | Land.CLIFF | Land.BRINK | Land.WATER
const SUNWARD := Vector2(-.5682, .8229)  # 지면에서 해를 보는 쪽. grove.gd의 _shelter()와 같다
const RUFFLE := .42  # 해질녘의 단풍과 황엽은 수관 셰이더가 잎 뭉치를 이만큼까지 밀어낸다. survey.gd와 같은 값이다
const STUBBORN: Array[String] = ["invalid", "edge", "slope", "path", "brink", "arena", "kick"]  # 크기를 바꿔도 풀리지 않는 까닭
var site
var land
var guard
var sea := -INF  # 이 높이 아래는 떨어진 사람을 돌려보내는 곳이다. O의 구름바다에 숲이 뜨지 않게 아무것도 두지 않는다
var scene: Dictionary
var fills: Array
var woods: Dictionary
var rng := RandomNumberGenerator.new()
var broad := FastNoiseLite.new()  # 45 m 안팎. 길가에 나무가 서는 구간과 트인 구간을 가른다
var close := FastNoiseLite.new()  # 18 m 안팎. 숲 안의 무리와 빈틈
var patches := []
var patch_bins := {}
var holds := []  # [한쪽 끝, 다른 끝, 반지름]
var roots := {}
var debris := {}
var afoot := {}  # 8 m 칸 → 가장 가까운 길까지의 거리. 80 m까지만 적는다
var trees := []
var young := []
var herbs := []
var stones := []
var shrubs := []
var samples := []
var assets := {}
var sizes := {}
var named := []  # 구성표가 부른 나무의 실제 자리
var perches := []  # 벽 윗면에 선 소나무 [표의 x, z, 실제 x, y, z]. art/shared/groves의 줄과 같다
var boughs := {}  # 모델 → 방위와 거리마다 가장 낮은 가지의 높이
var done := false


func _initialize():
	_run.call_deferred()


func _run():
	var arg := OS.get_cmdline_user_args()
	var table = load(get_script().resource_path.get_base_dir().path_join("scenes.gd"))
	if arg.size() != 2 or not table.MAPS.has(arg[0]):
		quit(2)
		return
	scene = table.MAPS[arg[0]]
	fills = table.FILLS.get(arg[0], [])
	woods = table.WOODS
	if change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(3)
		return
	await scene_changed
	if not current_scene.snapshot().playable:
		await current_scene.playable
	await physics_frame
	if not site or not done or trees.is_empty() or young.is_empty() or herbs.is_empty() or stones.is_empty():
		push_error("No complete plan for " + arg[0])
		quit(4)
		return
	var folder := arg[1]
	var contact = load(get_script().resource_path.get_base_dir().path_join("../placement/runtime/contact.gd"))
	var adults := {}
	for row in trees:
		adults[Vector2(row[1], row[2])] = true
	if contact.bake(folder.path_join("contact.res"), site.stage, assets, samples, adults) != OK:
		quit(5)
		return
	var stats = guard.stats()
	stats.selected = {"trees": trees.size(), "young": young.size(), "herbs": herbs.size(), "outcrops": stones.size() - shrubs.size()}
	if not shrubs.is_empty():
		stats.selected.shrubs = shrubs.size()
	var out := {
		"siting": {"map": site.index, "version": 2, "stats": stats, "trees": trees, "stones": stones},
		"edge": {"young": young, "herbs": herbs},
		"groves": perches,
		"banks": _banks(),
		"groups": {"named": named, "patches": patches.map(func(t): return [t.id, t.wood, t.c.x, t.c.y, t.r.x, t.r.y, t.turn, t.n]),
			"holds": holds.map(func(h): return [h[0].x, h[0].y, h[1].x, h[1].y, h[2]])},
	}
	for key: String in out:
		var file := FileAccess.open(folder.path_join(key + ".json"), FileAccess.WRITE)
		if not file:
			quit(6)
			return
		file.store_string(JSON.stringify(out[key], "", true, true) + "\n")
		file.close()
	print("PLAN ", site.index, " ", stats)
	quit()


# grove.gd가 놓은 실제 모델과 자세를 받아 접지 음영을 굽는다.
func survey_instance(key: String, mesh: Mesh, pose: Transform3D, data: Color, stone: bool, crest := false, locked := false):
	if not assets.has(mesh):
		assets[mesh] = assets.size()
	samples.append([key, assets[mesh], pose, data, stone, crest, locked])


# 실제 물의 양쪽 물가. 물이 없는 맵은 빈 배열이다.
func _banks() -> Array:
	var cuts := []
	for river in land.water.rivers():
		for reach in river.reaches:
			var prev := {}
			for cut in land.water.sections(reach):
				var a: Vector3 = cut.left
				var b: Vector3 = cut.right
				if not prev.is_empty():
					var steps := ceili(maxf(a.distance_to(prev.left), b.distance_to(prev.right)) / .25)
					for i in range(1, steps):
						var l := a.lerp(prev.left, float(i) / steps)
						var r := b.lerp(prev.right, float(i) / steps)
						cuts.append([l.x, l.z, r.x, r.z])
				cuts.append([a.x, a.z, b.x, b.z])
				prev = cut
	return cuts


# 지형 ----------------------------------------------------------------------

func _h(p: Vector2) -> float:
	return site.ground.height(p.x, p.y)


func _ring(p: Vector2, reach: float) -> float:
	var sum := 0.
	for k in 8:
		sum += _h(p + Vector2.from_angle(k * TAU / 8.) * reach)
	return sum / 8.


func _lie(p: Vector2) -> Vector2:
	return Vector2(_h(p + Vector2(6., 0.)) - _h(p - Vector2(6., 0.)), _h(p + Vector2(0., 6.)) - _h(p - Vector2(0., 6.))) / 12.


## 군락 하나가 앉는 땅의 꼴. 구성표의 cloth 열쇠와 같다.
func _form(p: Vector2) -> String:
	var y := _h(p)
	var wide := _ring(p, 32.)
	var grad := _lie(p)
	if wide < y - 7.:
		return "ridge"
	if wide > y + 9. and _ring(p, 10.) > y + 1.5:
		return "hollow"
	if grad.length() > .66:
		return "scarp"
	if grad.length() < .17:
		return "terrace"
	return "sun" if grad.dot(SUNWARD) < 0. else "shade"


## 가장 가까운 길이 뻗은 쪽. 마당이면 등고선을 따른다.
func _along(p: Vector2) -> Vector2:
	var best := INF
	var way := Vector2.ZERO
	for n: int in land._by_road.get(Land._tile(p), []):
		var road = land._roads[n]
		var gap: float = road.edge(p)
		if road.poly.is_empty() and gap < best:
			best = gap
			way = Vector2(road.b.x - road.a.x, road.b.z - road.a.z).normalized()
	return way if way != Vector2.ZERO else _lie(p).orthogonal().normalized()


func _survey_roads():
	for n in land._roads.size():
		var road = land._roads[n]
		var a := Vector2(road.a.x, road.a.z)
		var b := Vector2(road.b.x, road.b.z)
		if not road.poly.is_empty():
			a = road.box.get_center()
			b = a
		elif n % 3:
			continue
		var home := Vector2i((a / 8.).floor())
		for z in range(-10, 11):
			for x in range(-10, 11):
				var cell := home + Vector2i(x, z)
				var mid := (Vector2(cell) + Vector2(.5, .5)) * 8.
				var gap := mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, a, b))
				if gap < afoot.get(cell, 80.):
					afoot[cell] = gap


func _from_road(p: Vector2) -> float:
	return afoot.get(Vector2i((p / 8.).floor()), 80.)


# 군락 ----------------------------------------------------------------------

func _draw(table: Dictionary) -> String:
	var sum := 0.
	for key in table:
		sum += table[key]
	var v := rng.randf() * sum
	for key: String in table:
		v -= table[key]
		if v <= 0.:
			return key
	return table.keys()[-1]


func _patch(id: String, wood: String, c: Vector2, r: Vector2, turn: float, level: int):
	var n := patches.size()
	patches.append({"id": id, "wood": wood, "c": c, "r": r, "turn": rad_to_deg(turn), "cs": cos(turn), "sn": sin(turn), "level": level, "n": 0})
	var reach := maxf(r.x, r.y) * 1.3
	var low := Vector2i(((c - Vector2.ONE * reach) / BIN).floor())
	var high := Vector2i(((c + Vector2.ONE * reach) / BIN).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			patch_bins.get_or_add(Vector2i(x, z), []).append(n)


## 이 자리를 맡은 군락과 그 안에서의 깊이. 비운 곳, 이름 붙은 군락, 땅의 꼴로 정한 군락의 차례다.
func _patch_at(p: Vector2) -> Array:
	var wobble := .30 * close.get_noise_2dv(p * .8 + Vector2(311., 97.))
	var best := [null, INF]
	var level := -1
	for n: int in patch_bins.get(Vector2i((p / BIN).floor()), []):
		var t: Dictionary = patches[n]
		if t.level < level:
			continue
		var d: Vector2 = p - t.c
		var q: float = (Vector2(d.x * t.cs + d.y * t.sn, d.y * t.cs - d.x * t.sn) / t.r).length() + wobble
		if q < 1. and (t.level > level or q < best[1]):
			best = [t, q]
			level = t.level
	return best


func _patches():
	for row in scene.open:
		_patch(row[0], "open", Vector2(row[1], row[2]), Vector2(row[3], row[4]), deg_to_rad(row[5]), 2)
	for row in scene.stands:
		_patch(row[0], row[1], Vector2(row[2], row[3]), Vector2(row[4], row[5]), deg_to_rad(row[6]), 1)
	var step := 33.
	var box: Rect2 = site.bounds
	for j in ceili(box.size.y / step):
		for i in ceili(box.size.x / step):
			var c := box.position + Vector2(i + .5, j + .5) * step + Vector2(rng.randf_range(-12., 12.), rng.randf_range(-12., 12.))
			var r := Vector2(rng.randf_range(18., 30.), rng.randf_range(12., 21.))
			if not box.has_point(c):
				continue
			var table: Dictionary = scene["crown" if _h(c) > scene.get("high", INF) else "cloth"][_form(c)]
			var wood := _draw(table)
			# 이웃한 두 군락이 같은 숲이면 다시 고른다.
			for _n in 3:
				if not patches.any(func(t): return t.wood == wood and t.level == 0 and t.c.distance_to(c) < 48.):
					break
				wood = _draw(table)
			var grad := _lie(c)
			_patch("", wood, c, r, grad.orthogonal().angle() if grad.length() > .1 else rng.randf() * PI, 0)


# 나무 ----------------------------------------------------------------------

func _add(key: String, p: Vector2, s: float, angle: float, space: float, sapling: bool):
	var cell := Vector2i((p / CELL).floor())
	roots.get_or_add(cell, []).append([p, key, s, space])
	if sapling:
		young.append([key.get_slice("_", 0), p.x, p.y, s, angle, int(key.get_slice("_", 2))])
	else:
		trees.append([key, p.x, p.y, s, angle])


func _family(key: String) -> Vector2:
	if not sizes.has(key):
		var size := Vector2.ZERO
		for lod in 3:
			size = size.max(guard._size(site._mesh("%s_%d_%s" % [key.get_slice("_", 0), lod, key.get_slice("_", 2)]), true))
		if _ruffled(key):
			size += Vector2.ONE * RUFFLE
		sizes[key] = size
	return sizes[key]


func _ruffled(key: String) -> bool:
	return key.get_slice("_", 0) in ["maple", "gold"]


const FACES := 16
const HEADROOM := 2.7  # 길 위로 뻗은 가지 밑에 남기는 높이
const SHOULDER := .5  # 길 밖으로 이만큼까지 함께 본다. sight.gd가 세우는 걷는 기둥의 굵기와 같다


## 줄기에서 본 방위와 거리마다 가장 낮은 잎과 가지. Land는 수관을 원통으로 보아 처진 가지를 모른다.
func _bough(key: String) -> PackedFloat32Array:
	if boughs.has(key):
		return boughs[key]
	var low := PackedFloat32Array()
	low.resize(FACES * 16)
	low.fill(INF)
	for lod in 3:
		var mesh: Mesh = site._mesh("%s_%d_%s" % [key.get_slice("_", 0), lod, key.get_slice("_", 2)])
		for i in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				for push: float in [0., RUFFLE] if _ruffled(key) else [0.]:
					var tip := v + Vector3(v.x, .4 * (v.y - 4.6), v.z).normalized() * push
					var r := int(Vector2(tip.x, tip.z).length() * 2.)
					var n := posmod(int(floor(atan2(tip.z, tip.x) / TAU * FACES)), FACES) * 16 + mini(r, 15)
					low[n] = minf(low[n], tip.y)
	boughs[key] = low
	return low


## 이 몸으로 섰을 때 길 위로 처지는 가지가 있는가. 이웃한 방위까지 함께 본다.
func _droops(key: String, p: Vector2, s: float, turn: float) -> bool:
	var low := _bough(key)
	var reach := (_family(key).x + .5) * s
	var foot := _h(p) - .10 - minf(.72, site._slope(p).length() * .53)
	var near := []
	for n: int in land._by_road.get(Land._tile(p), []):
		if land._roads[n].edge(p) < reach + SHOULDER:
			near.append(land._roads[n])
	if near.is_empty():
		return false
	var n := ceili(reach)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			var d := Vector2(x, z)
			if d.length() > reach or not near.any(func(road): return road.edge(p + d) < SHOULDER):
				continue
			var face := floori((d.angle() + turn) / TAU * FACES)
			for spread in [-1, 0, 1]:
				for ring in [-1, 0, 1]:
					var y: float = low[posmod(face + spread, FACES) * 16 + clampi(int(d.length() / s * 2.) + ring, 0, 15)]
					if foot + y * s < _h(p + d) + HEADROOM:
						return true
	return false


## 낮은 가지가 길을 피하는 방위를 고른다. 없으면 INF다.
func _turn(key: String, p: Vector2, s: float) -> float:
	var first := rng.randf() * TAU
	for k in 12:
		var turn := fposmod(first + TAU * k * 5. / 12., TAU)
		if not _droops(key, p, s, turn):
			return turn
	return INF


func _neighbours(p: Vector2, grid: Dictionary) -> Array:
	var all := []
	var id := Vector2i((p / CELL).floor())
	for y in range(-1, 2):
		for x in range(-1, 2):
			all.append_array(grid.get(id + Vector2i(x, y), []))
	return all


## 빠져나오는 틈에서 spare 안인가.
func _held(p: Vector2, spare: float) -> bool:
	for row: Array in holds:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, row[0], row[1])) < row[2] + spare:
			return true
	return false


## 세 거리 단계 중 가장 큰 수관으로 자리를 묻는다. 시선이나 카메라에 걸리면 크기를 바꿔 다시 묻는다.
func _fit(key: String, p: Vector2, amount: float, steps: Array) -> float:
	var dims := _family(key)
	for f: float in steps:
		var s := minf(amount * f, 5.92 / dims.x)
		if s < .40:
			continue
		guard.checked += 1
		var reasons: PackedStringArray = land.bars(p.x, p.y, "tree", dims * s)
		if reasons.is_empty():
			guard.accepted.tree += 1
			return s
		for why in reasons:
			guard.rejected[why] = guard.rejected.get(why, 0) + 1
		for why in STUBBORN:
			if why in reasons:
				return 0.
	return 0.


func _stand(p: Vector2, wood: Dictionary, space: float) -> bool:
	var used := {}
	var near := INF
	var kin := ""
	var crowded := false
	for other: Array in _neighbours(p, roots):
		var dist := p.distance_to(other[0])
		if dist < 2.8:
			return false
		if dist < 9.:
			used[other[1]] = true
		if dist < near:
			near = dist
			kin = other[1].get_slice("_", 0)
		crowded = crowded or dist < .5 * (space + other[3])
	var sapling: bool = near < 6.6 and rng.randf() < wood.young
	if crowded and not sapling:
		return false
	var kind := kin if near < 11. and wood.mix.has(kin) and rng.randf() < .42 else _draw(wood.mix)
	for k: String in [kind, _draw(wood.mix)]:
		var first := rng.randi_range(0, 2)
		for j in 3:
			var key := "%s_0_%d" % [k, (first + j) % 3]
			if used.has(key):
				continue
			var amount := rng.randf_range(.42, .58) if sapling else lerpf(wood.size[0], wood.size[1], pow(rng.randf(), .85))
			var s := _fit(key, p, amount, [1.] if sapling else [1., .84, 1.18, .72])
			if s > 0.:
				var turn := _turn(key, p, s)
				if turn == INF:
					guard.accepted.tree -= 1
					guard.rejected["bough"] = guard.rejected.get("bough", 0) + 1
					break
				_add(key, p, s, turn, 5.6 if sapling else space, sapling)
				return true
			break
	return false


## 구성표가 부른 홀로 선 나무. 적은 자리에서 시작해 12 m 안에서 설 수 있는 가장 가까운 자리를 찾는다.
func _mark(row: Array) -> bool:
	var home := Vector2(row[1], row[2])
	for ring in 17:
		for k in (1 if not ring else 6 + 2 * ring):
			var p := home + Vector2.from_angle(TAU * k / (6 + 2 * ring) + .7 * ring) * .75 * ring
			var here: Dictionary = land.at(p.x, p.y)
			if here.edge < 1.6 or here.area & TAKEN or site._slope(p).length() > .70 or _held(p, 4.5) or _h(p) < sea:
				continue
			var used := {}
			var free := true
			for other: Array in _neighbours(p, roots):
				var dist := p.distance_to(other[0])
				free = free and dist > 4.2
				if dist < 9.:
					used[other[1]] = true
			for v in 3:
				var key := "%s_0_%d" % [row[0], (v + absi(int(row[1]))) % 3]
				if not free or used.has(key):
					continue
				var s := _fit(key, p, row[3], [1., .92, 1.10, .84, .74])
				var turn := _turn(key, p, s) if s > 0. else INF
				if turn < INF:
					_add(key, p, s, turn, 13., false)
					named.append([p.x, p.y, key])
					return true
				if s > 0.:
					guard.accepted.tree -= 1
	return false


func _grow(cells: Array):
	for p: Vector2 in cells:
		var found := _patch_at(p)
		var wood: Dictionary = woods["open" if found[0] == null else found[0].wood]
		var core := 1. - smoothstep(.62, 1.02, found[1]) if found[0] != null else 0.
		# 숲 안에도 18 m쯤의 무리와 빈틈이 갈마든다. 채우는 몫을 넘는 자리는 통째로 비운다.
		var tide := smoothstep(-.62, .62, close.get_noise_2dv(p))
		if tide > wood.fill * (.55 + .45 * core) or rng.randf() > .7:
			continue
		var here: Dictionary = land.at(p.x, p.y)
		if here.edge < 1.6 or here.area & TAKEN:
			continue
		# 길가를 고르게 채우면 가로수가 된다. 트인 구간에서는 길에서 물러난 나무만 받는다.
		if here.edge < 7. and broad.get_noise_2dv(p) < -.06 and (found[0] == null or found[0].level != 1):
			continue
		if site._slope(p).length() >= .70 or _held(p, 4.5):
			continue
		if _stand(p, wood, lerpf(wood.gap[0], wood.gap[1], tide)) and found[0] != null:
			found[0].n += 1


# 돌 ------------------------------------------------------------------------

func _stone(key: String, q: Vector2, amount: float, angle: float) -> bool:
	if not site.bounds.grow(-1.6).has_point(q) or _held(q, .8) or _h(q) < sea:
		return false
	var mask: Color = site._reserve_cell(q)
	if mask.b > .5 or mask.r > .25:
		return false
	var mesh: Mesh = site._mesh(key)
	var here: Dictionary = land.at(q.x, q.y)
	if here.edge < .85 or here.area & TAKEN:
		return false
	if here.area & Land.WALK:
		# 장식 돌에는 충돌이 없다. 걸어 들어갈 수 있는 땅에서는 정강이 위로 솟지 않는다.
		var top: float = mesh.get_aabb().end.y - .069 + .35 * site._slope(q).length()
		amount = minf(amount, .48 / maxf(.12, top))
	var r: float = guard._size(mesh, false).x * amount
	for other: Array in _neighbours(q, roots):
		if q.distance_to(other[0]) < r + 2.05 * other[2] + .3:
			return false
	for other: Array in _neighbours(q, debris):
		if q.distance_to(other[0]) < .74 * (r + other[1]):
			return false
	if amount < .24 or guard.allow(mesh, q, amount, false) <= 0.:
		return false
	debris.get_or_add(Vector2i((q / CELL).floor()), []).append([q, r])
	stones.append([key, q.x, q.y, amount, angle])
	return true


func _key(kinds: Array) -> String:
	return "%s_%d" % [kinds[rng.randi_range(0, kinds.size() - 1)], rng.randi_range(0, 2)]


## 벼랑 밑의 너덜. 큰 돌일수록 아래로 멀리 구른다.
func _scree(p: Vector2, down: Vector2):
	var spread := rng.randf_range(.25, .6)
	for i in rng.randi_range(7, 15):
		var run := 8.5 * pow(rng.randf(), .8)
		var q := p + down.rotated(rng.randf_range(-spread, spread)) * run
		_stone(_key(["talus", "talus", "shard", "slab"]), q, lerpf(.32, 1.25, run / 8.5) * rng.randf_range(.75, 1.25), rng.randf() * TAU)


## 드러난 너럭바위. 한 켜에서 갈라진 판이라 놓인 쪽이 비슷하다.
func _ledge(p: Vector2, along: Vector2):
	var turn := rng.randf_range(-.3, .3) - along.angle()
	var kind: String = ["bedrock", "slab"][rng.randi_range(0, 1)]
	for i in rng.randi_range(2, 5):
		var q := p + along * rng.randf_range(1.2, 1.9) * i + along.orthogonal() * rng.randf_range(-.9, .9)
		_stone(_key([kind]), q, rng.randf_range(1.2, 2.5) * (1. - .11 * i), turn + rng.randf_range(-.22, .22))
	for i in rng.randi_range(1, 4):
		_stone(_key(["shard", "gravel"]), p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.6, 3.6), rng.randf_range(.3, .7), rng.randf() * TAU)


func _cluster(p: Vector2, kinds: Array, low: float, high: float):
	var axis := rng.randf() * TAU
	for i in rng.randi_range(2, 6):
		var q := p + Vector2.from_angle(axis + rng.randf_range(-.8, .8)) * .72 * i
		_stone(_key(kinds) if not i else _key(["gravel", "shard"]), q, rng.randf_range(low, high) if not i else rng.randf_range(.28, .7), rng.randf() * TAU)


func _rocks(sites: Array):
	for p: Vector2 in sites:
		# 돌밭과 맨땅이 갈마든다.
		var field := smoothstep(-.45, .5, broad.get_noise_2dv(p * 1.3 + Vector2(-900., 400.)))
		var grad: Vector2 = site._slope(p)
		if grad.length() > 1.15:
			continue
		var here: Dictionary = land.at(p.x, p.y)
		var down := -_lie(p)
		# 장식 돌은 112 m 밖에서 사라진다. 길에서 먼 비탈에는 큰 덩이만 드문드문 둔다.
		var v := rng.randf() / lerpf(1., .16, smoothstep(24., 62., _from_road(p)))
		if down.length() > .05:
			down = down.normalized()
			if _h(p - down * 6.) - _h(p) > 6.4:
				if v < .085 * (.25 + .75 * field):
					_scree(p, down)
				continue
		if here.edge < 6.:
			if v < .060 * field:
				_cluster(p, ["talus", "slab", "bedrock"], .7, 1.5)
		elif _ring(p, 26.) < _h(p) - 4.:
			if v < .045 * field:
				_ledge(p, down.orthogonal())
		elif v < .024 * field:
			if rng.randf() < .4:
				_ledge(p, down.orthogonal())
			else:
				_cluster(p, ["talus", "slab", "bedrock"], .9, 2.1)


# 낮은 포기와 덤불 ---------------------------------------------------------------

func _clear_of(q: Vector2, r: float) -> bool:
	for stone: Array in _neighbours(q, debris):
		if q.distance_to(stone[0]) < r + stone[1] + .1:
			return false
	for other: Array in _neighbours(q, roots):
		if q.distance_to(other[0]) < .55 * r + .5 * other[2] + .25:
			return false
	return true


func _low(kind: String, q: Vector2, amount: float, turn: float) -> bool:
	if not site.bounds.grow(-1.).has_point(q) or _h(q) < sea:
		return false
	var mask: Color = site._reserve_cell(q)
	var grad: Vector2 = site._slope(q)
	if mask.b > .5 or mask.r > .35 or grad.length() > .62:
		return false
	var key := "%s_0_%d" % [kind, rng.randi_range(0, 2)] if kind != "berry" else kind
	var size: Vector2 = guard._size(site._mesh(key), true) * amount
	if not _clear_of(q, size.x) or (kind in ["silver", "berry"] and _held(q, .4)) or not land.bars(q.x, q.y, "low", size).is_empty():
		return false
	if kind == "berry":
		shrubs.append([key, q.x, q.y, amount, turn])
	else:
		herbs.append([key, q.x, _h(q) - .035 - .06 * grad.length(), q.y, amount, turn])
	return true


## 바람이 한쪽에서 분다. 이삭은 같은 쪽으로 눕고 무리는 길이나 등고선을 따라 길다.
func _drift(kind: String, p: Vector2, way: Vector2, count: int, reach: float, girth: float, low: float, high: float):
	for i in count:
		var t := rng.randf_range(-1., 1.)
		var q := p + way * reach * t + way.orthogonal() * girth * rng.randf_range(-1., 1.) * sqrt(1. - .7 * t * t)
		_low(kind, q, lerpf(low, high, 1. - .6 * absf(t)) * rng.randf_range(.9, 1.1), 1.4 + .5 * close.get_noise_2dv(p) + rng.randf_range(-.45, .45))


func _underfoot(sites: Array):
	var autumn: bool = scene.season == "autumn"
	var seen := {}
	for p: Vector2 in sites:
		var cell := Vector2i((p / 8.5).floor())
		if seen.has(cell) or _from_road(p) > 19.:
			continue
		var grad: Vector2 = site._slope(p)
		if grad.length() > .58:
			continue
		var here: Dictionary = land.at(p.x, p.y)
		if here.area & (TAKEN | Land.PATH):
			continue
		var found := _patch_at(p)
		var open: bool = found[0] == null or found[0].wood in ["open", "crag"]
		var shade: float = site._shelter(p, grad)
		var tide := broad.get_noise_2dv(p * 1.5 + Vector2(600., -200.))
		var beside: bool = here.edge < 6.5
		var way := _along(p) if beside else _lie(p).orthogonal().normalized()
		seen[cell] = true
		if autumn:
			if open and shade < .55:
				if tide > -.18:
					_drift("silver", p, way, rng.randi_range(4, 10), rng.randf_range(2.2, 5.2), rng.randf_range(.7, 1.9), .74, 1.16)
				elif tide < -.30 and beside:
					_drift("flower", p, way, rng.randi_range(3, 7), 2.2, 1.0, .74, 1.04)
			elif shade > .34 or not open:
				if tide > .08:
					_drift(["fern", "clubmat", "rockfern"][rng.randi_range(0, 2)], p, way, rng.randi_range(3, 6), 1.8, 1.1, .74, 1.12)
				elif beside and tide < -.12:
					_drift("silver", p, way, rng.randi_range(2, 5), 2.4, .8, .66, .98)
		else:
			if tide > .02 and (open or beside):
				_drift("silver", p, way, rng.randi_range(2, 6), rng.randf_range(1.4, 3.6), rng.randf_range(.6, 1.4), .66, 1.08)
			elif tide < -.10:
				_drift("grass", p, way, rng.randi_range(3, 7), rng.randf_range(1.4, 3.2), 1.0, .78, 1.24)
	# 돌 밑에는 바람을 피한 풀이 남는다.
	for row: Array in stones.duplicate():
		if row[3] < .95 or rng.randf() > .42:
			continue
		var foot := Vector2(row[1], row[2])
		var r: float = guard._size(site._mesh(row[0]), false).x * row[3]
		for i in rng.randi_range(1, 3):
			_low("grass" if autumn or i else "silver", foot + Vector2.from_angle(rng.randf() * TAU) * (r + rng.randf_range(.7, 1.5)), rng.randf_range(.8, 1.2), rng.randf() * TAU)


## 눈밭의 붉은 열매. 돌과 나무 밑, 길이 굽는 곁에 두셋씩 모인다.
func _berries(sites: Array):
	for p: Vector2 in sites:
		if shrubs.size() >= 190:
			break
		var here: Dictionary = land.at(p.x, p.y)
		if here.area & (TAKEN | Land.PATH) or site._slope(p).length() > .55 or close.get_noise_2dv(p * .7 + Vector2(50., 800.)) < .12:
			continue
		var by: bool = here.edge < 6.
		for stone: Array in _neighbours(p, debris):
			by = by or (stone[1] > .6 and p.distance_to(stone[0]) < stone[1] + 2.)
		var apart := true
		for row: Array in shrubs:
			apart = apart and p.distance_to(Vector2(row[1], row[2])) > 11.
		if not by or not apart:
			continue
		var axis := rng.randf() * TAU
		for i in rng.randi_range(2, 5):
			_low("berry", p + Vector2.from_angle(axis + 2.1 * i) * (.95 * sqrt(i)), rng.randf_range(.70, 1.12), rng.randf() * TAU)
	stones.append_array(shrubs)


# 차례 ----------------------------------------------------------------------

func plan_sites(layer):
	site = layer
	rng.seed = site.stem_seed
	for noise in [broad, close]:
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_octaves = 2
		noise.seed = posmod(site.stem_seed, 100000)
	broad.frequency = .021
	close.frequency = .054
	land = Land.of(site.stage)
	sea = site.stage.data.kill_y + 3.
	for row in scene.views:
		var goal: Vector3 = land._target(site.stage, row[2]) if row[2] is String else row[2]
		land._add_sight(Vector3(row[0], _h(Vector2(row[0], row[1])), row[1]), goal)
	guard = Siting.new(land)
	for row in scene.gaps:
		holds.append([Vector2(row[0], row[1]), Vector2(row[-3], row[-2]), row[-1]])
	for ridge in site.stage.data.ridges:
		var number := str(ridge.id).trim_prefix(site.index + "_r_f")
		if fills.is_empty() or not number.is_valid_int() or int(number) < fills[0] or int(number) > fills[1]:
			continue
		for i in range(1, ridge.pts.size()):
			holds.append([Vector2(ridge.pts[i - 1][0], ridge.pts[i - 1][2]), Vector2(ridge.pts[i][0], ridge.pts[i][2]), 3.])
	# 맵이 정한 소나무는 자리와 키를 그대로 쓴다. 표의 맨 앞에 서야 fit.py가 알아본다.
	for row in site.stage.data.solids:
		if row.kind != "pine":
			continue
		for at in row.at:
			var p := Vector2(at[0], at[2])
			_add("pine_0_%d" % rng.randi_range(0, 2), p, row.size.y / 8.5, deg_to_rad(at[3]), 7., false)
			# 지면 격자는 벽 윗면의 자리에서 벽 밑의 높이를 돌려준다. 거기 선 소나무는 밑동을 맵이 적은 높이로 올린다.
			if at[1] > _h(p) + 1.2:
				perches.append([p.x, p.y, p.x, at[1] - .2, p.y])
	var missing: Array = scene.marks.filter(func(row): return not _mark(row))
	if not missing.is_empty():
		push_error("No room for the named trees " + str(missing))
		quit(7)
		return
	_survey_roads()
	_patches()
	var cells := []
	var sites := []
	var box: Rect2 = site.bounds.grow(-1.6)
	var step: float = site.ground.cell
	for z in int(box.size.y / step):
		for x in int(box.size.x / step):
			var p := box.position + Vector2(x + rng.randf(), z + rng.randf()) * step
			var rise: float = land.normal(p.x, p.y).y
			if rise < .65 or _h(p) < sea:
				continue
			var mask: Color = site._reserve_cell(p)
			if mask.b > .5 or mask.r > .23:
				continue
			if rise > .80:
				cells.append(p)
			sites.append(p)
	for list: Array in [cells, sites]:
		for i in range(list.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var p = list[i]
			list[i] = list[j]
			list[j] = p
	print("PROPOSALS ", site.index, " ", cells.size(), " ", sites.size(), " patches=", patches.size(), " holds=", holds.size())
	_grow(cells)
	print("STANDS ", trees.size(), " ", young.size())
	_rocks(sites.slice(0, sites.size() / 2))
	print("STONES ", stones.size())
	_underfoot(cells)
	if scene.season == "winter":
		_berries(cells)
	print("LOW ", herbs.size(), " ", shrubs.size())
	site.layout = FIT.new(site.index, site.clearance)
	for row in perches:
		site.layout.moves[Vector2(row[0], row[1])] = Vector3(row[2], row[3], row[4])
	var all := trees.duplicate()
	for row in young:
		all.append(["%s_0_%d" % [row[0], row[5]], row[1], row[2], row[3], row[4]])
	site._woodland(all)
	site._outcrops(stones)
	done = true
