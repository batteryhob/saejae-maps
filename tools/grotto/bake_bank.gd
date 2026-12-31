extends SceneTree
## 새 지형에 맞춘 판정 원형 후보를 내보낸다. 현재 맵이나 그림이 자동으로 덮어써지지 않는다.

const Mountainside := preload("res://grotto/mountainside.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or not args[0].ends_with(".tres") or FileAccess.file_exists(args[0]):
		push_error("Give one new absolute .tres path after --")
		quit(2)
		return
	var error := ResourceSaver.save(_bank(), args[0])
	print("[bank] ", args[0], " ", error_string(error))
	quit(0 if error == OK else 1)


## 바위마다 가로, 세로, 높이를 1로 맞추고 밑면 가운데를 원점에 둔다. 판정에 쓰는 점과 삼각형만 남긴다.
func _bank() -> ArrayMesh:
	var out := ArrayMesh.new()
	for stone in Mountainside.STONES:
		var box := stone.get_aabb()
		var from := stone.surface_get_arrays(0)
		var rows := []
		rows.resize(Mesh.ARRAY_MAX)
		var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i] = (points[i] - box.position) / box.size - Vector3(0.5, 0.0, 0.5)
		rows[Mesh.ARRAY_VERTEX] = points
		rows[Mesh.ARRAY_INDEX] = from[Mesh.ARRAY_INDEX]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rows)
		out.surface_set_name(out.get_surface_count() - 1, stone.resource_path.get_file().get_basename())
	return out
