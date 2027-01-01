extends "probe.gd"
## 내려놓은 돌이 있는 맵에 다시 들어온다. 바닥이 달라졌으면 돌도 기록도 저장도 지금 바닥에 있어야 한다.
## 바닥이 사라진 돌은 원래 자리로 돌아가고, 그 안내가 새로 선 화면에 떠야 한다.
## 지형은 그대로 두고 기록의 높이를 어긋나게 적어, 내려놓은 뒤에 마루가 낮아지거나 높아지거나 없어진 판을 대신한다.
## 바닥이 그대로인지는 위아래 1 m로 가른다(docs/contracts.md 6절). 그 바로 안과 밖을 위아래에서 하나씩 본다.

const SHIFT := {"b_stone1": 0.99, "b_stone2": -0.99}  # 1 m 안. 다른 맵에서 온 돌 → 바닥에서 어긋난 높이
const GONE := {"a_stone1": 1.01, "c_stone1": -1.01}  # 1 m 밖이라 바닥이 없는 돌. 이 맵의 것과 다른 맵의 것이다
const RETURNED := "소원성취돌이 처음 있던 자리로 돌아갔다."


func _test() -> void:
	if not expect(not FileAccess.file_exists("user://s1.json"), "저장이 없는 프로필에서만 돌린다: %s" % OS.get_user_data_dir()):
		return
	change_scene_to_file("res://maps/a.tscn")
	if not expect(await arrived(0), "감돌벼루가 열린다"):
		return
	var entry: Vector3 = world.player.global_position
	var floors := {}
	for id: String in SHIFT:
		floors[id] = world.on_floor(id, entry + Vector3.RIGHT * signf(SHIFT[id]) * 1.2)
		_leave(id, floors[id] + Vector3.UP * SHIFT[id])
	for id: String in GONE:
		_leave(id, world.on_floor(id, entry) + Vector3.UP * GONE[id])

	journey.travel("a", "")
	if not expect(await arrived(1), "같은 맵에 다시 들어온다"):
		return
	await ticks(5)
	for id: String in SHIFT:
		expect(world.piece(id).global_position.is_equal_approx(floors[id]), id + "이 지금 바닥에 닿는다")
		expect(journey.stone(id)["pos"] == world.piece(id).global_position, id + "의 기록이 놓인 자리와 같다")
	var home: Node3D = world.piece("a_stone1")
	expect(journey.stone("a_stone1").is_empty() and home.visible
			and home.global_position.is_equal_approx(world.on_floor("a_stone1", world.where(home.row))), "이 맵의 돌은 원래 자리로 돌아간다")
	expect(journey.stone("c_stone1").is_empty() and world.piece("c_stone1") == null, "다른 맵의 돌은 제 맵으로 돌아간다")
	expect(shown(RETURNED), "돌아갔다는 안내가 화면에 뜬다")

	journey.pray("a_prayer")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://s1.json"))["stones"]
	for id: String in SHIFT:
		var pos: Array = saved[id]["pos"]
		expect(Vector3(pos[0], pos[1], pos[2]) == world.piece(id).global_position, id + "의 저장이 놓인 자리와 같다")
	expect(saved.size() == SHIFT.size(), "돌아간 돌은 저장에 없다")

	var before: Dictionary = journey.snapshot()["stones"]
	notes.clear()
	journey.resume()
	if not expect(await arrived(2) and arrivals.back() == ["a", "a_prayer"], "기도한 자리에서 이어 한다"):
		return
	await ticks(5)
	expect(journey.snapshot()["stones"] == before, "바닥이 그대로면 기록도 그대로다")
	for id: String in SHIFT:
		expect(journey.stone(id)["pos"] == world.piece(id).global_position, "이어 해도 %s의 기록이 놓인 자리와 같다" % id)
	expect(not said(RETURNED), "돌아갔다는 안내는 한 번뿐이다")


## 이 맵의 그 자리에 내려놓은 것으로 적는다.
func _leave(id: String, pos: Vector3) -> void:
	journey.lift(id)
	journey.set_down("a", pos)
