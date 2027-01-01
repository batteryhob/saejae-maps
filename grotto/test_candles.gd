extends SceneTree
## godot --headless --path . --script res://grotto/test_candles.gd
## 실제 부재와 촛농의 바깥 둘레를 대조한다. 공통 장면을 바꿀 때는 맵을 굽지 않고도 틈을 찾을 수 있다.

const Sign = preload("res://gwan/signboard.gd")
const Candles = preload("res://grotto/candles.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Wish = preload("res://seonghwang/stone.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cave := preload("res://grotto/cave.tscn").instantiate() as Node3D
	root.add_child(cave)
	_check(cave, cave.get_node(^"Candles/Shelf"), 3)
	var house := preload("res://seonghwang/shrine.glb").instantiate() as Node3D
	root.add_child(house)
	Pigments.paint(house)
	Candles.shrine(house, null, Wish.SHELF)
	_check(house, house.get_node(^"Timber"), 2)
	# 불이 꺼진 상태에서 소원돌이 돌아와도 그 돌에 같은 반사광이 연결되어야 한다.
	var lights := house.get_node(^"Candles") as Candles
	lights.set_lit(false)
	var stone := lights.reflection()
	if stone.get_shader_parameter("count") != 0:
		_fail(house.name, "소등한 사당에서 소원돌이 빛남")
	lights.set_lit(true)
	if lights.reflection() != stone or stone.get_shader_parameter("count") != 2:
		_fail(house.name, "점등 후 소원돌의 두 반사광 복구 실패")
	var lamp := preload("res://seokdeung/lantern.glb").instantiate() as Node3D
	root.add_child(lamp)
	Pigments.paint(lamp)
	Candles.lantern(lamp, null)
	_check(lamp, lamp.get_node(^"Stone"), 1)
	for scene: PackedScene in [preload("res://gwan/gwan.glb"), preload("res://gwan/summit.glb")]:
		var tower := scene.instantiate() as Node3D
		root.add_child(tower)
		var board := Sign.mount(tower, "o" if scene.resource_path.ends_with("summit.glb") else "f")
		Pigments.paint(tower)
		Candles.maru(tower, board)
		_check(tower, tower.get_node(^"Maru"), 3)
		if board.has_node(^"Candles") or not tower.get_node(^"Candles").basis.y.is_equal_approx(Vector3.UP):
			_fail(tower.name, "초는 현판과 떨어져 마루에 수직으로 세운다")
	print("[candles] failures=", failures)
	quit(1 if failures else 0)


func _check(host: Node3D, base: MeshInstance3D, count: int) -> void:
	var surface := TriangleMesh.new()
	var candles := host.get_node(^"Candles") as Node3D
	surface.create_from_faces((candles.transform.affine_inverse() * base.transform) * base.mesh.get_faces())
	var wax := host.get_node(^"Candles/Wax") as MeshInstance3D
	var vertices: PackedVector3Array = wax.transform * wax.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var fires := host.get_node(^"Candles").find_children("Flame*", "MeshInstance3D", false, false)
	if fires.size() != count:
		_fail(host.name, "초 개수 불일치")
	for fire: MeshInstance3D in fires:
		var tag := str(host.name, "/", fire.name)
		var contacts := 0
		var nearest := INF
		var gap := -INF
		for v in vertices:
			nearest = minf(nearest, fire.position.distance_to(v))
			# 바깥으로 퍼진 촛농 테두리만 본다. 초마다 심지 아래의 가장 넓은 고리다.
			if absf(Vector2(v.x - fire.position.x, v.z - fire.position.z).length() - .047) > .0001:
				continue
			var hit := surface.intersect_ray(v + Vector3.UP * 0.05, Vector3.DOWN)
			if not hit.is_empty():
				var delta: float = v.y - hit.position.y
				gap = maxf(gap, delta)
				if delta <= 0.001 and delta >= -0.005:
					contacts += 1
		if contacts != 12 or nearest > .001:
			_fail(tag, "접지 %d/12, 최대 틈 %.2f mm, 심지와 불꽃 간격 %.2f mm" % [contacts, gap * 1000., nearest * 1000.])
		# 10.3cm의 불꽃이 흔들릴 때도 돌지붕과 닿지 않아야 한다.
		if count == 1 and not surface.intersect_segment(fire.position, fire.position + Vector3.UP * .12).is_empty():
			_fail(tag, "석등 윗돌과 불꽃 겹침")
		print("[candles] %s contact=%d/12 gap_mm=%.2f" % [tag, contacts, gap * 1000.])


func _fail(tag: String, reason: String) -> void:
	failures += 1
	push_error(tag + " " + reason)
