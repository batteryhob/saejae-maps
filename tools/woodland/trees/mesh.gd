extends SceneTree
## 나무 그물을 프로젝트의 .res와 도구가 읽는 .bin 사이에서 옮긴다.
## godot --headless --path <프로젝트의 사본> --script <이 파일> -- pack <폴더>            폴더의 .bin을 모두 .res로 굽는다
## godot --headless --path <프로젝트> --script <이 파일> -- dump <새 폴더> [이름 …]        .res를 .bin으로 뽑는다. 이름은 pine 또는 pine_3
## .bin은 겉면의 수 다음에 겉면마다 [이름 길이, 점 수, 차례 수, 이름, 점(자리 3·법선 3·UV 2·색 4), 차례]가 이어진다.
## 겉면의 이름은 재질 파일의 이름이다. 자작은 art/d/birch, 나머지는 art/shared/plants에 있다.
const KINDS := ["pine", "oak", "cherry", "maple", "gold", "zelkova", "hornbeam", "willow", "birch"]


func _initialize() -> void:
	quit(1) # 끝까지 마쳐야 0으로 바뀐다
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["pack", "dump"]:
		push_error("pack <폴더> 또는 dump <폴더> [이름 …]")
		return
	var count := _pack(args[1]) if args[0] == "pack" else _dump(args[1], args.slice(2))
	print("%s %d" % [args[0].to_upper(), count])
	if count > 0:
		quit(0)


static func _home(kind: String) -> String:
	return "res://art/%s/" % ("d/birch" if kind == "birch" else "shared/plants")


func _pack(folder: String) -> int:
	var made := {}
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".bin"):
			var home := _home(file.get_slice("_", 0))
			var mesh := _read(folder.path_join(file), home)
			if not mesh:
				push_error("읽지 못했다 " + file)
				return 0
			made[home + file.get_basename() + ".res"] = mesh
	for path: String in made: # 모두 읽은 다음에 적는다
		if ResourceSaver.save(made[path], path, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("저장하지 못했다 " + path)
			return 0
	return made.size()


func _read(path: String, home: String) -> ArrayMesh:
	var f := FileAccess.open(path, FileAccess.READ)
	var mesh := ArrayMesh.new()
	for surface in f.get_32():
		var length := f.get_32()
		var n := f.get_32()
		var total := f.get_32()
		var title := f.get_buffer(length).get_string_from_ascii()
		var data := f.get_buffer(n * 48).to_float32_array()
		var at := PackedVector3Array()
		var normal := PackedVector3Array()
		var uv := PackedVector2Array()
		var color := PackedColorArray()
		for j in range(0, data.size(), 12):
			at.append(Vector3(data[j], data[j + 1], data[j + 2]))
			normal.append(Vector3(data[j + 3], data[j + 4], data[j + 5]))
			uv.append(Vector2(data[j + 6], data[j + 7]))
			color.append(Color(data[j + 8], data[j + 9], data[j + 10], data[j + 11]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = at
		arrays[Mesh.ARRAY_NORMAL] = normal
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_COLOR] = color
		arrays[Mesh.ARRAY_INDEX] = f.get_buffer(total * 4).to_int32_array()
		var paint: Material = load(home + title + ".tres") if ResourceLoader.exists(home + title + ".tres") else null
		if n == 0 or at.size() != n or not paint:
			return null
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(surface, title)
		mesh.surface_set_material(surface, paint)
	return mesh


func _dump(folder: String, asked: PackedStringArray) -> int:
	DirAccess.make_dir_recursive_absolute(folder)
	var count := 0
	for kind: String in KINDS:
		var form := 0
		while ResourceLoader.exists(_home(kind) + "%s_0_%d.res" % [kind, form]):
			if asked.is_empty() or kind in asked or "%s_%d" % [kind, form] in asked:
				for lod in 3:
					var file := "%s_%d_%d" % [kind, lod, form]
					var mesh := load(_home(kind) + file + ".res") as ArrayMesh
					if mesh == null:
						push_error("%s.res를 읽지 못했다. 가져오기를 마친 프로젝트인지 본다" % file)
						return 0
					_write(folder.path_join(file + ".bin"), mesh)
					count += 1
			form += 1
	return count


func _write(path: String, mesh: ArrayMesh) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_32(mesh.get_surface_count())
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normal: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var color: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var title := mesh.surface_get_name(surface).to_ascii_buffer()
		f.store_32(title.size())
		f.store_32(at.size())
		f.store_32(order.size())
		f.store_buffer(title)
		var data := PackedFloat32Array()
		for i in at.size():
			data.append_array([at[i].x, at[i].y, at[i].z, normal[i].x, normal[i].y, normal[i].z, uv[i].x, uv[i].y,
				color[i].r, color[i].g, color[i].b, color[i].a])
		f.store_buffer(data.to_byte_array())
		f.store_buffer(order.to_byte_array())
	f.close()
