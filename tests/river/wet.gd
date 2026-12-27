extends "../spring/qa-eye/views.gd"
## 같은 자리, 같은 게임 카메라에 예상 수면과 마른 길을 덧그려 찍는다. 검수용 그림이고 게임에는 없다.
## 띠의 자리는 wet.py가 높이 격자에서 잰 것을 WATER로 받는다. 물가는 지면이 띠를 가려서 생긴다.
var _laid := false


func _observe(row: Dictionary) -> bool:
	if not _laid:
		_laid = true
		var sheets = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("WATER")))
		for sheet: Dictionary in sheets:
			_lay(sheet)
	return await super._observe(row)


func _lay(sheet: Dictionary) -> void:
	var points := PackedVector3Array()
	for v: Array in sheet["points"]:
		points.append(Vector3(v[0], v[1], v[2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_color = Color(sheet["color"][0], sheet["color"][1], sheet["color"][2], sheet["color"][3])
	mesh.surface_set_material(0, paint)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(node)
