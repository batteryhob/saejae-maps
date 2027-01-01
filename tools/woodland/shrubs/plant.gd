extends SceneTree
## 관목의 자리를 고른다. 맵을 실제로 열어 지면, 길, 물, 시선(Land.bars)과 이미 선 나무, 돌을 읽고
## art/shared/shrubs/plant/<맵>.json과 이 도구 옆 counts.json을 적는다. 같은 입력이면 같은 장부가 나온다.
## godot --headless --path . --script tools/woodland/shrubs/plant.gd -- <맵 글자들> [--check]
## --check는 새로 고르지 않고 지금 장부의 그루마다 같은 규칙을 다시 묻는다. 어긋나면 종료 코드 1이다.
const Land := preload("res://src/geo/land.gd")
const Thicket := preload("res://art/shared/shrubs/thicket.gd")
const HOME := Thicket.HOME
const SPOTS := "res://tools/woodland/shrubs/spots.json"
const COUNTS := "res://tools/woodland/shrubs/counts.json"
const STONES := ["slab", "stream", "shard", "gravel", "bedrock", "talus", "tor"]
const APART := 0.52  # 떨기 사이의 가장 좁은 간격. 두 반지름의 합에 곱한다

# 종마다 [작은 배율, 큰 배율, 물가, 숲 그늘, 바위와 비탈, 트인 볕]. 뒤의 넷은 그 자리를 좋아하는 정도다.
const TASTE := {
	"ssari": [0.76, 1.08, 0.3, 0.7, 1.4, 4.0],
	"guksu": [0.76, 1.14, 1.4, 3.2, 1.8, 1.4],
	"saenggang": [0.78, 1.08, 0.4, 2.2, 0.8, 0.9],
	"hwasal": [0.78, 1.14, 0.3, 1.5, 1.4, 2.0],
	"hoeyang": [0.62, 1.16, 0.3, 1.0, 4.0, 0.5],
	"beodeul": [0.70, 1.08, 6.0, 0.0, 0.0, 0.0],
	"jjille": [0.74, 1.04, 2.2, 0.5, 0.8, 2.0],
	"cheoljjuk": [0.74, 1.20, 2.0, 2.2, 2.2, 1.0],
}
# 스테이지의 철이 더 부르는 종
const FAVOUR := {
	"abc": {"saenggang": 1.8, "beodeul": 1.4, "cheoljjuk": 0.7},
	"def": {"cheoljjuk": 2.0, "jjille": 1.2, "guksu": 1.3},
	"ghi": {"ssari": 1.5, "guksu": 1.3},
	"jkl": {"hwasal": 2.0, "cheoljjuk": 1.3, "saenggang": 1.2, "hoeyang": 0.6},
	"mno": {"hoeyang": 1.8, "jjille": 1.4, "guksu": 0.8},
}
# 한 군락의 그루 수 [적게, 많게]. 가을은 갈수록 준다. 탄 떨기는 심지 않는다. 불탄 자리의 그루를 thicket.gd가 바꿔 세운다.
const CROWD := {"j": Vector2i(2, 4), "k": Vector2i(1, 3), "l": Vector2i(1, 2)}

