extends "plan.gd"
## J–O의 성목 군락과 억새·마른풀을 다시 채운다. 돌, 붉은 열매, 맵이 정한 소나무는 자리와 크기를 그대로 둔다.
## 앞서 심은 성목은 adults.json에서 읽는다. 지금 표의 나무를 되먹이지 않으므로 몇 번을 돌려도 같은 결과가 나온다.
## 무리의 짜임은 groves.gd, 이름 붙은 숲과 비울 곳과 조망은 scenes.gd, 놓아도 되는지는 게임의 Land가 정한다.
## 줄인 성목(young)과 관목은 심지 않는다. 관목은 art/shared/shrubs가 맡고, 여기서는 그 자리를 비켜 둔다.
const FULL := .80  # 성목의 가장 작은 배율. 가을·겨울 여섯 모델의 어느 것도 이보다 줄이지 않는다
const TALL := 5.6  # 심은 성목의 가장 낮은 키(m)
const SHRUB := 2.2  # 옛 어린나무 자리에서 새 밑동을 물리는 거리. 그 자리는 관목 담당이 쓴다
const SEEN := 300.  # 길에서 이보다 먼 자리는 보이지 않는 것으로 친다
const NEAR := 30.  # 시야 좌표의 성목을 세는 반지름. 식생 검수의 잣대와 같다
var recipe: Dictionary
var base: Dictionary
var quiet := {}  # 10 m 칸 → 관목 담당에게 남긴 자리
var plots := {}  # 10 m 칸 → 성목이 설 수 있는 자리
var watch: Array[Vector3] = []  # 길과 시야 좌표의 눈
var centres := []  # 세운 무리의 [가운데, 숲, 그루]
var tally := {"kept": 0, "grown": 0, "removed": [], "dropped": [], "marks": 0, "groves": 0, "rescued": 0}
var asked := []  # 시야 좌표마다 [이름, x, z, 목표, 앞, 뒤]
var ranks := PackedFloat32Array()
var missed := {}  # 낮은 포기가 거절된 까닭과 수


func _run():
	var arg := OS.get_cmdline_user_args()
	var here: String = get_script().resource_path.get_base_dir()
	var old = load(here.path_join("scenes.gd"))
	var new = load(here.path_join("groves.gd"))
	if arg.size() != 2 or not new.MAPS.has(arg[0]):
		quit(2)
		return
	scene = old.MAPS[arg[0]]
	fills = old.FILLS.get(arg[0], [])
	recipe = new.MAPS[arg[0]]
	woods = new.WOODS
	base = JSON.parse_string(FileAccess.get_file_as_string(here.path_join("adults.json")))[arg[0]]
	if change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(3)
		return
	await scene_changed
	if not current_scene.snapshot().playable:
		await current_scene.playable
	await physics_frame
	if not site or not done or trees.is_empty() or herbs.is_empty() or stones.is_empty():
		push_error("No complete planting for " + arg[0])
		quit(4)
		return
	var folder := arg[1]
	var contact = load(here.path_join("../placement/runtime/contact.gd"))
	var adults := {}
	for row in trees:
		adults[Vector2(row[1], row[2])] = true
	if contact.bake(folder.path_join("contact.res"), site.stage, assets, samples, adults) != OK:
		quit(5)
		return
	var stats = guard.stats()
	stats.selected = {"trees": trees.size(), "herbs": herbs.size(), "outcrops": stones.size() - shrubs.size()}
	if not shrubs.is_empty():
		stats.selected.shrubs = shrubs.size()
	var out := {
		"siting": {"map": site.index, "version": 2, "stats": stats, "trees": trees, "stones": stones},
		"edge": {"young": [], "herbs": herbs},
		"groves": perches,
		"banks": _banks(),
		"groups": {"named": [], "centres": centres, "tally": tally, "asked": asked},
	}
	for key: String in out:
		var file := FileAccess.open(folder.path_join(key + ".json"), FileAccess.WRITE)
		if not file:
			quit(6)
			return
		file.store_string(JSON.stringify(out[key], "", true, true) + "\n")
		file.close()
	print("DENSE ", site.index, " trees=", trees.size(), " herbs=", herbs.size(), " kept=", tally.kept, " grown=", tally.grown,
		" removed=", tally.removed.size(), " dropped=", tally.dropped.size(), " groves=", tally.groves, " rescued=", tally.rescued)
	quit()


