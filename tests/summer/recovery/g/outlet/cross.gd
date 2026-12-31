extends SceneTree
## 실제 플레이어 몸(player.gd 그대로) 여럿을 한 목으로 달리고 뛰고 회피하게 해, 넘는 몸이 있는지 센다. 맵은 바꾸지 않는다.
## 몸은 회차 첫머리에만, 처음 자리나 앞 회차에서 실제로 딛고 섰던 자리에 놓는다. 넘은 회차는 입력 전부를 남긴다.
## 점프는 3~45틱마다 되풀이하므로 옆으로 뛰기, 이어 뛰기, 낀 뒤 다시 뛰기가 모두 들어간다. aimed 비율만큼은 aims의 한 점을 겨눈다.
## godot --headless --fixed-fps 60 --path . --script tests/summer/recovery/g/outlet/cross.gd -- tests/summer/recovery/g/outlet/cross.json <결과.json>
const Player := preload("res://src/player/player.gd")
var CELL := 0.4
var w: Node3D
var held := {}
var bots: Array = []
var seen := {}
var order: Array = []
var goals := []

func _initialize() -> void:
	_run.call_deferred()

func _tick(actions: Dictionary) -> void:
	for k in held:
		if not actions.has(k):
			Input.action_release(k)
	for k in actions:
		Input.action_press(k, actions[k])
	held = actions
	await process_frame

func _stick(way: float, run: bool) -> Dictionary:
	var x := sin(way)
	var z := -cos(way)
	var out := {}
	if run:
		out["run"] = 1.0
	if absf(x) > 0.001:
		out["move_right" if x > 0.0 else "move_left"] = absf(x)
	if absf(z) > 0.001:
		out["move_back" if z > 0.0 else "move_forward"] = absf(z)
	return out

func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / CELL), roundi(p.y / CELL), roundi(p.z / CELL))

func _arr(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]

## 바위 껍질은 안에서 밖으로 열려 있어, 겹친 자리에서 출발하면 몸이 바위를 지나간다. 그런 자리는 쓰지 않는다
func _open(spot: Vector3) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.37
	capsule.height = 1.84
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = capsule
	ask.collision_mask = w.player.collision_mask
	ask.transform.origin = spot + Vector3.UP * 0.92
	for hit in w.get_world_3d().direct_space_state.intersect_shape(ask, 8):
		if hit.collider.get_meta("kind", "") == "boulder" or hit.collider.collision_layer & Player.LAYER_BOUNDARY:
			return false
	# 바위 속 깊은 곳은 껍질에 닿지 않는다. 위로 쏜 빛이 바위의 안쪽 면을 먼저 만나면 속이다
	var up := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.9, spot + Vector3.UP * 30.0, 1)
	up.hit_back_faces = true
	var roof: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(up)
	return roof.is_empty() or roof.collider.get_meta("kind", "") != "boulder" or roof.normal.y < 0.0

