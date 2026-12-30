extends RefCounted
## 지은 것의 발치에 붙는 풀. 물건 곁 3 m를 비우는 규칙(src/geo/land.gd) 때문에 새 건물이 맨 마당에 얹힌 듯 보인다.
## 드나들고 집고 쌓는 쪽은 비워 둔 채 벽 밑, 기둥 뒤, 돌 옆에만 몇 포기를 세운다.
##
##     Fringe.sow(stage, self, [["grass", Vector3(x, y, z), 배율, 방위], ...])   # 자리는 월드 좌표
##
## 맵의 풀과 같은 그물과 재질을 grove.gd(D는 field.gd)에 맡겨 세우므로 색, 눈, 비, 밤빛이 이어진다. 배치표와 난수는
## 건드리지 않아 이미 심은 포기는 그대로다. 심기 전에 Built.settle()을 기다려 계절이 다 선 뒤에 부른다.

# 맵마다 발치에 두는 종. 앞의 것이 흔하다. 키가 큰 억새, 진달래, 원추리는 tall로 부른 자리에만 쓴다.
const LOW := {
	"a": ["grass"], "b": ["grass"], "c": ["grass"],
	"d": ["grass", "grass", "fern", "flower"], "e": ["grass", "fern", "fern", "flower"], "f": ["grass", "grass", "flower", "fern"],
	"g": ["grass", "grass", "fern", "hosta"], "h": ["grass", "fern", "hosta", "rockfern"], "i": ["grass", "fern", "fern", "hosta"],
	"j": ["grass", "grass", "grass", "flower"], "k": ["grass", "grass", "grass", "yellow"], "l": ["grass"],
	"m": ["grass"], "n": ["grass"], "o": ["grass"],
}
const TALL := {
	"a": ["silver"], "b": ["silver"], "c": ["silver", "azalea"],
	"d": ["azalea", "fern"], "e": ["azalea", "fern"], "f": ["azalea", "yellow"],
	"g": ["daylily", "fern"], "h": ["fern", "daylily"], "i": ["fern", "daylily"],
	"j": ["silver"], "k": ["silver", "azalea"], "l": ["silver"], "m": ["silver"], "n": ["silver"], "o": ["silver"],
}
const REACH := 58.0  # 이보다 멀면 그리지 않는다. 풀은 그 전에 셰이더가 거둔다


static func pick(stage: Node, rng: RandomNumberGenerator, tall := false) -> String:
	var kinds: Array = (TALL if tall else LOW).get(stage.data.map, ["grass"])
	return kinds[rng.randi() % kinds.size()]


## 땅 위의 한 자리. 길, 물, 가파른 비탈이면 null이다.
static func root(stage: Node, x: float, z: float) -> Variant:
	var y: float = stage.ground.height(x, z)
	var grade := Vector2(stage.ground.height(x + 0.5, z) - stage.ground.height(x - 0.5, z),
			stage.ground.height(x, z + 0.5) - stage.ground.height(x, z - 0.5))
	if grade.length() > 1.1:
		return null
	return Vector3(x, y - 0.035 - 0.06 * grade.length(), z)


static func sow(stage: Node, host: Node3D, rows: Array) -> void:
	var tables := {}
	for row: Array in rows:
		var key := "%s_1_%d" % [row[0], absi(hash(Vector3i((row[1] * 100.0).round()))) % 3]
		if not tables.has(key):
			tables[key] = []
		tables[key].append(Transform3D(Basis(Vector3.UP, row[3]).scaled(Vector3.ONE * row[2]), row[1]))
	var bed := Node3D.new()
	bed.name = "Fringe"
	bed.top_level = true
	host.add_child(bed)
	bed.global_transform = Transform3D.IDENTITY
	var skin := stage.get_node(^"Pieces/ground/Skin")
	var grove := skin.get_node_or_null(^"SeasonStudy")
	if grove:
		if grove.dusk and grove.dusk.burn:
			grove.dusk.burn.graze(tables)  # 탄 자리에는 둘레의 풀과 같은 몫만 남는다
		grove._submit(bed, tables, true, {}, grove.climate == 0.0)
	else:
		bed.set_meta(&"lod", 0)
		skin.get_node(^"Dressing").commit(bed, tables)
	for view: GeometryInstance3D in bed.get_children():
		view.visibility_range_end = REACH
