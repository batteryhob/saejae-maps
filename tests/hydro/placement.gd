extends SceneTree
## 한 맵을 실제로 열고 배치 허용 비트와 금지 사유, 다리·수로 단면, 게임 상태를 확인한다.
const Land := preload("res://src/geo/land.gd")
const Ground := preload("res://src/geo/ground.gd")
const STEP := 8.0
const OBJECTS := {"tree": Land.TREE, "rock": Land.ROCK, "low": Land.LOW}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var id := args[0]
	change_scene_to_file("res://maps/" + id + ".tscn")
	await scene_changed
	var world: Node3D = current_scene
	if not world._open:
		await world.playable
	var snapshot := var_to_str(world.snapshot())
	var land := Land.of(world)
	var bounds: Rect2 = world.data.bounds
	var rect := Rect2(bounds.position, (bounds.size / STEP).floor() * STEP)
	var cells: PackedInt32Array = land.raster(rect, STEP)
	var allowed := {"tree": 0, "rock": 0, "low": 0}
	var conflict := 0
	for bits: int in cells:
		for kind: String in OBJECTS:
			if bits & OBJECTS[kind]:
				allowed[kind] += 1
				if bits & (Land.KEEP | Land.WATER | Land.PATH):
					conflict += 1
	var sites := {}
	var mismatches := 0
	for beat: Dictionary in world.data.beats:
		var pos: Vector3 = beat.pos
		var bits: int = land.raster(Rect2(pos.x - 0.5, pos.z - 0.5, 1, 1), 1.0)[0]
		for kind: String in OBJECTS:
			if bool(bits & OBJECTS[kind]) != land.bars(pos.x, pos.z, kind).is_empty():
				mismatches += 1
	var leaks := 0
	for row: Dictionary in world.data.links:
		var a := Vector2(row.from.x, row.from.z)
		var b := Vector2(row.to.x, row.to.z)
		var side := (b - a).orthogonal().normalized()
		var count := ceili(a.distance_to(b) / 0.25)
		sites[row.id] = 0
		for i: int in count + 1:
			var p := a.lerp(b, float(i) / count)
			for offset: float in [0.0, -0.49 * row.w, 0.49 * row.w]:
				var q := p + side * offset
				sites[row.id] += 1
				if not _reserved(land, q, "deck", "path"):
					leaks += 1
			for way: float in [-1.0, 1.0]:
				var crown: Vector2 = p + side * way * (row.w * 0.5 + 2.9)
				if not "path" in land.bars(crown.x, crown.y, "tree"):
					leaks += 1
	if land.water.rivers().is_empty():
		for row: Dictionary in world.data.floors:
			if row.kind != "stream":
				continue
			sites[row.id] = 0
			for v: PackedFloat32Array in Ground.trace(row.pts, 0.25):
				sites[row.id] += 1
				if not _reserved(land, Vector2(v[0], v[2]), "channel", "water"):
					leaks += 1
	var same := snapshot == var_to_str(world.snapshot())
	var result := {"id": id, "land_sha256": FileAccess.get_sha256("res://src/geo/land.gd"), "map_sha256": FileAccess.get_sha256("res://maps/" + id + "_data.gd"),
		"step_m": STEP, "cells": cells.size(), "allowed": allowed, "conflicts": conflict, "protected_samples": sites, "leaks": leaks,
		"observations": world.data.beats.size(), "mismatches": mismatches, "same": same}
	print(JSON.stringify(result))
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	out.store_string(JSON.stringify(result, "  ") + "\n")
	out.close()
	quit(0 if same and not (conflict or leaks or mismatches) else 1)


func _reserved(land: RefCounted, p: Vector2, field: String, reason: String) -> bool:
	var spot: Dictionary = land.at(p.x, p.y)
	if spot[field].is_empty() or not (spot.area & Land.KEEP):
		return false
	for kind: String in OBJECTS:
		if not reason in land.bars(p.x, p.y, kind):
			return false
	return true