func _chain(key) -> Array:
	var out := []
	while key != null:
		var row = seen[key]
		out.append([_arr(row[0]), row[1], row[2], row[3]])
		key = row[4]
	return out

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	CELL = float(job.get("cell", 0.4))
	var count := int(job.bots)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(job.seed)
	change_scene_to_file("res://maps/%s.tscn" % job.map)
	await process_frame
	while not current_scene:
		await process_frame
	w = current_scene
	if not w._open:
		await w.playable
	for n in count:
		var p := Player.new()
		w.add_child(p)
		p.set_meta("id", "bot%d" % n)
		p.setup(w)
		bots.append(p)
	var shut := 0
	for k in 4:
		await physics_frame
	for at in job.seeds:
		var spot := Vector3(at[0], at[2] if at.size() > 2 else 0.0, at[1])
		if at.size() < 3:
			spot.y = w.ground.height(spot.x, spot.z) + 0.05
		if not _open(spot):
			shut += 1
			continue
		if not seen.has(_key(spot)):
			seen[_key(spot)] = [spot, -1, -1, 0, null, 0]
			order.append(_key(spot))
	print("출발점 ", order.size(), " 바위나 이동 경계와 겹친 출발점 ", shut)
	var goal: Dictionary = job.goal
	var far := {"z_min": INF, "z_max": -INF, "y_max": -INF}
	var passed := 0
	var tries := 0
	var by_way := {}
	var t0 := Time.get_ticks_msec()
	var prog := FileAccess.open(args[1] + ".log", FileAccess.WRITE)
	for r in int(job.rounds):
		var picks := []
		for n in count:
			var best = null
			var score := INF
			for k in 5:
				var key = order[rng.randi() % order.size()]
				var row = seen[key]
				if row[0].z < job.pick[0] or row[0].z > job.pick[1]:
					continue
				var s: float = row[5] + rng.randf() * 3.0
				if s < score:
					score = s
					best = key
			if best == null:
				best = order[rng.randi() % order.size()]
			seen[best][5] += 1
			picks.append(best)
		await _tick({})
		for n in count:
			bots[n].place(Transform3D(Basis.IDENTITY, seen[picks[n]][0]))
		for k in 3:
			await _tick({})
		tries += count
		# 이 회차의 입력. 겨눌 때는 몸마다 방향이 달라야 하므로 겨눈 점을 향하는 yaw로 카메라를 돌려 같은 '앞으로'를 준다
		var aimed: bool = rng.randf() < float(job.aimed)
		var offset := 0.0
		for n in count:
			var yaw := 0.0
			if aimed:
				var a: Array = job.aims[rng.randi() % job.aims.size()]
				var d := Vector2(a[0], a[1]) - Vector2(bots[n].global_position.x, bots[n].global_position.z)
				yaw = atan2(-d.x, -d.y)
			bots[n].camera.yaw = yaw
			bots[n].rotation.y = yaw
		var way := 0.0 if aimed else rng.randf() * TAU
		var run := rng.randf() < 0.9
		var wait := rng.randi_range(0, 30)
		var pace := rng.randi_range(3, 45)
		var steer := rng.randf() < 0.5
		var turn := rng.randi_range(10, 45)
		var dodge_at := rng.randi_range(0, 60) if rng.randf() < 0.3 else -1
		var log := []
		var done := PackedByteArray()
		done.resize(count)
		for t in int(job.ticks):
			if steer and t >= turn:
				way = rng.randf_range(-0.9, 0.9) if aimed else rng.randf() * TAU
				turn = t + rng.randi_range(6, 40)
			var act := _stick(way, run)
			if t == dodge_at:
				act["dodge"] = 1.0
			elif t >= wait and (t - wait) % pace == 0:
				act["jump"] = 1.0
			log.append([snappedf(way, 0.0001), int(run), int(act.has("jump")), int(act.has("dodge"))])
			await _tick(act)
			for n in count:
				if done[n]:
					continue
				var b = bots[n]
				var p: Vector3 = b.global_position
				if p.z < job.stop[0] or p.z > job.stop[1] or p.y < 0.5:
					done[n] = 1
				far.z_min = minf(far.z_min, p.z)
				far.z_max = maxf(far.z_max, p.z)
				far.y_max = maxf(far.y_max, p.y)
				var on: bool = b.is_on_floor()
				var hit := true
				if goal.has("z<"): hit = hit and p.z < goal["z<"]
				if goal.has("z>"): hit = hit and p.z > goal["z>"]
				if goal.has("y<"): hit = hit and p.y < goal["y<"]
				if goal.has("y>"): hit = hit and p.y > goal["y>"]
				if goal.get("floor", false): hit = hit and on
				if hit:
					done[n] = 2
					passed += 1
					if goals.size() < 60:
						goals.append({"round": r, "bot": n, "tick": t, "at": _arr(p), "from": _arr(seen[picks[n]][0]), "yaw": b.camera.yaw, "log": log.duplicate(), "chain": _chain(picks[n])})
					continue
				if on:
					var key := _key(p)
					if not seen.has(key):
						seen[key] = [p, r, n, t, picks[n], 0]
						order.append(key)
		if r % 10 == 9 or r == int(job.rounds) - 1:
			prog.store_line("회차 %d 시도 %d 칸 %d z %.2f~%.2f 최고 %.2f 넘음 %d %d s" % [r + 1, tries, order.size(), far.z_min, far.z_max, far.y_max, passed, (Time.get_ticks_msec() - t0) / 1000])
			prog.flush()
			_save(args[1], job, tries, passed, far)
	print("FLOCK_DONE 시도 ", tries, " 넘음 ", passed)
	quit()

func _save(path: String, job: Dictionary, tries: int, passed: int, far: Dictionary) -> void:
	var cells := []
	for key in order:
		cells.append(_arr(seen[key][0]))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"job": job, "tries": tries, "passed": passed, "far": far, "goals": goals, "cells": cells}))
	f.close()
