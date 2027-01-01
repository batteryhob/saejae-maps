extends SceneTree
## 홀로 솟은 격자점만 필요한 만큼 낮추고 나머지 지면은 그대로 두는지 본다. docs/terrain.md T-18
## QA_MAP에 맵 글자를 주면(예: fm) 그 맵들의 지면도 낮추기 전과 견주고, 없으면 작은 격자의 규칙만 본다.
## godot --headless --path <사본> --script res://tests/spike_spec.gd
const Ground := preload("res://src/geo/ground.gd")
const SIDE := 13
const MID := 6 * SIDE + 6
const WALK := 40.0  # 플레이어가 걷는 가장 급한 면(도)

var failures := 0


## 낮추기 직전의 지면을 적어 둔다.
class Watched extends "res://src/geo/ground.gd":
	var was: PackedFloat32Array

	func _trim() -> void:
		was = heights.duplicate()
		super()


func _initialize() -> void:
	lone()
	rib()
	wall()
	crest()
	road()
	for key: String in OS.get_environment("QA_MAP"):
		survey(key)
	print("SPIKE_UNIT failures=", failures)
	quit(1 if failures else 0)


func expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)


## 동쪽으로 1 m 갈 때마다 fall만큼 내려가는 땅에 add(격자점 번호: 더할 높이)를 얹는다.
func slope(fall: float, add: Dictionary) -> Watched:
	var ground := Watched.new()
	ground.size = Vector2i(SIDE, SIDE)
	ground._gain = 1.0
	ground._waves = FastNoiseLite.new()
	for at: int in SIDE * SIDE:
		ground.heights.append(100.0 - at % SIDE * Ground.CELL * fall + add.get(at, 0.0))
	return ground


## 낮춘 격자점. 어느 지면에서든 지켜야 할 조건도 함께 본다.
func trim(ground: Watched, what: String) -> Array:
	ground._trim()
	return changed(ground, what)


func changed(ground: Watched, what: String) -> Array:
	var now := ground.heights
	var out: Array = range(now.size()).filter(func(at: int) -> bool: return now[at] != ground.was[at])
	var after := faces(ground)
	ground.heights = ground.was
	var before := faces(ground)
	for at: int in out:
		expect(now[at] < ground.was[at], "%s: %d번 점을 돋웠다" % [what, at])
		expect(over(ground, at, before) > Ground.LONE, "%s: 홀로 솟지 않은 %d번 점을 낮췄다" % [what, at])
	ground.heights = now
	for at: int in out:
		expect(over(ground, at, after) > Ground.LONE - 0.05, "%s: %d번 점을 너무 낮췄다" % [what, at])
	expect(after.size() == before.size(), "%s: 면의 수가 다르다" % what)
	var turned := 0
	var walks := 0
	for n: int in range(0, before.size(), 3):
		turned += int(range(3).any(func(k: int) -> bool: return flat(before[n + k]) != flat(after[n + k])))
		walks += int(walkable(before, n) != walkable(after, n))
	expect(turned == 0, "%s: 대각선이 바뀐 면 %d개" % [what, turned])
	expect(walks == 0, "%s: 걷는 면이 생기거나 없어진 곳 %d개" % [what, walks])
	return out


## 충돌과 그림이 함께 쓰는 삼각형
func faces(ground: Ground) -> PackedVector3Array:
	return ground._faces(Vector2i.ZERO, ground.size - Vector2i.ONE)


static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func walkable(soup: PackedVector3Array, n: int) -> bool:
	var up := (soup[n + 2] - soup[n]).cross(soup[n + 1] - soup[n]).normalized()
	return absf(up.y) >= cos(deg_to_rad(WALK))


## 격자점 at이 같은 삼각형에 든 가장 높은 이웃보다 솟은 높이. 구현을 빌리지 않고 삼각형에서 센다.
static func over(ground: Ground, at: int, soup: PackedVector3Array) -> float:
	var wide: int = ground.size.x - 1
	var spot := Vector2i(at % ground.size.x, floori(float(at) / ground.size.x))
	var p := ground.origin + Vector2(spot) * Ground.CELL
	var top := -INF
	for cell: int in 4:
		var from: int = ((spot.y - 1 + (cell >> 1)) * wide + spot.x - 1 + cell % 2) * 6
		for n: int in [from, from + 3]:
			var corners := [soup[n], soup[n + 1], soup[n + 2]]
			var others := corners.filter(func(q: Vector3) -> bool: return flat(q).distance_to(p) > 0.1)
			if others.size() == 2:
				top = maxf(top, maxf(others[0].y, others[1].y))
	return ground.heights[at] - top


