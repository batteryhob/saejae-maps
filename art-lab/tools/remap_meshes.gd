extends SceneTree
## Convert the archived ArrayMesh dependencies with Godot inside a disposable copy.

func _initialize() -> void:
	var count := 0
	var paths := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.READ)
	while paths.get_position() < paths.get_length():
		var pair := paths.get_line().split("\t")
		var src := "res://" + pair[0]
		var dest := "res://" + pair[1]
		var moved := false
		for reference in ResourceLoader.get_dependencies(src):
			if reference.contains("res://plants/"):
				moved = true
		if not moved:
			continue
		var mesh := load(src) as ArrayMesh
		if not mesh:
			fail(src)
			return
		for index in mesh.get_surface_count():
			var material := mesh.surface_get_material(index)
			if not material or not material.resource_path.begins_with("res://plants/"):
				continue
			var new_path := material.resource_path.replace("res://plants/", "res://art/shared/plants/")
			var new_material := load(new_path) as Material
			if not new_material:
				fail(new_path)
				return
			mesh.surface_set_material(index, new_material)
		if ResourceSaver.save(mesh, dest, ResourceSaver.FLAG_COMPRESS) != OK:
			fail(dest)
			return
		for dependency in ResourceLoader.get_dependencies(dest):
			if dependency.contains("res://plants/"):
				fail(dest)
				return
		count += 1
	print("REBOUND ", count)
	quit()

func fail(path: String) -> void:
	push_error("Cannot redirect mesh dependency " + path)
	quit(1)
