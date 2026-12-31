extends SceneTree
## 후보마다 게임의 배치 규칙(Land.bars)에 실제 반지름과 키를 대 본다. 걸린 까닭을 적고, 비었으면 놓아도 되는 자리다.
## godot --headless --path <사본> --script bars.gd -- <맵> <후보.json> <결과.json>
## 후보는 {"tree": [[x, z, 반지름, 키]...], "low": [...]}이다.
const Land = preload("res://src/geo/land.gd")


func _initialize():
	_run.call_deferred()


func _run():
	var arg := OS.get_cmdline_user_args()
	if arg.size() != 3 or change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(2)
		return
	await scene_changed
	if not current_scene.snapshot().playable:
		await current_scene.playable
	for tick in 4:
		await physics_frame
	var land = Land.of(current_scene)
	var jobs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(arg[1]))
	var out := {}
	for what: String in jobs:
		var rows := []
		for job: Array in jobs[what]:
			rows.append(",".join(land.bars(job[0], job[1], what, Vector2(job[2], job[3]))))
		out[what] = rows
	var file := FileAccess.open(arg[2], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("BARS ", arg[0], " ", jobs.keys())
	quit()
