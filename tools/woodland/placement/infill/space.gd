extends "res://tools/woodland/j_o/sight.gd"
## A–I에서 비워 둘 공간을 선분으로 내보낸다. 시선, 앞길, 길 위의 몸, 전투터, 차는 줄, 물건 곁, 오르는 벽이다.
## j_o/sight.cpp가 실제 나무의 면으로 이 선분을 넘는지 잰다. -- <맵> <선분 파일>


func _run():
	var arg := OS.get_cmdline_user_args()
	if arg.size() != 2 or change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(2)
		return
	await scene_changed
	stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	await physics_frame
	land = Land.of(stage)
	land._look()
	for line: Array in land._lines:
		_ray(line[0], line[1], line[2], 0.)
	_roads()
	_yards()
	_walls()
	var out := FileAccess.open(arg[1], FileAccess.WRITE)
	if not out:
		quit(3)
		return
	var fixed := PackedFloat32Array()
	for row in stage.data.solids:
		if row.kind == "pine":
			for at in row.at:
				fixed.append_array([at[0], at[2]])
	out.store_32(fixed.size() / 2)
	out.store_buffer(fixed.to_byte_array())
	out.store_32(bundles.size())
	for key: String in bundles:
		out.store_pascal_string(key)
		out.store_32(bundles[key].size() / 7)
		out.store_buffer(bundles[key].to_byte_array())
	out.close()
	print("SPACE ", arg[0], " ", bundles.keys())
	quit()