# D 폭포 벽 밑. [종, 변형, 벽 d_w1을 따라 잰 자리 u, 벽에서 나온 거리, 배율]. 원화 10처럼 바위 사이에 연둣빛 덤불을 잇고
# 물이 떨어지는 u 10~22와 오르는 길(u 40, 56, 78의 양옆 4.6 m)은 비운다.
const WALL := [
	["guksu", 1, 2.2, 1.5, 0.80], ["saenggang", 0, 3.9, 1.1, 0.84], ["guksu", 0, 5.5, 1.5, 0.96], ["cheoljjuk", 2, 7.2, 1.2, 0.98], ["hoeyang", 0, 8.7, 0.9, 0.70],
	["hoeyang", 1, 23.3, 1.1, 0.80], ["guksu", 2, 24.8, 1.5, 1.02], ["cheoljjuk", 0, 26.5, 1.5, 1.06], ["saenggang", 1, 28.2, 1.1, 0.90], ["guksu", 1, 29.8, 1.7, 0.92], ["jjille", 2, 31.6, 1.4, 0.86], ["cheoljjuk", 1, 33.3, 1.5, 0.86], ["hoeyang", 2, 34.7, 0.9, 0.66],
	["ssari", 2, 45.4, 1.3, 0.92], ["cheoljjuk", 2, 47.0, 1.5, 1.08], ["guksu", 0, 48.7, 1.3, 0.96], ["hoeyang", 0, 50.5, 1.0, 0.82],
	["guksu", 2, 61.5, 1.5, 0.98], ["saenggang", 2, 63.2, 1.2, 0.98], ["cheoljjuk", 0, 65.0, 1.6, 1.10], ["jjille", 0, 67.0, 1.5, 0.92], ["hoeyang", 1, 69.0, 1.0, 0.92], ["guksu", 1, 70.7, 1.4, 0.92], ["ssari", 0, 72.4, 1.3, 0.84],
	["ssari", 1, 83.4, 1.3, 0.92], ["guksu", 0, 85.1, 1.6, 1.02], ["cheoljjuk", 1, 86.8, 1.4, 1.02], ["saenggang", 0, 88.5, 1.2, 0.92], ["guksu", 2, 90.1, 1.5, 0.82],
]
# 소와 물길의 둑, 소나무에서 벽까지 오르는 풀밭의 가장자리. [종, 변형, x, z, 배율]
const POOL := [
	["beodeul", 0, -24.7, -121.8, 0.84], ["beodeul", 2, -26.0, -123.4, 0.72], ["cheoljjuk", 2, -23.2, -123.6, 0.80],
	["beodeul", 1, -21.4, -144.3, 0.74], ["guksu", 2, -19.6, -145.6, 0.78],
	["beodeul", 0, -35.0, -139.6, 0.92], ["beodeul", 1, -35.9, -141.2, 0.86], ["cheoljjuk", 0, -37.2, -139.0, 0.96], ["guksu", 1, -37.6, -142.2, 0.94],
	["beodeul", 2, -34.9, -132.9, 0.90], ["jjille", 1, -36.6, -133.8, 0.86], ["cheoljjuk", 1, -36.4, -131.4, 0.82],
	["guksu", 0, 4.35, -103.5, 0.62], ["cheoljjuk", 2, 7.4, -103.9, 0.74], ["guksu", 2, 9.3, -107.2, 0.82], ["cheoljjuk", 0, 11.2, -111.6, 0.94], ["ssari", 2, 12.8, -112.8, 0.82],
	["guksu", 1, 8.9, -126.5, 0.84], ["cheoljjuk", 2, 10.6, -127.4, 0.86], ["hwasal", 2, 11.6, -131.5, 0.84], ["guksu", 0, 13.2, -132.8, 0.80], ["cheoljjuk", 1, 2.4, -138.5, 0.66],
]
const CLIMBS := [40.0, 56.0, 78.0]
const OPEN := 4.6
const FALL := Rect2(-45.0, -165.0, 115.0, 67.0)  # 위 두 표가 미치는 넓이

var stage: Node3D
var ground
var land
var trunks := {}  # 10 m 칸 → [Vector2]
var stones := {}  # 10 m 칸 → [Vector2, 폭]
var berries: Array = []  # 먼저 서 있는 붉은 열매 덤불(berry)의 [Vector2, 반지름]
var planted: Array = []
var stream: Node
var meadow: Node
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arg := OS.get_cmdline_user_args()
	var spots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPOTS))
	var book := {}
	if FileAccess.file_exists(COUNTS):
		book = JSON.parse_string(FileAccess.get_file_as_string(COUNTS))
	var bad := 0
	for map in arg[0]:
		await _open(map)
		if "--check" in arg:
			bad += _recheck(map)
			continue
		var report := {"old": spots[map].size(), "stands": 0, "refused": {}}
		planted = []
		rng.seed = hash("shrubs:" + map)
		if map == "d":
			report.old += spots.d_wall.size() + spots.d_pool.size()
			_waterfall(report)
		_understory(map, spots[map], report)
		_give_way()
		_write(map, report)
		book[map] = report
		print("PLANT ", map, " ", JSON.stringify(report))
		var out := FileAccess.open(COUNTS, FileAccess.WRITE)
		out.store_string(JSON.stringify(book, " ", true) + "\n")
		out.close()
	quit(1 if bad else 0)


