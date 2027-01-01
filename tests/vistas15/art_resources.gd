extends SceneTree
## Inspect the imported source project, including models outside the current streaming radius.
var totals := {}
var issues := 0
var files := PackedStringArray()

func _initialize() -> void:
	_scan("res://art")
	files.sort()
	print("ART_RESOURCES ", JSON.stringify(totals), " paths=", "\n".join(files).sha256_text(), " failures=", issues)
	quit(1 if issues or totals.is_empty() else 0)


func _scan(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_scan(folder.path_join(child))
	for name in DirAccess.get_files_at(folder):
		var path := folder.path_join(name)
		var ext := name.get_extension()
		if ext in ["md", "uid", "import", "gitignore"]:
			continue
		files.append(path.trim_prefix("res://"))
		if ext == "json":
			var sheet := JSON.new()
			if sheet.parse(FileAccess.get_file_as_string(path)) != OK or not (sheet.data is Array or sheet.data is Dictionary):
				_fail(path, "invalid data table")
			totals.JSON = totals.get("JSON", 0) + 1
			continue
		var resource := load(path)
		if not resource:
			_fail(path, "resource did not load")
			continue
		var category := resource.get_class()
		totals[category] = totals.get(category, 0) + 1
		if resource is Mesh:
			if not resource.get_aabb().is_finite() or not resource.get_surface_count():
				_fail(path, "invalid bounds or empty mesh")
			for i in resource.get_surface_count():
				var vertices: PackedVector3Array = resource.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				if vertices.is_empty():
					_fail(path, "empty surface %d" % i)
		elif resource is ShaderMaterial:
			_parameters(path, resource)
		elif resource is Image and resource.is_empty():
			_fail(path, "empty image")
		elif resource is PackedScene and not resource.can_instantiate():
			_fail(path, "invalid scene")


func _parameters(path: String, mat: ShaderMaterial) -> void:
	if not mat.shader:
		_fail(path, "material has no shader")
		return
	if path.get_extension() != "tres":
		return
	# Godot can silently discard stale serialized parameters when it opens a material.
	var uniforms := {}
	for item in mat.shader.get_shader_uniform_list():
		uniforms[item.name] = true
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("shader_parameter/"):
			var parameter := line.get_slice("=", 0).strip_edges().trim_prefix("shader_parameter/")
			if not uniforms.has(parameter):
				_fail(path, "unknown shader parameter " + parameter)


func _fail(path: String, reason: String) -> void:
	issues += 1
	push_error("%s: %s" % [path, reason])