# 크기 ----------------------------------------------------------------------

func _least(key: String) -> float:
	return maxf(FULL, TALL / site._mesh(key).get_aabb().end.y)


## 온전한 크기로만 자리를 묻는다. 서지 못하면 0이다. 수관이 카메라보다 높아지는 큰 몸부터 차례로 물러난다.
func _whole(key: String, p: Vector2, want: float) -> float:
	var dims := _family(key)
	var least := _least(key)
	var most := minf(5.92 / dims.x, 1.16)
	if least > most:
		return 0.
	var last := -1.
	for f: float in [1., 1.08, .93, 1.16]:
		var s := clampf(want * f, least, most)
		if is_equal_approx(s, last):
			continue
		last = s
		guard.checked += 1
		var reasons: PackedStringArray = land.bars(p.x, p.y, "tree", dims * s)
		if reasons.is_empty():
			return s
		for why in reasons:
			guard.rejected[why] = guard.rejected.get(why, 0) + 1
		for why in STUBBORN:
			if why in reasons:
				return 0.
	return 0.


func _plant(key: String, p: Vector2, s: float, turn: float):
	_add(key, p, s, turn, 5., false)
	guard.accepted.tree += 1


# 이미 선 것 -------------------------------------------------------------------

func _read_stones():
	stones = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % site.index)).stones
	for row in stones:
		var berry: bool = row[0] == "berry"
		if berry:
			shrubs.append(row)
		else:
			guard.accepted.rock += 1
		var p := Vector2(row[1], row[2])
		debris.get_or_add(Vector2i((p / CELL).floor()), []).append([p, guard._size(site._mesh(row[0]), berry).x * float(row[3])])
	for at in base.young:
		var p := Vector2(at[0], at[1])
		quiet.get_or_add(Vector2i((p / CELL).floor()), []).append([p])


## 맵이 정한 소나무가 표의 맨 앞에 선다. fit.py가 그 수로 알아본다.
func _pines() -> Dictionary:
	var pinned := {}
	for row in site.stage.data.solids:
		if row.kind != "pine":
			continue
		for at in row.at:
			var p := Vector2(at[0], at[2])
			var found: Array = base.trees.filter(func(r): return p.distance_to(Vector2(r[1], r[2])) < .05)
			if found.size() != 1:
				push_error("No single tree on the solid pine at " + str(p))
				quit(7)
				return pinned
			_add(found[0][0], p, row.size.y / 8.5, found[0][4], 7., false)
			pinned[Vector2(found[0][1], found[0][2])] = true
			if at[1] > _h(p) + 1.2:
				perches.append([p.x, p.y, p.x, at[1] - .2, p.y])
	return pinned


## 앞서 심은 성목. 온전한 것은 그대로 두고, 줄여 심은 것은 제자리에서 온전한 크기로 키운다. 키울 수 없으면 뺀다.
func _keep():
	var pinned := _pines()
	var rows: Array = base.trees.filter(func(r): return not pinned.has(Vector2(r[1], r[2])))
	if recipe.has("refuge"):
		rows = _survivors(rows)
	var short := []
	for row in rows:
		if row[3] < _least(row[0]) - .0005:
			short.append(row)
			continue
		_plant(row[0], Vector2(row[1], row[2]), row[3], row[4])
		tally.kept += 1
	for row in short:
		var p := Vector2(row[1], row[2])
		var s := _whole(row[0], p, lerpf(.88, 1.04, float(posmod(hash(p), 97)) / 96.))
		var turn: float = row[4]
		if s > 0. and _droops(row[0], p, s, turn):
			turn = _turn(row[0], p, s)
		if s <= 0. or turn == INF:
			tally.dropped.append([row[0], row[1], row[2], row[3]])
			continue
		_plant(row[0], p, s, turn)
		tally.grown += 1