func _open(map: String) -> void:
	change_scene_to_file("res://maps/%s.tscn" % map)
	await scene_changed
	stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	for i in 30:
		await physics_frame
	ground = stage.ground
	land = Land.of(stage)
	stream = stage.find_child("Yeoul", true, false) if map == "d" else null
	trunks = {}
	stones = {}
	meadow = null
	var grove: Node
	for node in stage.find_children("*", "Node3D", true, false):
		if node.has_method(&"path_dist"):
			meadow = node
		if "tree_rows" in node:
			grove = node
			for rows: Dictionary in node.tree_rows.values():
				for list: Array in rows.values():
					for pose: Transform3D in list:
						var p := Vector2(pose.origin.x, pose.origin.z)
						trunks.get_or_add(_cell(p), []).append(p)
	var rocks := []
	if map == "d":
		for rows: Array in JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json")).values():
			for row: Array in rows:
				if row[0] in STONES:
					rocks.append(row)
	else:
		rocks = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % map)).stones
	for row: Array in rocks:
		if not str(row[0]).begins_with("berry") and row[3] > 0.5:
			var p := Vector2(row[1], row[2])
			stones.get_or_add(_cell(p), []).append([p, row[3]])
	_read_berries(grove, rocks)
	if trunks.is_empty():
		push_error("no trees read on " + map)


## 붉은 열매 덤불은 돌의 표에 적혀 있다. grove.gd의 _outcrops()와 같은 뿌리를 지어 clearance.json이 지우고 옮긴 뒤의 자리로 읽는다.
## 반지름은 그물에서 build.gd의 _size()와 같은 법(뿌리에서 끝까지, 튀어나온 3%는 뺀다)으로 잰다.
func _read_berries(grove: Node, rows: Array) -> void:
	berries = []
	var tables := {"berry": []}
	for row: Array in rows:
		if row[0] == "berry":
			var p := Vector2(row[1], row[2])
			var root := Vector3(p.x, ground.height(p.x, p.y), p.y)
			if grove and grove.footprint.takes(root):
				continue
			root.y -= row[3] * 0.04
			tables.berry.append(Transform3D(Basis.from_scale(Vector3.ONE * row[3]), root))
	if tables.berry.is_empty() or not grove:
		return
	var removed: Dictionary = grove.clearance.meadow(tables, {})
	grove.footprint.clear(tables, {}, removed)
	var mesh: Mesh = load("res://art/d/looks/berry.res")
	var far := []
	for part in mesh.get_surface_count():
		for v: Vector3 in mesh.surface_get_arrays(part)[Mesh.ARRAY_VERTEX]:
			far.append(Vector2(v.x, v.z).length())
	far.sort()
	for pose: Transform3D in tables.get("berry", []):
		berries.append([Vector2(pose.origin.x, pose.origin.z), far[int(far.size() * 0.97)] * pose.basis.x.length()])
	if berries.size() != int(grove.counts.get("berry", 0)):
		push_error("berry places differ from the game on " + stage.data.map)


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p / 10.0).floor())


## 두 개체의 뿌리 사이. 포기의 폭은 measure.json의 것이다.
func _size(kind: String, variant: int, scale: float) -> Vector2:
	var row := Thicket.measure(stage.data.map, kind, variant)
	return Vector2(row.wide, row.tall) * scale


