extends SceneTree
# 고정 자세에서 화면의 어느 화소가 지정한 턱인지 광선으로 가려낸다. 플레이어와 카메라를 게임에 되돌려 놓지 않는다.
# 윗면과 아랫면을 나누어 적는다. 화면을 찍지 않으므로 창 없이 돈다.

const STEP := 4


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var args: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("VISION_CONFIG")))
	var field: String = args.field
	if change_scene_to_file("res://maps/%s.tscn" % field) != OK:
		quit(2)
		return
	await scene_changed
	var level: Node = current_scene
	if not level._open:
		await level.playable
	for i in 60:
		await process_frame
	var data: Dictionary = load("res://maps/%s_data.gd" % field).DATA
	var ledges := []
	for wall: Dictionary in data.walls:
		for part: Dictionary in wall.relief:
			if part.id in args.ledges:
				ledges.append(_frame(wall, part))
	var camera := Camera3D.new()
	level.add_child(camera)
	camera.make_current()
	var space := camera.get_world_3d().direct_space_state
	var report := []
	for row: Dictionary in args.views:
		var b: Array = row.basis
		camera.global_transform = Transform3D(Basis(_v(b[0]), _v(b[1]), _v(b[2])), _v(row.origin))
		camera.fov = row.fov
		camera.force_update_transform()
		await process_frame
		var size := Vector2(1280, 720)
		var tall := tan(deg_to_rad(float(row.fov)) * 0.5)
		var cells := {}
		for ledge: Dictionary in ledges:
			cells[ledge.id] = {"top": [], "under": []}
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask = 1
		ray.from = camera.global_position
		for y in range(STEP / 2, int(size.y), STEP):
			for x in range(STEP / 2, int(size.x), STEP):
				var view := Vector3((x / size.x * 2.0 - 1.0) * tall * size.x / size.y, (1.0 - y / size.y * 2.0) * tall, -1.0)
				ray.to = ray.from + camera.global_basis * view.normalized() * 400.0
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					continue
				for ledge: Dictionary in ledges:
					var kind := _part(ledge, hit.position, hit.normal)
					if kind:
						cells[ledge.id][kind].append([x, y])
		report.append({"label": row.label, "cells": cells})
	var f := FileAccess.open(args.out.path_join("marks.json"), FileAccess.WRITE)
	f.store_line(JSON.stringify({"step": STEP, "views": report}))
	f.close()
	quit()


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


# 턱이 앉은 벽의 자리와 방향
static func _frame(wall: Dictionary, part: Dictionary) -> Dictionary:
	var line: Array = wall.line
	var gone := 0.0
	for i in line.size() - 1:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[i + 1][0], line[i + 1][1])
		var step := a.distance_to(b)
		if part.u <= gone + step or i == line.size() - 2:
			var along := (b - a) / step
			var half: float = part.half
			return {"id": part.id, "at": a + along * (float(part.u) - gone), "along": along, "out": Vector2(-along.y, along.x), "y": part.y,
				"reach": half + minf(half / 3.0, float(part.out) * 0.5), "jut": part.out, "root": part.root}
		gone += step
	return {}


# 벽면에서 나온 바위만 센다. 벽면은 seat가 0.45 m까지 나올 수 있어 그보다 0.35 m 더 나온 자리부터다.
static func _part(ledge: Dictionary, p: Vector3, n: Vector3) -> String:
	var d := Vector2(p.x, p.z) - (ledge.at as Vector2)
	var x := d.dot(ledge.along)
	var depth := d.dot(ledge.out)
	var down: float = float(ledge.y) - p.y
	if depth > float(ledge.jut) + 1.2:
		return ""
	if absf(x) <= float(ledge.reach) and down > -1.6 and down < 0.9 and n.y > 0.7 and depth > 0.3:
		return "top"
	if down > -1.2 and down < 0.6 * float(ledge.root) and absf(x) < float(ledge.reach) * (1.0 + 0.4 * maxf(down, 0.0) / float(ledge.root)) and depth > 0.8:
		return "under"
	return ""