## 불을 비켜 살아남은 나무. 물기가 남은 곳은 무리로, 그 밖은 멀리 떨어진 외톨이만 남긴다. 바위턱의 솔이 먼저다.
func _survivors(rows: Array) -> Array:
	var stays := []
	var rest := rows.duplicate()
	for area: Array in recipe.refuge:
		var inside: Array = rest.filter(func(r): return (Vector2(r[1] - area[1], r[2] - area[2]) / Vector2(area[3], area[4])).length() < 1.)
		inside.sort_custom(func(a, b): return close.get_noise_2d(a[1], a[2]) > close.get_noise_2d(b[1], b[2]))
		stays.append_array(inside.slice(0, area[5]))
		rest = rest.filter(func(r): return not r in inside)
		for row in inside.slice(area[5]):
			tally.removed.append(row)
	var alone := []
	rest.sort_custom(func(a, b): return _hardy(a) > _hardy(b))
	for row in rest:
		var p := Vector2(row[1], row[2])
		var far: bool = alone.size() < recipe.alone[1]
		for other: Array in stays + alone:
			far = far and p.distance_to(Vector2(other[1], other[2])) > recipe.alone[0]
		for other: Array in trees:
			far = far and p.distance_to(Vector2(other[1], other[2])) > recipe.alone[0]
		(alone if far else tally.removed).append(row)
	return stays + alone


func _hardy(row: Array) -> float:
	var p := Vector2(row[1], row[2])
	return (1.2 if row[0].begins_with("pine") else 0.) + (.6 if _form(p) in ["ridge", "scarp"] else 0.) + float(posmod(hash(p), 1000)) / 1000.


# 자리와 눈 --------------------------------------------------------------------

func _survey_plots():
	var box: Rect2 = site.bounds.grow(-1.6)
	var step: float = site.ground.cell
	var n := 0
	for z in int(box.size.y / step):
		for x in int(box.size.x / step):
			var p := box.position + Vector2(x + rng.randf(), z + rng.randf()) * step
			if land.normal(p.x, p.y).y < .82 or _h(p) < sea:
				continue
			var mask: Color = site._reserve_cell(p)
			if mask.b > .5 or mask.r > .23 or site._slope(p).length() >= .70 or _held(p, 4.5):
				continue
			var here: Dictionary = land.at(p.x, p.y)
			if here.edge < 1.6 or here.area & TAKEN:
				continue
			plots.get_or_add(Vector2i((p / CELL).floor()), []).append(p)
			n += 1
	print("PLOTS ", site.index, " ", n)


func _survey_eyes():
	for n in land._roads.size():
		var road = land._roads[n]
		if not road.poly.is_empty():
			var c: Vector2 = road.box.get_center()
			watch.append(Vector3(c.x, _h(c) + 2.2, c.y))
		elif n % 11 == 0:
			watch.append(road.a + Vector3.UP * 2.2)
	for row in site.stage.data.beats:
		watch.append(Vector3(row.pos.x, _h(Vector2(row.pos.x, row.pos.z)) + 2.2, row.pos.z))
	_shuffle(watch)


func _shuffle(list: Array):
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept = list[i]
		list[i] = list[j]
		list[j] = kept


## 눈에서 수관까지 산이 막지 않는가.
func _open_air(eye: Vector3, top: Vector3) -> bool:
	var run := Vector2(top.x - eye.x, top.z - eye.z).length()
	var steps := ceili(run / 4.)
	for k in range(1, steps):
		var at := eye.lerp(top, float(k) / steps)
		if site.ground.height(at.x, at.z) > at.y:
			return false
	return true


func _seen(p: Vector2) -> bool:
	var top := Vector3(p.x, _h(p) + 6., p.y)
	for eye in watch:
		if eye.distance_to(top) < SEEN and _open_air(eye, top):
			return true
	return false


