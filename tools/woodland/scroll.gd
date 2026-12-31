extends SceneTree
## scroll.py가 부른다. read <맵> <폴더>는 지형 높이(2 m 칸)와 길을 적고, pack <raw> <너비> <높이> <결과>는 그린 먹을 엔진의 그림으로 묶는다.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "pack":
		var image := Image.create_from_data(int(args[2]), int(args[3]), false, Image.FORMAT_RGB8, FileAccess.get_file_as_bytes(args[1]))
		image.generate_mipmaps()
		print("SCROLL pack ", image.get_size(), " ", error_string(ResourceSaver.save(image, args[4], ResourceSaver.FLAG_COMPRESS)))
		quit()
		return
	change_scene_to_file("res://maps/%s.tscn" % args[1])
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	var layer = stage.piece("ground").get_node("Skin").get_node("SeasonStudy")
	while not layer.built:
		await process_frame
	var b: Rect2 = layer.bounds
	var size := Vector2i(b.size / 2.0)
	var land := PackedFloat32Array()
	for z in size.y:
		for x in size.x:
			var p := b.position + Vector2(x + 0.5, z + 0.5) * 2.0
			land.append(stage.ground.height(p.x, p.y))
	FileAccess.open(args[2].path_join("land.f32"), FileAccess.WRITE).store_buffer(land.to_byte_array())
	FileAccess.open(args[2].path_join("plan.json"), FileAccess.WRITE).store_string(JSON.stringify({"frame": [b.position.x, b.position.y, size.x, size.y], "floors": stage.data.floors}))
	print("SCROLL read ", args[1], " ", size)
	quit()