## 홀로 선 바늘은 그 점만 LONE까지 낮아지고 평지에도 걷는 턱이 생기지 않는다. 기울기 2에서는 LONE까지 낮추면 위쪽 칸의
## 대각선이 바뀌므로 그 직전인 3 m에서 멈춘다.
func lone() -> void:
	for row: Array in [[0.0, Ground.LONE], [1.0, Ground.LONE], [2.0, 3.0]]:
		var what := "기울기 %.0f의 바늘" % row[0]
		var ground := slope(row[0], {MID: 12.0})
		expect(trim(ground, what) == [MID], "%s: 그 점만 낮아지지 않았다" % what)
		expect(absf(over(ground, MID, faces(ground)) - row[1]) < 0.05, "%s: %.0f m만 남지 않았다" % [what, row[1]])
		expect(trim(ground, what).is_empty(), "%s: 두 번 훑으면 더 낮아진다" % what)
	expect(trim(slope(0.0, {MID: Ground.LONE - 0.05}), "낮은 톱니").is_empty(), "낮은 톱니를 깎았다")


## 삼각형으로 이어진 날등과 봉우리는 그대로다. 대각선이 이어 주지 않는 방향의 날등은 점마다 바늘이다.
func rib() -> void:
	for step: int in [1, SIDE, SIDE + 1, SIDE - 1]:
		var add := {}
		for n: int in range(-4, 5):
			add[MID + n * step] = 12.0
		var low := trim(slope(0.0, add), "날등")
		expect(low.size() == (9 if step == SIDE - 1 else 0), "%d칸씩 이어진 날등에서 %d점을 낮췄다" % [step, low.size()])
	var hill := {}
	for at: int in SIDE * SIDE:
		hill[at] = maxf(0.0, 14.0 - 2.0 * Vector2(at % SIDE - 6, floori(float(at) / SIDE) - 6).length())
	expect(trim(slope(0.0, hill), "봉우리").is_empty(), "봉우리를 깎았다")


## 벽 띠와 둘레 4 m는 그대로 둔다.
func wall() -> void:
	for away: float in [2.0, 40.0]:
		var ground := slope(2.0, {MID: 12.0})
		var x: float = 6.0 * Ground.CELL + 3.0 + away  # 벽 앞 띠의 폭 3 m 밖으로 away만큼 떨어진다
		ground._add_band({"id": "t_w1", "apron": 3.0, "line": [[x, -30.0, 0.0, 20.0], [x, 30.0, 0.0, 20.0]]})
		expect(trim(ground, "벽 곁").is_empty() == (away < 4.0), "벽 띠에서 %.0f m 떨어진 바늘을 잘못 다뤘다" % away)


## 데이터가 적은 마루는 그대로 두고, 거기서 깎여 내려온 바늘은 낮춘다.
func crest() -> void:
	for deep: float in [0.0, 30.0]:
		var ground := slope(2.0, {MID: 12.0})
		ground._r_at = PackedVector2Array([Vector2(6, 6) * Ground.CELL])
		ground._r_ab = PackedVector2Array([Vector2.ZERO])
		ground._r_way = PackedVector2Array([Vector2.ZERO])
		ground._r_form = PackedVector4Array([Vector4(ground.heights[MID] + deep, 1.0, 0.0, 1.0)])
		ground._r_turn = PackedVector4Array([Vector4.ZERO])
		expect(trim(ground, "마루").is_empty() == (deep == 0.0), "마루에서 %.0f m 깎인 바늘을 잘못 다뤘다" % deep)


## 길이 정한 높이는 그대로다.
func road() -> void:
	var ground := slope(2.0, {MID: 12.0})
	var y: float = ground.heights[MID]
	var row: Array = [6.0 * Ground.CELL, y, 0.0, 2.0, 2.0, 60.0, 60.0]
	var end: Array = row.duplicate()
	end[2] = 18.0
	ground._add_strip({"id": "t_f1", "kind": "trail", "pts": [row, end]})
	expect(trim(ground, "길").is_empty(), "길을 깎았다")


func survey(key: String) -> void:
	var ground := Watched.new()
	ground.setup(load("res://maps/%s_data.gd" % key).DATA)
	var moved := changed(ground, key)
	var soup := faces(ground)
	var left := 0
	for iz: int in range(1, ground.size.y - 1):
		for at: int in range(iz * ground.size.x + 1, (iz + 1) * ground.size.x - 1):
			var y: float = ground.heights[at]
			if minf(y - ground.heights[at - 1], y - ground.heights[at + 1]) > Ground.LONE:
				left += int(over(ground, at, soup) > Ground.LONE)
	var most := 0.0
	for at: int in moved:
		most = maxf(most, ground.was[at] - ground.heights[at])
	print("SPIKE_MAP ", key, " lowered=", moved.size(), " most=", snappedf(most, 0.01), " left=", left)
