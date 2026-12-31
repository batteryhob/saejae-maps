extends SceneTree
## 여우길(g_fox)과 그 옆 두 골을 뺀 모든 바닥에서 여우가 보이는 시점을 센다. 진단용이며 게임과 시험은 쓰지 않는다.
## 사용: godot --headless --path . --script tests/summer/recovery/g-tail.gd -- [data.gd ...]   (없으면 maps/g_data.gd)
## 자리: 길은 1 m마다 폭의 다섯 줄, 마당은 1 m 격자. 시점: 눈, 뛰어오른 눈, 여우 쪽에서 -45~45도 돌린 카메라 다섯.
## 여우 몸의 24점 가운데 하나라도 광선이 닿으면 보인 것이다.
const Ground := preload("res://src/geo/ground.gd")
const Solids := preload("res://src/geo/solids.gd")
const SKIP := ["g_fox", "g_foxnook", "g_foxgap"]
var space: PhysicsDirectSpaceState3D
var ground: RefCounted


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.is_empty():
		paths = PackedStringArray(["res://maps/g_data.gd"])
	for path: String in paths:
		await _measure(path)
	quit()


func _measure(path: String) -> void:
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(path)
	if script.reload() != OK:
		return
	var data: Dictionary = script.get_script_constant_map()["DATA"].duplicate(true)
	ground = Ground.new()
	ground.setup(data)
	var world := Node3D.new()
	root.add_child(world)
	ground.build(world)
	for row: Dictionary in data["solids"]:
		var piece := Node3D.new()
		world.add_child(piece)
		Solids.build(row, piece)
	for i in 3:
		await physics_frame
	space = world.get_world_3d().direct_space_state
	var body := PackedVector3Array()
	for x: float in [-0.7, 0.0, 0.7]:
		for y: float in [0.6, 1.0, 1.4, 1.75]:
			for z: float in [-0.5, 0.5]:
				body.append(Vector3(-118 + x, ground.height(-118, 202) + y, 202 + z))
	print("== ", path.get_file())
	var total := 0
	var seen := 0
	var leaks := 0
	for row: Dictionary in data["floors"]:
		if row["id"] in SKIP:
			continue
		var feet := _feet(row)
		var here := 0
		for p in feet:
			var foot := Vector3(p.x, ground.height(p.x, p.y), p.y)
			var yaw := atan2(p.x + 118.0, p.y - 202.0)
			var eyes := [foot + Vector3.UP * 1.6, _camera(foot + Vector3.UP * 1.2, yaw)]
			for turn: float in [-45.0, -22.0, 0.0, 22.0, 45.0]:
				eyes.append(_camera(foot, yaw + deg_to_rad(turn)))
			for eye: Vector3 in eyes:
				total += 1
				var open := false
				for q in body:
					if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, q, 1)).is_empty():
						if _buried(eye, q):
							leaks += 1
						else:
							open = true
							break
				here += int(open)
		seen += here
		if here > 0:
			print("  %s: 시점 %d 가운데 %d에서 보임" % [row["id"], feet.size() * 7, here])
	print("  합계: 시점 %d, 여우가 보인 시점 %d, 격자 변으로 샌 광선 %d" % [total, seen, leaks])
	world.queue_free()
	await physics_frame


func _feet(row: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if row["kind"] == "pad":
		var box := Rect2(row["poly"][0][0], row["poly"][0][1], 0.0, 0.0)
		for q: Array in row["poly"]:
			box = box.expand(Vector2(q[0], q[1]))
		for i in int(box.size.x) + 1:
			for j in int(box.size.y) + 1:
				var p := box.position + Vector2(i, j)
				if ground.floor_at(p.x, p.y) == row["id"]:
					out.append(p)
		return out
	var rows: Array[PackedFloat32Array] = Ground.trace(row["pts"], 1.0)
	for n in rows.size():
		var r := rows[n]
		var a := rows[maxi(n - 1, 0)]
		var b := rows[mini(n + 1, rows.size() - 1)]
		var way := Vector2(b[0] - a[0], b[2] - a[2]).normalized()
		for t: float in [-0.85, -0.45, 0.0, 0.45, 0.85]:
			out.append(Vector2(r[0], r[2]) + Vector2(way.y, -way.x) * t * (r[4] if t > 0 else r[5]))
	return out


## 게임 카메라의 기본 자리: 허리에서 뒤로 5.5 m, 아래로 8도
func _camera(foot: Vector3, yaw: float) -> Vector3:
	var pivot := foot + Vector3.UP * 1.5
	var back := Basis.from_euler(Vector3(deg_to_rad(-8.0), yaw, 0.0)) * Vector3.BACK
	var goal := pivot + back * 5.5
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, goal + back * 0.2, 1))
	if not hit.is_empty():
		return pivot + back * maxf(pivot.distance_to(hit.position) - 0.3, 0.0)
	return goal


## 광선이 삼각면의 변에 정확히 걸리면 땅을 뚫고 샌다. 높이표에서 0.3 m 넘게 묻히는 선은 보인 것으로 치지 않는다.
func _buried(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b) / 0.25)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if ground.height(p.x, p.z) - p.y > 0.3:
			return true
	return false
