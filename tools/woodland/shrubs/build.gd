extends SceneTree
## 관목의 그물을 길러 art/shared/shrubs/mesh/에 적고 크기를 measure.json에 남긴다.
## godot --headless --path . --script tools/woodland/shrubs/build.gd [-- <종>[,<종>]]
const Forms := preload("res://tools/woodland/shrubs/forms.gd")
const HOME := "res://art/shared/shrubs/"


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	var chosen: Array = only[0].split(",") if not only.is_empty() else Forms.KINDS.keys()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HOME + "mesh"))
	var book := {}
	if FileAccess.file_exists(HOME + "measure.json"):
		book = JSON.parse_string(FileAccess.get_file_as_string(HOME + "measure.json"))
	for kind: String in chosen:
		for dress: String in (["leaf"] if kind == "tan" else ["leaf", "snow"]):
			for variant in Forms.VARIANTS:
				var form := Forms.new(kind, variant, dress)
				var row := {"tris": [], "leaves": 0, "stems": 0}
				for s in form.shoots:
					row.stems += 1 if s.level == 0 else 0
				for m in form.marks:
					row.leaves += 1 if m.part == Forms.LEAF and m.shape != "mass" else 0
				for tier in 3:
					var mesh: ArrayMesh = form.mesh(tier)
					mesh.surface_set_name(0, "shrub")
					row.tris.append(mesh.surface_get_array_index_len(0) / 3)
					var path := HOME + "mesh/%s_%s_%d_%d.res" % [kind, dress, tier, variant]
					var error := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
					if error != OK:
						push_error("%s %s" % [path, error_string(error)])
						quit(1)
						return
					if tier == 0:
						row.merge(_size(mesh))
				book["%s_%s_%d" % [kind, dress, variant]] = row
				print("%-10s %-5s %d  키 %.2f  폭 %.2f  밑동 %.2f  줄기 %d  잎 %d  삼각형 %s" % [kind, dress, variant, row.tall, row.wide, row.foot, row.stems, row.leaves, row.tris])
	var out := FileAccess.open(HOME + "measure.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(book, " ", true) + "\n")
	quit()


## 키, 뿌리에서 가장 먼 끝까지의 거리, 무릎 아래(0.3 m)에서 줄기와 잎이 차지하는 반지름
func _size(mesh: ArrayMesh) -> Dictionary:
	var tall := 0.0
	var far := []
	var foot := 0.0
	var data := mesh.surface_get_arrays(0)
	var at: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var hue: PackedColorArray = data[Mesh.ARRAY_COLOR]
	for i in at.size():
		if roundi(hue[i].a * 8.0) == Forms.SNOW:
			continue
		tall = maxf(tall, at[i].y)
		var reach := Vector2(at[i].x, at[i].z).length()
		far.append(reach)
		if at[i].y < 0.3:
			foot = maxf(foot, reach)
	far.sort()
	# 튀어나온 잔가지 몇 올은 폭으로 치지 않는다
	return {"tall": snappedf(tall, 0.01), "wide": snappedf(far[int(far.size() * 0.97)], 0.01), "foot": snappedf(foot, 0.01)}
