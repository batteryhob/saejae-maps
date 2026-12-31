extends SceneTree
## G~I 강변, A~F 기존 절벽과 짧은 실개천의 회귀 시험.
## Godot 스크립트 오류는 종료 코드와 별도로 검사한다.
const Schema := preload("res://src/schema.gd")
const Ground := preload("res://src/geo/ground.gd")
const Wall := preload("res://src/geo/wall.gd")
var failures := 0


func expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)


func _initialize() -> void:
	for field: String in ["a", "b", "c", "d", "e", "f", "g", "h", "i"]:
		var data: Dictionary = load("res://maps/" + field + "_data.gd").DATA
		var sea := field in ["g", "h", "i"]
		expect(Schema.check(data).is_empty(), field + " schema")
		expect(data.has("bank") == sea, field + " bank setting")
		var count := 0
		var extra := 0
		for row: Dictionary in data.walls:
			var posts := Wall.posts(row.line)
			count += row.line.size()
			extra += row.line.size() - posts.size()
			if not sea:
				expect(posts == row.line, row.id + " changed legacy wall")
			elif posts.size() != row.line.size():
				check_feet(row, posts)
		print(field, "  walls=", data.walls.size(), " points=", count, " foot_only=", extra)
	var sample: Dictionary = load("res://maps/g_data.gd").DATA.duplicate(true)
	var row := {"id":"g_s100", "why":"G-3", "kind":"stream",
		"pts":[[0,100,0,2,2,64,62],[1.2,100,0,2,2,64,62]]}
	sample.floors.append(row)
	expect(Schema.check(sample).is_empty(), "short stream rejected by schema")
	for margin: Variant in [0.09, 0.61, "0.35"]:
		sample.bank = margin
		expect(not Schema.check(sample).is_empty(), "invalid bank setting accepted")
	var ground := Ground.new()
	ground.origin = Vector2(-12, -12)
	ground.size = Vector2i(16, 16)
	ground.heights.resize(16 * 16)
	ground.heights.fill(100)
	ground._waves = FastNoiseLite.new()
	var old := ground.heights.duplicate()
	ground._add_banks({"bank":0.35, "floors":[row]})
	expect(ground.heights == old, "1.2 m stream must leave the entire lip intact")
	print("BANK_UNIT failures=", failures)
	quit(int(failures > 0))


func check_feet(row: Dictionary, posts: Array) -> void:
	var wall := Wall.new()
	wall.setup(row)
	var u := 0.0
	for i: int in row.line.size():
		var point: Array = row.line[i]
		if i > 0:
			var prev: Array = row.line[i - 1]
			u += Vector2(point[0] - prev[0], point[1] - prev[1]).length()
		if not posts.has(point):
			var base: float = wall._level(wall._foot, u) - Wall.FOOTING
			expect(base < point[2], row.id + " exposed wall base")
			print(row.id, " u=", u, " cover_m=", point[2] - base)
