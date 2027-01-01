extends SceneTree
## godot --headless --path . --fixed-fps 60 --script res://tests/vistas15/ground_wear.gd [-- ef]
## 지형 재질에 넘긴 지물의 위치와 방향, 그 발밑을 칠하는 4 m 칸을 실제 설치물과 대조한다.
const Wear = preload("res://art/shared/season/ground_wear.gd")
const Pavilion = preload("res://jeongja/pavilion.gd")
const Overlook = preload("res://jeongja/overlook.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[ground_wear] " + issue)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var keys := args[0] if not args.is_empty() else "abcdefghijklmno"
	var houses := Overlook.sites()
	for key: String in keys.split(""):
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		for _frame in 5:
			await process_frame
		var skin := current_scene.get_node(^"Pieces/ground/Skin")
		var hosts := _hosts(skin)
		var stones := 0
		for row: Dictionary in current_scene.data.props:
			stones += int(row.kind == "stone")
		var lamps := (4 if key in "abf" else 0) + (6 if key in "filo" else 0)
		var expected := [int(houses.has(key)), stones, lamps, 2, stones]
		var found := hosts.map(func(group: Array) -> int: return group.size())
		_check(found == expected, "%s 설치 수 %s, 기대 %s" % [key, found, expected])
		var field := skin.get_node(^"Dressing" if key == "d" else ^"SeasonStudy")
		var land: ShaderMaterial = field.shader_land if key == "d" else field.land
		var cliff: ShaderMaterial = field.shader_rock if key == "d" else field.cliff
		var chart := land.get_shader_parameter("wear_map") as Texture2D
		_check(chart != null and chart == cliff.get_shader_parameter("wear_map"), key + " 지면·암벽 흙빛 지도 누락 또는 불일치")
		if chart:
			# headless의 더미 렌더러는 update 이후에도 최초의 빈 픽셀을 반환한다.
			# 두 모드에서 업로드 원본을 검사하고 GL에서는 반환된 픽셀까지 대조한다.
			var atlas: RefCounted = current_scene.get_meta(Wear.KEY)
			_check(not atlas._pending and chart == atlas._map, key + " 흙빛 지도 갱신 누락")
			_check(land.shader.code.contains("ground_wear.gdshaderinc"), key + " 지형 붓 누락")
			_check(land.shader.code.contains("trail_at("), key + " 길과 발치 결합 누락")
			if key != "d":
				_check(land.shader.code.contains("hill_surface.gdshaderinc"), key + " 산길의 붓결 누락")
			_check(land.shader.code.contains("#define STILL_LAND") == (key in "mno"), key + " 한겨울 지면 분기 불일치")
			_compare(key, hosts, atlas._table, current_scene.data.bounds)
			if DisplayServer.get_name() != "headless":
				_check(chart.get_image().get_data() == atlas._table.get_data(), key + " 지형으로 전달한 값 불일치")
		print("[ground_wear] ", key, " counts=", found, " failures=", failures)
	quit(1 if failures else 0)


func _hosts(skin: Node) -> Array:
	var hosts := [[], [], [], [], []]
	for child in current_scene.get_children():
		if child.get_script() == Pavilion:
			hosts[Wear.Site.PAVILION].append(child)
	hosts[Wear.Site.SHRINE] = skin.get_node(^"Shrines").get_children()
	for row in current_scene.find_children("Seokdeung", "Node3D", true, false):
		hosts[Wear.Site.LAMP].append_array(row.get_children())
	for mark in skin.get_node(^"Waymarks").get_children():
		hosts[Wear.Site.GUARDIAN if mark.has_meta(&"shrine") else Wear.Site.POST].append(mark)
	return hosts


func _compare(key: String, hosts: Array, image: Image, bounds: Rect2) -> void:
	var span := Vector2i((bounds.size / Wear.CELL).ceil())
	if not image or image.get_format() != Image.FORMAT_RGBAF or image.get_width() < span.x or image.get_height() != span.y + 2:
		_check(false, key + " 흙빛 지도 형식")
		return
	var entries := {}
	for i in range(1, image.get_width()):
		var p := image.get_pixel(i, 0)
		if p.a > 0.0:
			_check(i == entries.size() + 1, key + " 지물 번호 누락")
			entries[i] = p
		else:
			_check(p == Color(0, 0, 0, 0) and image.get_pixel(i, 1) == Color(0, 0, 0, 0), key + " 미사용 열에 남은 지물")
	for site in hosts.size():
		for host: Node3D in hosts[site]:
			var tag := str(host.get_path())
			var pos := host.global_position
			var id := 0
			for i: int in entries:
				var p: Color = entries[i]
				if p.a == site + 1 and pos.distance_to(Vector3(p.r, p.g, p.b)) < .001:
					id = i
					break
			if id == 0:
				_check(false, tag + " 발치 위치 또는 종류 불일치")
				continue
			entries.erase(id)
			var inv := host.global_basis.inverse()
			var axes := Color(inv.x.x, inv.z.x, inv.x.z, inv.z.z)
			_check(axes.is_equal_approx(image.get_pixel(id, 1)), tag + " 방향 또는 배율 불일치")
			# 중심 외에 다른 칸으로 넘어갈 수 있는 계단과 네 모서리도 검사한다.
			var probes: Array[Vector2] = [Vector2.ZERO]
			if site == Wear.Site.PAVILION:
				probes.append(Vector2(0, 3.15))
				for side in [-2.05, 2.05]:
					probes.append(Vector2(side, -1.75))
					probes.append(Vector2(side, 1.75))
			elif site == Wear.Site.SHRINE:
				probes.append(Vector2(0, 1.4))
			for probe in probes:
				var at := host.to_global(Vector3(probe.x, 0, probe.y))
				var cell := Vector2i(((Vector2(at.x, at.z) - bounds.position) / Wear.CELL).floor()) + Vector2i(0, 2)
				var near := image.get_pixelv(cell)
				_check(float(id) in [near.r, near.g, near.b, near.a], "%s 발밑 칸 %s에 지물 번호 누락" % [tag, cell])
	_check(entries.is_empty(), "%s 중복 또는 남은 흙빛 %s" % [key, entries.keys()])
