extends SceneTree
## 바위 둘레에서 실제로 딛고 선 자리마다 실제 몸을 놓고, 상류의 한 점을 보고 돌아올 수 있는지 본다.
## godot --headless --fixed-fps 60 --path . --script tests/summer/recovery/g/outlet/return.gd -- tests/summer/recovery/g/outlet/return.json <결과.json>
## job: map, cells [[x,y,z]], home [x,z], pass_z, bots, ticks, seed. 방법을 차례로 바꾸며 못 돌아온 자리만 다시 한다.
const Player := preload("res://src/player/player.gd")
var held := {}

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

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(job.seed)
	change_scene_to_file("res://maps/%s.tscn" % job.map)
	await process_frame
	while not current_scene:
		await process_frame
	var w = current_scene
	if not w._open:
		await w.playable
	var bots := []
	for n in int(job.bots):
		var p := Player.new()
		w.add_child(p)
		p.set_meta("id", "bot%d" % n)
		p.setup(w)
		bots.append(p)
	var left := range(job.cells.size())
	var how := {}
	for method: String in ["걷기", "달리기", "달리며 뛰기", "아무렇게나 1", "아무렇게나 2", "아무렇게나 3"]:
		var still := []
		for start in range(0, left.size(), bots.size()):
			var group: Array = left.slice(start, start + bots.size())
			await _tick({})
			for n in group.size():
				var c: Array = job.cells[group[n]]
				bots[n].place(Transform3D(Basis.IDENTITY, Vector3(c[0], c[1] + 0.02, c[2])))
				var yaw := atan2(-(float(job.home[0]) - c[0]), -(float(job.home[1]) - c[2]))
				bots[n].camera.yaw = yaw
				bots[n].rotation.y = yaw
			for k in 3:
				await _tick({})
			var back := {}
			var way := 0.0
			for t in int(job.ticks):
				var act := {}
				if method.begins_with("아무"):
					if t % 25 == 0:
						way = rng.randf_range(-1.6, 1.6)
					act = {"run": 1.0, "move_forward": maxf(0.0, cos(way))}
					act["move_right" if way > 0 else "move_left"] = absf(sin(way))
				else:
					act = {"move_forward": 1.0}
					if method != "걷기":
						act["run"] = 1.0
				if method != "걷기" and method != "달리기" and t % 20 == 5:
					act["jump"] = 1.0
				await _tick(act)
				for n in group.size():
					if bots[n].global_position.z < float(job.pass_z) and bots[n].is_on_floor():
						back[n] = true
				if back.size() == group.size():
					break
			for n in group.size():
				if back.has(n):
					how[method] = int(how.get(method, 0)) + 1
				else:
					still.append(group[n])
		left = still
		print("RETURN ", method, " 뒤 못 돌아온 자리 ", left.size())
		if left.is_empty():
			break
	var rest := []
	for n in left:
		rest.append(job.cells[n])
	FileAccess.open(args[1], FileAccess.WRITE).store_string(JSON.stringify({"cells": job.cells.size(), "how": how, "stuck": rest}))
	print("RETURN_DONE 자리 ", job.cells.size(), " 못 돌아옴 ", rest.size())
	quit()
