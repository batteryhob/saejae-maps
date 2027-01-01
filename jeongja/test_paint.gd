extends SceneTree
## godot --headless --path . --script res://jeongja/test_paint.gd
## 모든 건축·길목 GLB를 실제 임포트한 뒤 각 표면의 안료와 결이 원본대로 들어갔는지 검사한다.
const Paint = preload("res://jeongja/paint.gd")
const FOLDERS := ["jeongja", "gwan", "hongye", "seokdeung", "seonghwang", "grotto", "waymark"]


func _initialize() -> void:
	var models := PackedStringArray()
	var surfaces := 0
	for folder: String in FOLDERS:
		var files := DirAccess.get_files_at("res://" + folder)
		var count := models.size()
		for file in files:
			if file.get_extension() != "glb":
				continue
			var path := "res://%s/%s" % [folder, file]
			var scene := load(path) as PackedScene
			var total := _check(scene) if scene else 0
			if total <= 0:
				_fail(path)
				return
			models.append(path.trim_prefix("res://"))
			surfaces += total
		if count == models.size():
			_fail("GLB 누락 " + folder)
			return
	var broken := StandardMaterial3D.new()
	broken.resource_name = "Giwa"
	if Paint.pigment(broken) >= 0:
		_fail("색소 텍스처 없음")
		return
	broken.albedo_texture = Paint.BRISTLE
	broken.resource_name = "Unknown"
	if Paint.pigment(broken) >= 0 or Paint.pigment(null) >= 0 or Paint.pigment(ShaderMaterial.new()) >= 0:
		_fail("무효 재질이 정상 안료로 바뀜")
		return
	models.sort()
	print("[paint] PASS GLB=%d surfaces=%d paths=%s" % [models.size(), surfaces, "\n".join(models).sha256_text()])
	quit(0)


func _check(scene: PackedScene) -> int:
	var house := scene.instantiate() as Node3D
	var total := 0
	Paint.paint(house)
	for part: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		for index in part.mesh.get_surface_count():
			var base := part.mesh.surface_get_material(index) as BaseMaterial3D
			var coat := part.get_surface_override_material(index) as ShaderMaterial
			if not base or not base.albedo_texture or not part.visible or not coat or coat.shader != Paint.LOOK \
					or coat.get_shader_parameter("grain") != base.albedo_texture \
					or coat.get_shader_parameter("pigment") != Paint.PALETTE.find(base.resource_name):
				push_error("%s/%s 표면 %d" % [scene.resource_path, part.name, index])
				house.free()
				return 0
			# 헤드리스 렌더러가 해제한 셰이더를 다시 읽지 않게 표면부터 떼어 둔다.
			part.set_surface_override_material(index, null)
			total += 1
	house.free()
	return total


func _fail(reason: String) -> void:
	push_error("[paint] " + reason)
	quit(1)