func _around(p: Vector2, reach: float, grid: Dictionary) -> Array:
	var all := []
	var low := Vector2i(((p - Vector2.ONE * reach) / CELL).floor())
	var high := Vector2i(((p + Vector2.ONE * reach) / CELL).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			all.append_array(grid.get(Vector2i(x, z), []))
	return all


func _adults(p: Vector2, reach: float) -> int:
	return _around(p, reach, roots).filter(func(r): return p.distance_to(r[0]) <= reach).size()


# 무리 ----------------------------------------------------------------------

## 이 자리의 숲. 비울 곳은 "open"이다. 시야를 채울 때는 닫힌 곳(shut)이 아니면 땅의 꼴대로 고른다.
func _wood_at(p: Vector2, rescue := false) -> String:
	var found := _patch_at(p)
	if found[0] == null:
		return _draw(recipe["crown" if _h(p) > recipe.get("high", INF) else "cloth"][_form(p)])
	if found[0].wood != "open":
		return found[0].wood
	if not rescue or found[0].id in recipe.shut:
		return "open"
	return _draw(recipe["crown" if _h(p) > recipe.get("high", INF) else "cloth"][_form(p)])


func _thin(p: Vector2) -> float:
	if not recipe.has("thin"):
		return 1.
	var row: Array = recipe.thin
	return lerpf(1., row[3], clampf(((_h(p) if row[0] == "y" else p.y) - row[1]) / (row[2] - row[1]), 0., 1.))


func _try(q: Vector2, wood: Dictionary, main: String) -> bool:
	var used := {}
	for other: Array in _neighbours(q, roots):
		var dist := q.distance_to(other[0])
		if dist < wood.gap:
			return false
		if dist < 9.:
			used[other[1]] = true
	for spot: Array in _neighbours(q, quiet):
		if q.distance_to(spot[0]) < SHRUB:
			return false
	for stone: Array in _neighbours(q, debris):
		if q.distance_to(stone[0]) < stone[1] + 1.1:
			return false
	var first := rng.randi_range(0, 2)
	var asks := 0
	for kind: String in [main if rng.randf() < .6 else _draw(wood.mix), _draw(wood.mix), main]:
		for j in 3:
			var key := "%s_0_%d" % [kind, (first + j) % 3]
			if used.has(key) or asks >= 4:
				continue
			used[key] = true
			asks += 1
			var s := _whole(key, q, rng.randf_range(wood.size[0], wood.size[1]))
			if s <= 0.:
				continue
			var turn := _turn(key, q, s)
			if turn == INF:
				guard.rejected["bough"] = guard.rejected.get("bough", 0) + 1
				continue
			_plant(key, q, s, turn)
			return true
	return false


## p를 둘러 want그루까지 세운다. 이미 선 나무도 무리의 하나로 친다.
func _grove(p: Vector2, id: String, want: int) -> int:
	var wood: Dictionary = woods[id]
	var reach: float = 3. + wood.gap * sqrt(want) * .85
	var list := _around(p, reach, plots).filter(func(q): return p.distance_to(q) <= reach)
	var order := {}
	for q in list:
		order[q] = p.distance_to(q) * rng.randf_range(.75, 1.25)
	list.sort_custom(func(a, b): return order[a] < order[b])
	var main := _draw(wood.mix)
	var n := 0
	for q in list:
		if n >= want:
			break
		if _try(q, wood, main):
			n += 1
	return n


func _groves():
	var all := []
	for list: Array in plots.values():
		all.append_array(list)
	_shuffle(all)
	for p: Vector2 in all:
		var id := _wood_at(p)
		var wood: Dictionary = woods[id]
		if wood.count[1] == 0:
			continue
		# 무리 사이의 거리가 45 m 안팎의 물결로 넓어졌다 좁아진다. 고르게 띄우면 가로수가 된다.
		var tide := broad.get_noise_2dv(p)
		var verge: bool = land.at(p.x, p.y).edge < 7. and _patch_at(p)[0] == null
		if verge and tide < -.08:
			continue
		var apart: float = recipe.apart * _thin(p) * lerpf(.72, 1.42, smoothstep(-.45, .45, tide)) * (1.35 if verge else 1.)
		if centres.any(func(c): return p.distance_squared_to(Vector2(c[0], c[1])) < apart * apart):
			continue
		var want: int = rng.randi_range(wood.count[0], wood.count[1])
		var have := _adults(p, 8.)
		var n := _grove(p, id, want - have) if have < want and _seen(p) else 0
		centres.append([p.x, p.y, id, n])
		tally.groves += int(n > 0)


## 길 둘레가 험해 무리가 서지 못하는 곳에 짚어 세우는 나무(marks). 3 m 안에서 온전한 크기로 설 자리를 찾고, 없으면 비워 둔다.
## 나무마다 제 씨로 고르고 끝나면 추첨 차례를 되돌린다. 하나를 더하거나 빼도 다른 짚은 나무와 그 둘레 밖의 숲은 그대로다.
func _marks():
	var turn := [rng.seed, rng.state]
	for row: Array in recipe.get("marks", []):
		rng.seed = hash("%s %d %d" % row)
		var wood := {"mix": {row[0]: 1}, "gap": 4., "size": [.86, 1.02]}
		var stood := false
		for i in 90:
			var q := Vector2(row[1], row[2]) + Vector2.from_angle(i * 2.39996) * 3. * sqrt(i / 90.)
			if land.normal(q.x, q.y).y < .82 or site._slope(q).length() >= .70 or _held(q, 4.5):
				continue
			stood = _try(q, wood, row[0])
			if stood:
				break
		tally.marks += int(stood)
		if not stood:
			print("NO MARK ", row)
	rng.seed = turn[0]
	rng.state = turn[1]


## 시야 좌표와 길의 표본 둘레에 성목이 모자라면 9~29 m에 보이는 무리를 덧댄다. 시선과 앞길은 Land가 지킨다.
func _rescue():
	var asks := []
	for row in site.stage.data.beats:
		asks.append([row.id, Vector2(row.pos.x, row.pos.z), recipe.goal[0]])
	var sites := asks.size()
	for n in range(5, land._roads.size(), 12):
		if land._roads[n].poly.is_empty() and recipe.goal[1] > 0:
			asks.append(["", Vector2(land._roads[n].a.x, land._roads[n].a.z), recipe.goal[1]])
	for i in asks.size():
		var at: Vector2 = asks[i][1]
		var goal := maxi(1, roundi(asks[i][2] / _thin(at)))
		var had := _adults(at, NEAR)
		var have := had
		var eye := Vector3(at.x, _h(at) + 2.2, at.y)
		var list := _around(at, 29.5, plots).filter(func(q): return at.distance_to(q) > 9. and at.distance_to(q) < 29.5)
		_shuffle(list)
		for tries in mini(list.size(), 60):
			if have >= goal:
				break
			var p: Vector2 = list[tries]
			var id := _wood_at(p, true)
			if id == "open" or _adults(p, 7.) > 2 or not _open_air(eye, Vector3(p.x, _h(p) + 6., p.y)):
				continue
			var n := _grove(p, id, mini(goal - have, 1 if recipe.has("refuge") else rng.randi_range(2, 4)))
			have = _adults(at, NEAR)
			tally.rescued += n
			if n:
				centres.append([p.x, p.y, id, n])
		if i < sites:
			asked.append([asks[i][0], at.x, at.y, goal, had, have])


# 낮은 포기 --------------------------------------------------------------------

func _wave(p: Vector2) -> float:
	return .62 * broad.get_noise_2dv(p * 1.5 + Vector2(600., -200.)) + .38 * close.get_noise_2dv(p + Vector2(-70., 240.))


## 물결의 높이를 0..1의 순위로 바꾼다. 덮는 몫을 그대로 문턱으로 쓸 수 있다.
func _rank(v: float) -> float:
	return float(ranks.bsearch(v)) / ranks.size()


## 관찰 지점에서 표적까지의 시선을 이삭이 가리는가.
func _veils(q: Vector2, top: float, r: float) -> bool:
	for n: int in land._by_line.get(Land._tile(q), []):
		var line: Array = land._lines[n]
		if line[0] != "sight":
			continue
		var from := Vector2(line[1].x, line[1].z)
		var ab := Vector2(line[2].x, line[2].z) - from
		var t := clampf((q - from).dot(ab) / ab.length_squared(), 0., 1.)
		if t > 0. and q.distance_to(from + ab * t) < r and lerpf(line[1].y, line[2].y, t) < top:
			return true
	return false


## 포기 하나. 풀이 서는 비탈의 한계는 실행 중의 풀밭과 같다. LOD는 _meadow()가 쓰는 모델을 따른다.
func _tuft(kind: String, q: Vector2, amount: float, turn: float) -> bool:
	if not site.bounds.grow(-1.).has_point(q) or _h(q) < sea:
		return _miss("edge")
	var mask: Color = site._reserve_cell(q)
	var grad: Vector2 = site._slope(q)
	if mask.b > .5 or mask.r > .35:
		return _miss("mask")
	if grad.length() > (.81 if kind in ["silver", "grass"] else .62):
		return _miss("slope")
	var lod := 1 if kind == "silver" and scene.season == "autumn" else 0
	var key := "%s_%d_%d" % [kind, lod, rng.randi_range(0, 2)]
	var size: Vector2 = guard._size(site._mesh(key), true) * amount
	if not _clear_of(q, minf(size.x, .6)) or (kind == "silver" and _held(q, .4)):
		return _miss("root")
	for why in land.bars(q.x, q.y, "low", Vector2(minf(size.x, .8), size.y)):
		return _miss(why)
	if kind in ["silver", "grass"] and _veils(q, _h(q) + size.y * .8, size.x):
		return _miss("sight")
	herbs.append([key, snappedf(q.x, .001), snappedf(_h(q) - .035 - .06 * grad.length(), .001), snappedf(q.y, .001), snappedf(amount, .001), snappedf(turn, .001)])
	return true


func _miss(why: String) -> bool:
	missed[why] = missed.get(why, 0) + 1
	return false


## 바람은 한쪽에서 분다. 이삭은 무리마다 같은 쪽으로 눕는다.
func _lean_of(p: Vector2) -> float:
	return 1.4 + .5 * close.get_noise_2dv(p * .6) + rng.randf_range(-.45, .45)


func _thicken():
	var low: Dictionary = recipe.low
	var autumn: bool = scene.season == "autumn"
	var box: Rect2 = site.bounds.grow(-1.6)
	for i in 4000:
		ranks.append(_wave(box.position + Vector2(rng.randf(), rng.randf()) * box.size))
	ranks.sort()
	var step := 1.0
	var spots := []
	for z in int(box.size.y / step):
		for x in int(box.size.x / step):
			var p := box.position + Vector2(x + rng.randf(), z + rng.randf()) * step
			if _from_road(p) < 24.:
				spots.append(p)
	for p: Vector2 in spots:
		var rank := _rank(_wave(p))
		var die := rng.randf()
		var reeds: float = site.dusk.reed(p, _h(p)) if autumn else 0.
		var share: float = lerpf(low.reed[0], low.reed[1], smoothstep(.15, .75, reeds))
		var core := (rank - 1. + share) / share  # 무리의 가장자리 0, 한가운데 1
		if core < 0. and die > .30:
			continue
		var here: Dictionary = land.at(p.x, p.y)
		if here.area & (TAKEN | Land.PATH) or here.edge > 20.:
			continue
		var by := lerpf(1., .22, smoothstep(3., 18., here.edge))  # 길섶이 가장 짙고 산 쪽으로 풀린다
		var grad: Vector2 = site._slope(p)
		var shade: float = site._shelter(p, grad)
		var under := _adults(p, 4.5) > 0
		var kind := close.get_noise_2dv(p * .8 + Vector2(911., -350.))
		if not autumn:
			# 겨울에는 마른풀과 억새가 드문드문 무리를 짓고 그 사이는 눈밭으로 남는다.
			if core > 0. and die < .42 * by * smoothstep(0., .35, core):
				_tuft("silver" if kind > .04 else "grass", p, lerpf(.78, 1.16, core) * rng.randf_range(.88, 1.12), _lean_of(p))
			continue
		if core > 0. and not under and (shade < .72 or here.edge < 8.):
			if die < .85 * by * smoothstep(0., .22, core):
				_tuft("silver", p, lerpf(.80, 1.18, core) * rng.randf_range(.9, 1.1), _lean_of(p))
			elif die > .965:
				_tuft("flower", p, rng.randf_range(.8, 1.06), rng.randf() * TAU)
		elif (under or shade > .40) and kind > .5 - 1.3 * low.shade:
			if die < .22 * by:
				_tuft(["fern", "clubmat", "rockfern"][posmod(int(floor(kind * 40.)), 3)], p, rng.randf_range(.76, 1.12), rng.randf() * TAU)
		elif shade < .5 and kind < -.5 + 1.6 * low.bloom:
			if die < .32 * by:
				_tuft("flower" if kind > -.62 + 1.6 * low.bloom else "yellow", p, rng.randf_range(.8, 1.08), rng.randf() * TAU)
	# 돌 밑에는 바람을 피한 풀이 남는다.
	for row: Array in stones:
		if row[0] == "berry" or row[3] < .95 or rng.randf() > .42 or _from_road(Vector2(row[1], row[2])) > 40.:
			continue
		var foot := Vector2(row[1], row[2])
		var r: float = guard._size(site._mesh(row[0]), false).x * row[3]
		for i in rng.randi_range(1, 3):
			_tuft("grass" if autumn or i else "silver", foot + Vector2.from_angle(rng.randf() * TAU) * (r + rng.randf_range(.7, 1.5)), rng.randf_range(.8, 1.2), rng.randf() * TAU)


## 시야 좌표에서 표적을 볼 때 화면의 좌우 아래가 비면 억새나 마른풀 한 무리를 덧댄다.
func _frame():
	var autumn: bool = scene.season == "autumn"
	for row in site.stage.data.beats:
		var at := Vector2(row.pos.x, row.pos.z)
		for id: String in row.see:
			var goal: Vector3 = land._target(site.stage, id)
			var way := (Vector2(goal.x, goal.z) - at).normalized()
			for side: float in [-1., 1.]:
				var inside := func(q: Vector2) -> bool:
					var a: float = way.angle_to(q - at) * side
					return a > .30 and a < 1.25 and at.distance_to(q) > 3.5 and at.distance_to(q) < 16.
				var have: int = herbs.filter(func(h): return inside.call(Vector2(h[1], h[3]))).size()
				for i in 90:
					if have >= (24 if autumn else 10):
						break
					var q := at + way.rotated(side * rng.randf_range(.32, 1.2)) * rng.randf_range(4., 15.)
					have += int(_tuft("silver" if autumn or close.get_noise_2dv(at) > 0. else "grass", q, rng.randf_range(.84, 1.12), _lean_of(q)))


# 차례 ----------------------------------------------------------------------

func plan_sites(layer):
	site = layer
	rng.seed = hash("saejae-dense:" + site.index)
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
	land._look()
	guard = Siting.new(land)
	for row in scene.gaps:
		holds.append([Vector2(row[0], row[1]), Vector2(row[-3], row[-2]), row[-1]])
	for ridge in site.stage.data.ridges:
		var number := str(ridge.id).trim_prefix(site.index + "_r_f")
		if fills.is_empty() or not number.is_valid_int() or int(number) < fills[0] or int(number) > fills[1]:
			continue
		for i in range(1, ridge.pts.size()):
			holds.append([Vector2(ridge.pts[i - 1][0], ridge.pts[i - 1][2]), Vector2(ridge.pts[i][0], ridge.pts[i][2]), 3.])
	for row in scene.open:
		_patch(row[0], "open", Vector2(row[1], row[2]), Vector2(row[3], row[4]), deg_to_rad(row[5]), 2)
	for row in scene.stands:
		_patch(row[0], row[1], Vector2(row[2], row[3]), Vector2(row[4], row[5]), deg_to_rad(row[6]), 1)
	_read_stones()
	_keep()
	_survey_roads()
	_survey_plots()
	_survey_eyes()
	_marks()
	print("KEPT ", trees.size(), " eyes=", watch.size())
	if recipe.has("apart"):
		_groves()
	print("GROVES ", trees.size())
	_rescue()
	print("RESCUED ", trees.size())
	_thicken()
	_frame()
	print("LOW ", herbs.size(), " ", missed)
	site.layout = FIT.new(site.index, site.clearance)
	for row in perches:
		site.layout.moves[Vector2(row[0], row[1])] = Vector3(row[2], row[3], row[4])
	site._woodland(trees)
	site._outcrops(stones)
	done = true
