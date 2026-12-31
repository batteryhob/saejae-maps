extends "../spring/qa-art/field.gd"
## 한 맵을 한 프로세스에서 상태별로 열어 그림 교체가 판정, 카메라, 물의 자리를 바꾸지 않는지 본다.
## 입력, 벽 붙기, 돌 줍기는 봄 검사기의 것을 그대로 쓴다. 대역은 swap.py가 mounts/<상태>에 만들어 둔다.

const ANY := 0xFFFFFFFF

var planned := OS.get_environment("PLANNED") == "1"
var facts := {}


func run():
	feature = OS.get_environment("FEATURE")
	journey = root.get_node("Journey")
	var states := {}
	for state: String in OS.get_environment("STATES").split(","):
		print("STATE ", state)
		issues = []
		facts = {"issues": issues}
		_mount(state, true)
		await _open()
		mode = "swap" if state in ["parts", "full"] else state  # 봄 검사기는 swap에서 대역의 on_state를 틱마다 대조한다
		_look_over(state)
		if state != "flip":
			await _play()
		if state == "plain":  # 정상 충돌 교체에 쓸 지면. 원래 삼각면 그대로다
			var saved := ResourceSaver.save(world._made.shells["ground"], "res://mounts/solid/pieces/%s/support.scn" % field, ResourceSaver.FLAG_COMPRESS)
			expect(saved == OK, "save the ground shell")
		_mount(state, false)
		states[state] = facts
	var file := FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
	file.store_line(JSON.stringify({"field": field, "states": states}))
	file.close()
	print("SWAP_DONE ", field)
	quit()


## 대역을 제자리에 놓거나 되돌린다. flip은 물 계획 파일만 있던 것은 없애고 없던 것은 만든다.
func _mount(state: String, on: bool) -> void:
	var pairs := []
	for folder: String in ["art", "pieces"]:
		pairs.append(["res://mounts/%s/%s" % [state, folder], "res://" + folder])
	if state == "flip":
		var plan := ["res://mounts/flip/plan.gd", "res://maps/%s_water.gd" % field]
		if planned:
			plan.reverse()
		pairs.append(plan)
	for pair: Array in pairs:
		if not on:
			pair.reverse()
		if FileAccess.file_exists(pair[0]) or DirAccess.dir_exists_absolute(pair[0]):
			expect(DirAccess.rename_absolute(pair[0], pair[1]) == OK, "mount " + pair[1])


## 진행을 비우고 맵을 새로 연다. 지면과 벽은 map_root가 남겨 둔 것을 다시 쓴다.
func _open() -> void:
	var stage: int = journey.stage_of(field)
	journey._adopt(journey._blank(stage))
	change_scene_to_file("res://maps/%s.tscn" % field)
	await scene_changed
	world = current_scene
	if not world._open:
		await world.playable
	player = world.player
	expect(world.data.map == field and journey.stage == stage, "wrong map or stage")
	watched = []
	events = {}
	moving = false
	checks = 0
	checksum = HashingContext.new()
	checksum.start(HashingContext.HASH_SHA256)
	await still(60)


func _look_over(state: String) -> void:
	var mounted := DirAccess.get_files_at("res://art/" + field) if DirAccess.dir_exists_absolute("res://art/" + field) else PackedStringArray()
	load("res://src/view/blockout.gd").dress(world)  # 두 번 입혀도 늘지 않아야 한다
	var skins := {"Sky": world.get_node("Sky")}
	var census := []
	for node: Node3D in get_nodes_in_group("piece"):
		if not world.is_ancestor_of(node):
			continue
		var id: String = node.get_meta("id")
		expect(world.piece(id) == node, "lookup " + id)
		expect(node.find_children("Skin*", "", false, false).size() == 1, "one skin " + id)
		skins[id] = node.get_node("Skin")
		if node.get_meta("kind") in [feature, "dummy", "stone"]:
			watched.append(node)
		var row := [id, node.get_meta("kind"), node.global_transform, node.process_mode]
		for part: Node in [node] + node.find_children("*", "CollisionObject3D", true, false):
			if part is CollisionObject3D and not skins[id].is_ancestor_of(part):
				row.append([part.get_class(), part.global_transform, part.collision_layer, part.collision_mask, part.get_shape_owners().size()])
		census.append(row)
	var worn := 0
	var disabled := 0
	for id: String in skins:
		var skin: Node = skins[id]
		var path := "res://art/%s/%s.tscn" % [field, id] if id + ".tscn" in mounted else ""
		expect(skin.scene_file_path == path and skin.has_node("UnitMesh") == (path != ""), "visual " + id)
		worn += int(path != "")
		for part: Node in [skin] + skin.find_children("*", "", true, false):
			expect(not (part is Camera3D and part.get_viewport() == root), "stray camera " + id)
			if "collision_layer" in part:
				disabled += 1
				expect(part.collision_layer == 0 and part.collision_mask == 0, "live collision %s/%s" % [id, part.name])
	_check_water(state, skins["ground"])
	facts.merge({"pieces": census.size(), "worn": worn, "disabled": disabled, "ground": world.piece("ground").scene_file_path,
			"census": _hash(census), "touch": _hash(_touch_map()), "snapshot": _hash([world.snapshot(), journey.snapshot()])})


