extends SceneTree
## build.py가 지은 이진 그물을 재질이 물린 .res로 굽는다. 인자는 그물이 든 폴더와, 일부만 구울 때의 수형 이름(pine_3 …)이다.
## 그물 이름과 놓는 곳은 기존 나무와 같다. 자작은 art/d/birch, 나머지는 art/shared/plants다.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source: String = args[0]
	var only := args.slice(1)
	var count := 0
	for file in DirAccess.get_files_at(source):
		if not file.ends_with(".bin"):
			continue
		var part := file.get_basename().split("_")
		if only.size() and part[0] + "_" + part[2] not in only:
			continue
		var home := "res://art/d/birch/" if part[0] == "birch" else "res://art/shared/plants/"
		var mesh := read(source.path_join(file), home)
		if not mesh or ResourceSaver.save(mesh, home + file.get_basename() + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("굽지 못했다 " + file)
			quit(1)
			return
		count += 1
	print("PACKED ", count)
	quit(0 if count else 1)


## 겉면마다 [이름 길이, 점 수, 차례 수, 이름, 점(자리 3·법선 3·UV 2·색 4), 차례]가 이어진다. 이름은 재질 파일의 이름이다.
func read(path: String, home: String) -> ArrayMesh:
	var f := FileAccess.open(path, FileAccess.READ)
	var mesh := ArrayMesh.new()
	for surface in f.get_32():
		var length := f.get_32()
		var n := f.get_32()
		var total := f.get_32()
		var key := f.get_buffer(length).get_string_from_ascii()
		var data := f.get_buffer(n * 48).to_float32_array()
		var at := PackedVector3Array()
		var normal := PackedVector3Array()
		var uv := PackedVector2Array()
		var color := PackedColorArray()
		for j in range(0, n * 12, 12):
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
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(surface, key)
		var paint: Material = load(home + key + ".tres")
		if not paint:
			return null
		mesh.surface_set_material(surface, paint)
	return mesh
