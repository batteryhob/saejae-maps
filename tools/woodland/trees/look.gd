extends SceneTree
## 나무 그물을 빈 화면에서 제 물감으로 찍는다. 전후 프로젝트에서 같은 인자로 찍고 pairs.py로 나란히 붙인다.
## godot -w --resolution 640x640 --path <프로젝트> --rendering-method gl_compatibility --script <이 파일> -- spots <faults.csv> <결과 폴더> [몇 곳]
##     check.py가 적은 자리를 종류·수종·거리마다 굵은 가지부터 몇 곳(기본 1)씩, 잎을 벗기고 가까이서 찍는다.
## godot -w … --script <이 파일> -- whole <결과 폴더> [이름 …]
##     수형 전체를 잎을 달고, 또 벗기고 세 거리로 찍는다. 이름은 pine 또는 pine_3
const KINDS := ["pine", "oak", "cherry", "maple", "gold", "zelkova", "hornbeam", "willow", "birch"]

var camera := Camera3D.new()
var body := MeshInstance3D.new()
var clear := StandardMaterial3D.new()
var folder: String


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["spots", "whole"] or args[0] == "spots" and args.size() < 3:
		push_error("spots <faults.csv> <결과 폴더> [몇 곳] 또는 whole <결과 폴더> [이름 …]")
		quit(2)
		return
	folder = args[2] if args[0] == "spots" else args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	for layer in root.find_children("*", "CanvasLayer", true, false): # 불러오는 동안의 가림막
		layer.visible = false
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("e4e6df")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color.WHITE
	camera.environment = air
	camera.near = 0.05
	var sun := DirectionalLight3D.new()
	for node: Node in [camera, sun, body]:
		root.add_child(node)
	sun.look_at(Vector3(-0.6, -0.65, -0.4))
	camera.make_current()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	clear.albedo_color = Color(1, 1, 1, 0)
	await process_frame
	var count := 0
	if args[0] == "spots":
		count = await _spots(args[1], int(args[3]) if args.size() > 3 else 1)
	else:
		count = await _whole(args.slice(2))
	print("LOOK ", count)
	quit(0 if count else 2)


static func _path(model: String) -> String:
	return "res://art/%s/%s.res" % ["d/birch" if model.begins_with("birch") else "shared/plants", model]


func _spots(table: String, most: int) -> int:
	var file := FileAccess.open(table, FileAccess.READ)
	var head := file.get_csv_line()
	var groups := {}
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() == head.size():
			var spot := {}
			for i in head.size():
				spot[head[i]] = row[i]
			var model: String = spot.model
			groups.get_or_add("%s_%s_%s" % [spot.what, model.get_slice("_", 0), model.get_slice("_", 1)], []).append(spot)
	var count := 0
	for key: String in groups:
		groups[key].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.radius) * float(a.value) > float(b.radius) * float(b.value))
		for n in mini(most, groups[key].size()):
			var spot: Dictionary = groups[key][n]
			var at := Vector3(float(spot.x), float(spot.y), float(spot.z))
			var out := Vector3(at.x, 0, at.z).normalized() if Vector2(at.x, at.z).length() > 0.3 else Vector3.RIGHT
			await _wear(spot.model, true)
			_shoot("%s_%d" % [key, n], at, (out.cross(Vector3.UP) + 0.5 * out + 0.15 * Vector3.UP), maxf(0.5, 14.0 * float(spot.radius)))
			count += 1
	return count


func _whole(asked: PackedStringArray) -> int:
	var count := 0
	for kind: String in KINDS:
		var form := 0
		while ResourceLoader.exists(_path("%s_0_%d" % [kind, form])):
			if asked.is_empty() or kind in asked or "%s_%d" % [kind, form] in asked:
				var box: AABB = load(_path("%s_0_%d" % [kind, form])).get_aabb()
				for lod in 3:
					var model := "%s_%d_%d" % [kind, lod, form]
					for bare: bool in [false, true]:
						await _wear(model, bare)
						_shoot("%s_%d_%d%s" % [kind, form, lod, "_bare" if bare else ""], box.get_center(), Vector3(1, 0.1, 0.45), 1.04 * box.get_longest_axis_size())
						count += 1
			form += 1
	return count


func _wear(model: String, bare: bool) -> void:
	var mesh: Mesh = load(_path(model))
	if body.mesh != mesh:
		body.mesh = mesh
		await process_frame
	body.set_surface_override_material(1, clear if bare else null)


func _shoot(title: String, at: Vector3, from: Vector3, size: float) -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size
	camera.position = at + 25.0 * from.normalized()
	camera.look_at(at)
	camera.force_update_transform()
	RenderingServer.camera_set_transform(camera.get_camera_rid(), camera.global_transform)
	RenderingServer.force_draw(false, 0.0)
	root.get_texture().get_image().save_webp(folder.path_join(title + ".webp"), true, 0.92)
