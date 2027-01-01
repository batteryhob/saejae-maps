extends SceneTree
## shade.py가 부른다. 접지 음영과 수관 채색의 화소를 꺼내거나 다시 담는다. 인자는 일감을 적은 json이다.
## [["read", 그림.res, 날것], ["write", 날것, 그림.res, 자원 이름, 축소본을 둘지]]. 날것은 [너비, 높이, 형식] 뒤에 첫 단계의 화소가 이어진다.


func _initialize() -> void:
	quit(1) # 끝까지 가야 0으로 바뀐다
	for job: Array in JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])):
		if job[0] == "read":
			var image: Image = load(job[1]).duplicate()
			image.clear_mipmaps()
			var file := FileAccess.open(job[2], FileAccess.WRITE)
			for n: int in [image.get_width(), image.get_height(), image.get_format()]:
				file.store_32(n)
			file.store_buffer(image.get_data())
			file.close()
			continue
		var raw := FileAccess.open(job[1], FileAccess.READ)
		var size := Vector2i(raw.get_32(), raw.get_32())
		var format := raw.get_32() as Image.Format
		var image := Image.create_from_data(size.x, size.y, false, format, raw.get_buffer(raw.get_length() - 12))
		image.resource_scene_unique_id = job[3] # 저장할 때마다 이름이 달라지지 않게 한다
		if job[4] and image.generate_mipmaps() != OK or ResourceSaver.save(image, job[2], ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("담지 못했다 " + job[2])
			return
	print("SHADE")
	quit()