## 여기에 심으면 안 되는 까닭들. by_fall은 D의 폭포 둘레다. 벽 밑에 붙여 심으므로 벽 앞이라는 것은 까닭으로 치지 않고,
## land.gd가 통째로 길로 치는 폭포 앞 마당(d_p5)은 그 안에 난 길에서만 떨어지면 된다.
func _deny(p: Vector2, size: Vector2, by_fall := false) -> Array:
	var out := Array(land.bars(p.x, p.y, "rock", size))
	if by_fall:
		out.erase("wall")
		if "path" in out and _path(p) >= 2.3 and not land._roads.any(func(road) -> bool: return road.poly.is_empty() and road.edge(p) <= size.x + 0.6):
			out.erase("path")
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var id := _cell(p) + Vector2i(dx, dz)
			for q: Vector2 in trunks.get(id, []):
				if p.distance_to(q) < 1.0 + 0.2 * size.x and not "trunk" in out:
					out.append("trunk")
			for row: Array in stones.get(id, []):
				if p.distance_to(row[0]) < 0.5 * row[1] + 0.12 and not "stone" in out:
					out.append("stone")
	for row: Dictionary in planted:
		if p.distance_to(row.at) < APART * (size.x + row.size.x):
			out.append("shrub")
			break
	if stream:
		for k in 9:
			var q := p + (Vector2.from_angle(k * TAU / 8.0) * 0.45 if k else Vector2.ZERO)
			if stream._at_bank(Vector3(q.x, ground.height(q.x, q.y), q.y)):
				out.append("stream")
				break
	return out


## 붉은 열매 덤불에 붙었는가. 관목끼리와 같은 간격이다.
func _by_berry(p: Vector2, size: Vector2) -> bool:
	return berries.any(func(row: Array) -> bool: return p.distance_to(row[0]) < APART * (size.x + row[1]))


## 다 심은 뒤 붉은 열매 덤불에 붙은 그루만 가장 가까운 빈자리로 비킨다. 2 m 안에 없으면 뺀다.
## 고르는 동안에 물으면 그 뒤의 난수가 밀려 맵 전체가 다시 짜인다. 여기서는 난수를 쓰지 않아 나머지 그루가 그대로다.
func _give_way() -> void:
	for n in range(planted.size() - 1, -1, -1):
		var row: Dictionary = planted[n]
		if not _by_berry(row.at, row.size):
			continue
		planted.remove_at(n)
		var spot := _beside(row.at, row.size)
		print("  열매 덤불을 비킴 ", row.kind, " ", row.at, " → ", spot)
		if spot.is_finite():
			row.at = spot
			planted.insert(n, row)


func _beside(from: Vector2, size: Vector2) -> Vector2:
	for ring in range(1, 21):
		for k in 24:
			var p := (from + Vector2.from_angle(k * TAU / 24.0) * (0.1 * ring)).snappedf(0.01)
			if not _by_berry(p, size) and _deny(p, size).is_empty():
				return p
	return Vector2.INF


func _add(kind: String, variant: int, p: Vector2, scale: float, size: Vector2, stand: int) -> void:
	planted.append({"kind": kind, "variant": variant, "at": p, "scale": scale, "yaw": rng.randf() * TAU, "size": size, "stand": stand})


# 옛 자리 둘레 ----------------------------------------------------------------

func _understory(map: String, spots: Array, report: Dictionary) -> void:
	var stage_of: String = ["abc", "def", "ghi", "jkl", "mno"].filter(func(s: String) -> bool: return map in s)[0]
	var crowd: Vector2i = CROWD.get(map, Vector2i(2, 4))
	for row: Array in spots:
		var from := Vector2(row[0], row[1])
		var stand: int = (planted[-1].stand if not planted.is_empty() else -1) + 1
		var share := _shares(from, stage_of)
		# 가까운 군락끼리는 같은 종이 이어진다
		var kind := _pick(share, _drift(from))
		var chief := {}
		var n := rng.randi_range(crowd.x, crowd.y)
		for i in n:
			var own := kind if i < 1 or rng.randf() < 0.55 else _pick(share, rng.randf())
			var grown := rng.randf_range(0.45, 1.0) if i == 0 else rng.randf_range(0.0, 0.75)  # 첫 그루는 크고 곁은 작다
			var variant := rng.randi_range(0, 2)
			var done := false
			for attempt in 46:
				var scale := snappedf(lerpf(TASTE[own][0], TASTE[own][1], grown), 0.01)
				var size := _size(own, variant, scale)
				var p := from
				if chief.is_empty():
					p += Vector2.from_angle(rng.randf() * TAU) * (3.4 * sqrt(attempt / 46.0))
				else:
					p = chief.at + Vector2.from_angle(rng.randf() * TAU) * (size.x + chief.size.x) * rng.randf_range(0.55, 1.10)
				p = p.snappedf(0.01)
				var why := _deny(p, size)
				if why.is_empty():
					_add(own, variant, p, scale, size, stand)
					if chief.is_empty():
						chief = planted[-1]
						report.stands += 1
					done = true
					break
				if attempt == 0 and i == 0:
					for word: String in why:
						report.refused[word] = report.refused.get(word, 0) + 1
				if attempt == 30:
					grown = minf(grown, 0.1)  # 좁은 자리에는 작은 포기
			if not done and chief.is_empty():
				report["skipped"] = report.get("skipped", 0) + 1
				break


