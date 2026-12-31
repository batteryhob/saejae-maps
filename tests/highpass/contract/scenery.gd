extends "probe.gd"
## 계절 지물은 장면에 보이고, 적을 놓을 후보 지점은 맵 데이터와 좌표로만 남는다.

const STAGES := {4: ["leaf", "jkl"], 5: ["snow", "mno"]}
var kind := ""


func _test() -> void:
	var stage := option("stage").to_int()
	kind = STAGES[stage][0]
	for map in STAGES[stage][1]:
		var count := arrivals.size()
		change_scene_to_file("res://maps/%s.tscn" % map)
		if not expect(await arrived(count), map + "가 열린다"):
			return
		_field(map)


func _field(map: String) -> void:
	var features: Array = world.props_of(kind)
	var arenas: Array = world.data["arenas"]
	expect(features.size() == arenas.size() and not features.is_empty(), map + " 마당마다 계절 지물 하나")
	expect(world.props_of("dummy").is_empty(), map + " 후보에 노드 없음")
	var pieces: Dictionary = world.snapshot().pieces
	for arena: Dictionary in arenas:
		var here := features.filter(func(item: Node3D) -> bool: return item.row.arena == arena.id)
		if not expect(here.size() == 1, arena.id + " 지물 하나"):
			continue
		var prop: Node3D = here[0]
		expect(prop.is_visible_in_tree() and prop.get_node("Skin").get_child_count() > 0, prop.id + " 지물 표시")
		expect(prop.state() == "on" and prop.collision_layer == 0 and prop.collision_mask == 0, prop.id + " 비상호작용 지물")
		expect(prop.global_position.is_equal_approx(world.on_floor(prop.id, world.where(prop.row))), prop.id + " 배치 위치")
		var sites := props_in(world.data, "dummy").filter(func(row: Dictionary) -> bool: return row.arena == arena.id)
		expect(sites.size() >= 2, arena.id + " 후보 지점")
		for row: Dictionary in sites:
			expect(not pieces.has(row.id) and world.piece(row.id) == null, row.id + " 위치만 보존")
			expect(world.anchor(row.id).is_equal_approx(world.where(row)), row.id + " 지면 좌표")