## 물은 한 겹이다. 기본 지면이면 계획이 있는 맵만 Water.tscn을 쓰고, 그림이나 충돌을 통째로 바꾼 지면은 그 장면이 물까지 맡는다.
func _check_water(state: String, skin: Node) -> void:
	var want: String = {"full": "embedded", "parts": "standalone" if planned else "none", "flip": "none" if planned else "standalone"}.get(state, "none")
	var got := "none"
	for water: Node in skin.find_children("Water*", "", true, false):
		var form := "embedded" if water.has_meta("embedded") else "standalone"
		got = form if got == "none" else got + "+" + form
		if form == "standalone":
			expect(water.scene_file_path == "res://art/%s/Water.tscn" % field and water.get_parent() == skin, "water path")
	facts["water"] = got
	expect(got == want, "water is %s, expected %s" % [got, want])


## 배치한 자리마다 모든 레이어로 위에서 내려다본다. 대역의 충돌이 남았으면 여기에 걸린다.
func _touch_map() -> Array:
	var out := []
	var space := root.get_world_3d().direct_space_state
	for id: String in world._rows:
		if world._lists[id] == "relief" and not world._rows[id].relief.any(
				func(bump: Dictionary) -> bool: return bump.id == id and bump.kind in ["cone", "fan"]):
			continue  # 능각과 홈에는 설 자리가 없다
		var at: Vector3 = world.anchor(id)
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 4.0, ANY)
		ray.collide_with_areas = true
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			var node: Node = hit.collider
			while not node.has_meta("id") and node != world:
				node = node.get_parent()
			out.append([id, node.get_meta("id", ""), hit.position, hit.normal])
	facts["touched"] = out.size()
	return out


## 첫 전투터에서 달리고 돌아보고 지물을 찬다. 첫 벽에 붙어 올려다본 뒤 놓고, 첫 돌을 들었다가 칼을 뽑아 떨어뜨린다.
func _play() -> void:
	var arena: Dictionary = world.data.arenas[0]
	await start(arena.center, Vector3.FORWARD)
	for _k in 25:
		await step({"run": 1.0, "move_forward": 1.0, "look_left": 0.55})
	for _k in 26:
		await step({"move_back": 1.0, "look_right": 0.55})
	expect(air == 0, "lost ground in the yard")
	var rock: Node3D = occupants(arena, feature)[0]
	var target: Node3D = null
	for dummy: Node3D in occupants(arena, "dummy"):
		if target == null or dummy.global_position.distance_to(rock.global_position) < target.global_position.distance_to(rock.global_position):
			target = dummy
	var way: Vector3 = horizontal(target.global_position - rock.global_position).normalized()
	await start(rock.global_position - way * 1.35, way)
	await step({"kick": 1.0})
	await still(35)
	expect(rock.state() == "out" and target.state() == "stunned", "kick %s %s, %s %s" % [rock.id, rock.state(), target.id, target.state()])
	var wall: Dictionary = await wall_approach(world.data.walls[0], 0)
	await take_stone()
	sample([world.snapshot(), journey.snapshot()])
	facts.merge({"kick": rock.id, "wall": wall.tries[-1], "stone": out.stone, "events": events, "ticks": checks, "trace": checksum.finish().hex_encode()})


static func _hash(data: Variant) -> String:
	return var_to_str(data).sha256_text()