## 이 자리를 좋아하는 종과 그 정도
func _shares(p: Vector2, stage_of: String) -> Dictionary:
	var here: Dictionary = land.at(p.x, p.y)
	var shore: float = here.water.get("shore", 99.0) if not here.water.is_empty() else 99.0
	shore = minf(shore, maxf(here.channel_edge, 0.0))
	if stream:
		for r: float in [2.0, 4.0]:
			for k in 8:
				var q := p + Vector2.from_angle(k * TAU / 8.0) * r
				if stream._at_bank(Vector3(q.x, ground.height(q.x, q.y), q.y)):
					shore = minf(shore, r)
	var wet := 1.0 - smoothstep(2.5, 6.0, shore)
	var near := 0
	var rocky := smoothstep(18.0, 34.0, here.slope)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for q: Vector2 in trunks.get(_cell(p) + Vector2i(dx, dz), []):
				near += 1 if p.distance_to(q) < 7.0 else 0
			for row: Array in stones.get(_cell(p) + Vector2i(dx, dz), []):
				if row[1] > 0.9 and p.distance_to(row[0]) < 3.0:
					rocky = maxf(rocky, 0.7)
	var shady := smoothstep(0.5, 3.0, near)
	var out := {}
	for kind: String in TASTE:
		var t: Array = TASTE[kind]
		var want: float = t[2] * wet + (1.0 - wet) * (t[4] * rocky + (1.0 - rocky) * lerpf(t[5], t[3], shady))
		out[kind] = want * FAVOUR[stage_of].get(kind, 1.0)
	return out


func _pick(share: Dictionary, at: float) -> String:
	var sum := 0.0
	for kind: String in share:
		sum += share[kind]
	var left := at * sum
	for kind: String in share:
		left -= share[kind]
		if left <= 0.0:
			return kind
	return share.keys()[-1]


## 20 m 남짓마다 바뀌는 고른 난수 0..1
func _drift(p: Vector2) -> float:
	var q := p + Vector2(4.0 * sin(p.y * 0.11), 4.0 * sin(p.x * 0.13))
	return fposmod(float(hash(Vector2i((q / 21.0).floor()))) * 0.6180339, 1.0)


# D의 폭포 ------------------------------------------------------------------

func _waterfall(report: Dictionary) -> void:
	var tally := {"wall": 0, "pool": 0}
	var stand := -1
	var last := -INF
	for row: Array in WALL:
		if row[2] - last > 3.0:
			stand += 1
			report.stands += 1
		last = row[2]
		var ok := false
		for move: Vector2 in [Vector2.ZERO, Vector2(0.4, 0.1), Vector2(-0.4, 0.1), Vector2(0.0, 0.35), Vector2(0.7, 0.3), Vector2(-0.7, 0.3), Vector2(0.0, 0.7)]:
			for shrink: float in [1.0, 0.88]:
				var u: float = row[2] + move.x
				if CLIMBS.any(func(c: float) -> bool: return absf(c - u) < OPEN + 0.35):
					continue
				var p: Vector2 = _face(u, row[3] + move.y).snappedf(0.01)
				var size := _size(row[0], row[1], row[4] * shrink)
				if _path(p) >= 2.3 and _deny(p, size, true).is_empty():
					_add(row[0], row[1], p, snappedf(row[4] * shrink, 0.01), size, stand)
					ok = true
					break
			if ok:
				break
		if ok:
			tally.wall += 1
		else:
			var why := _deny(_face(row[2], row[3]), _size(row[0], row[1], row[4]), true)
			print("  벽 밑에서 뺌 ", row, " ", why, " path ", snappedf(_path(_face(row[2], row[3])), 0.1))
	var at := Vector2.INF
	for row: Array in POOL:
		var from := Vector2(row[2], row[3])
		if at.distance_to(from) > 3.6:
			stand += 1
			report.stands += 1
		at = from
		var ok := false
		for attempt in 60:
			var p := (from + Vector2.from_angle(attempt * 2.39996) * (2.6 * sqrt(attempt / 60.0))).snappedf(0.01)
			var scale: float = row[4] * (1.0 if attempt < 36 else 0.86)
			var size := _size(row[0], row[1], scale)
			if _path(p) >= 2.3 and _deny(p, size, true).is_empty():
				_add(row[0], row[1], p, snappedf(scale, 0.01), size, stand)
				ok = true
				break
		if ok:
			tally.pool += 1
		else:
			print("  둑에서 뺌 ", row, " ", _deny(from, _size(row[0], row[1], row[4]), true), " path ", snappedf(_path(from), 0.1))
	report["waterfall"] = tally


## 벽 d_w1을 따라 u, 벽에서 나온 거리 out의 자리. art/d/fall/foot.gd의 face()와 같다.
func _face(u: float, out: float) -> Vector2:
	var knots := PackedVector2Array()
	var foot := PackedFloat32Array()
	for row: Dictionary in stage.data.walls:
		if row.id == "d_w1":
			for knot: Array in row.line:
				knots.append(Vector2(knot[0], knot[1]))
				foot.append(knot[2])
	var run := 0.0
	var k := 0
	while k < knots.size() - 2 and u > run + knots[k].distance_to(knots[k + 1]):
		run += knots[k].distance_to(knots[k + 1])
		k += 1
	var along := (knots[k + 1] - knots[k]).normalized()
	var t := clampf((u - run) / knots[k].distance_to(knots[k + 1]), 0.0, 1.0)
	var skin: Vector3 = stage.walls["d_w1"].point(maxf(u, 0.2), lerpf(foot[k], foot[k + 1], t) + 0.5)
	return Vector2(skin.x, skin.z) + Vector2(-along.y, along.x) * out


## D에 그려진 길까지의 거리(4.5 m에서 그친다). field.gd의 path_dist()를 읽는다.
func _path(p: Vector2) -> float:
	return meadow.path_dist(p) if meadow else 0.0


# 장부 ----------------------------------------------------------------------

func _write(map: String, report: Dictionary) -> void:
	var kinds := {}
	var text := PackedStringArray()
	for row: Dictionary in planted:
		kinds[row.kind] = kinds.get(row.kind, 0) + 1
		text.append('  ["%s", %d, %.2f, %.2f, %.2f, %.2f, %d]' % [row.kind, row.variant, row.at.x, row.at.y, row.scale, row.yaw, row.stand])
	report["shrubs"] = planted.size()
	report["kinds"] = kinds
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HOME + "plant"))
	var out := FileAccess.open(HOME + "plant/%s.json" % map, FileAccess.WRITE)
	out.store_string('{\n "map": "%s",\n "row": ["종", "변형", "x", "z", "배율", "돌린 각", "군락"],\n "rows": [\n%s\n ]\n}\n' % [map, ",\n".join(text)])


## 지금 장부를 같은 규칙에 다시 묻는다. 지형, 길, 나무가 바뀐 뒤 돌린다.
func _recheck(map: String) -> int:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "plant/%s.json" % map))
	var bad := 0
	planted = []
	for row: Array in plan.rows:
		var p := Vector2(row[2], row[3])
		var size := _size(row[0], int(row[1]), row[4])
		var by_fall := map == "d" and FALL.has_point(p)
		var why := _deny(p, size, by_fall)
		if _by_berry(p, size):
			why.append("berry")
		if not why.is_empty():
			bad += 1
			print("  어긋남 ", row, " ", why)
		planted.append({"at": p, "size": size, "stand": row[6]})
	print("CHECK %s %d shrubs, %d refused" % [map, plan.rows.size(), bad])
	return bad
