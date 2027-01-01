extends SceneTree
## godot --headless --path . --fixed-fps 60 --script res://tests/waymarks/check.gd -- abcdefghijklmno
const Forks = preload("res://waymark/forks.gd")
const Schema = preload("res://src/schema.gd")
const Water = preload("res://src/geo/water.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, issue: String) -> void:
	if not ok:
		failures += 1
		push_error("[waymarks] " + issue)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var keys := args[0] if not args.is_empty() else "abcdefghijklmno"
	var ends := {}
	for chapter: Dictionary in Schema.STAGES:
		var remaining := INF
		for k in chapter.maps:
			ends[k] = chapter.maps.back()
			for row: Dictionary in Forks.SITES.data[k]:
				if row.has("m"):
					var ri := snappedf(row.m / Forks.RI, 0.1)
					_check(ri > 0.0 and ri < remaining, row.id + " 남은 거리")
					remaining = ri
	for k: String in keys.split(""):
		if change_scene_to_file("res://maps/%s.tscn" % k) != OK:
			quit(2)
			return
		await scene_changed
		if not current_scene.snapshot().playable:
			await Signal(current_scene, &"playable")
		for _frame in 5:
			await process_frame
		var holder := current_scene.get_node_or_null(^"Pieces/ground/Skin/Waymarks")
		if holder == null:
			_check(false, k + " 길목 누락")
			continue
		var sites: Array = Forks.SITES.data[k]
		_check(holder.get_child_count() == sites.size(), k + " 설치 수")
		var homes := {}
		for prop: Dictionary in current_scene.data.props:
			if prop.kind == "stone":
				var home: Vector3 = current_scene.where(prop)
				homes[prop.id] = Vector3(home.x, 0.0, home.z)
		var guides := 0
		var labels := []
		var water := Water.of(current_scene)
		var positions := []
		for row: Dictionary in sites:
			var mark := holder.get_node_or_null(NodePath(row.id)) as Node3D
			if not mark:
				_check(false, row.id + " 미설치")
				continue
			var foot := Vector3(mark.global_position.x, 0.0, mark.global_position.z)
			var approach := _point(row.approach)
			var pivot := _point(row.at)
			var toward := _point(row.toward)
			var forward := approach.direction_to(pivot)
			var right := forward.cross(Vector3.UP)
			var face := -mark.global_basis.z
			var guardian := row.has("stone")
			_artwork(mark, guardian)
			var arrow: Vector3 = mark.get_child(0).global_basis.x * (1.0 if guardian else -1.0)
			_check(face.dot(foot.direction_to(approach)) > 0.98, row.id + " 얼굴·글판이 진입로를 등짐")
			_check((foot - pivot).dot(forward) > 0.0, row.id + " 갈림길 도착 전 설치")
			_check(absf((foot - pivot).dot(right)) >= 1.8, row.id + " 가운데 동선 가림")
			_check(arrow.dot(right) * (toward - foot).dot(right) > 0.0, row.id + " 진입 화면 좌우")
			_check(arrow.dot(toward - foot) > 0.0, row.id + " 반대 방향")
			if absf((toward - pivot).dot(right)) > 1.1:
				_check(arrow.dot(right) * (toward - pivot).dot(right) > 0.0, row.id + " 갈래 반대 방향")
			for other: Vector3 in positions:
				_check(other.distance_to(foot) > 24.0, row.id + " 표식 중첩")
			positions.append(foot)
			_check(absf(_height(foot) - mark.global_position.y) < 0.01, row.id + " 접지")
			_check(water.at(foot.x, foot.z).get("depth", 0.0) <= 0.0, row.id + " 물가")
			_check(mark.find_children("*", "CollisionObject3D", true, false).is_empty(), row.id + " 길 막힘")
			_access(row.id, approach, pivot)
			_access(row.id, pivot, toward)
			if guardian:
				_check(homes.has(row.stone) and row.stone == mark.get_meta(&"shrine"), row.id + " 성황당")
				if homes.has(row.stone):
					_junction(row, pivot, forward, arrow, foot, homes[row.stone])
				homes.erase(row.stone)
				continue
			guides += 1
			_check(foot.is_equal_approx(_point(row.foot)), row.id + " 이정표 지정 위치 이탈")
			_check(mark.get_meta(&"destination_map") == ends[k], row.id + " 끝 지명")
			_check(mark.get_meta(&"distance_m") == row.m, row.id + " 남은 거리")
			_check(mark.get_meta(&"distance_ri") == snappedf(row.m / 393.0, 0.1), row.id + " 리 단위 표기")
			var board := mark.find_child("Board", true, false) as MeshInstance3D
			if not board:
				_check(false, row.id + " 글판")
				continue
			var mat := board.get_active_material(0) as ShaderMaterial
			if not mat:
				_check(false, row.id + " 글판 채색 누락")
				continue
			var ink: Variant = mat.get_shader_parameter("letters")
			_check(ink is Texture2D and not labels.has(ink), row.id + " 글씨")
			_check(mat.get_shader_parameter("mirror_sign") == (arrow.dot(right) < 0.0), row.id + " 글자 반전")
			labels.append(ink)
		_check(homes.is_empty() and guides == 2, k + " 표지 누락")
		await _visit(k, sites, holder)
		print("[waymarks] %s guardians=%d guides=%d failures=%d" % [k, sites.size() - guides, guides, failures])
	quit(1 if failures else 0)


# GLB 부재가 빠지거나 이름이 바뀌면 얼굴, 복두, 글판, 나무못이 모두 다른 그림이 된다.
func _artwork(mark: Node3D, guardian: bool) -> void:
	var kinds := {&"Trunk": 1, &"Gwan": 4, &"WingL": 4, &"WingR": 4} if guardian else {
			&"Post": 0, &"Board": 6, &"LowerPin": 7, &"TopPin": 7}
	for key: StringName in kinds:
		var tag := str(mark.name, "/", key)
		var part := mark.get_child(0).get_node_or_null(NodePath(key)) as MeshInstance3D
		if not part or not part.mesh or not part.is_visible_in_tree():
			_check(false, tag + " 부재 누락")
			continue
		var paint := part.get_active_material(0) as ShaderMaterial
		_check(paint and paint.shader and paint.get_shader_parameter("way_kind") == kinds[key]
				and paint.get_shader_parameter("grain") is Texture2D, tag + " 목재·부재 채색 누락")
		var ink := part.get_node_or_null(^"Meok") as MeshInstance3D
		_check(ink and ink.mesh and ink.is_visible_in_tree() and ink.material_override is ShaderMaterial,
				tag + " 먹선 누락")


func _point(v: Array) -> Vector3:
	return Vector3(v[0], 0.0, v[1])


func _height(p: Vector3) -> float:
	return current_scene.ground.height(p.x, p.z)


func _junction(row: Dictionary, pivot: Vector3, forward: Vector3, arrow: Vector3, foot: Vector3, home: Vector3) -> void:
	if not row.has("other"):
		_check(false, row.id + " 갈림길의 다른 길 누락")
		return
	var toward := _point(row.toward)
	var other := _point(row.other)
	var choice := pivot.direction_to(toward)
	var alternate := pivot.direction_to(other)
	var right := forward.cross(Vector3.UP)
	# 되돌아오는 길이나 같은 굽이를 두 갈래로 세지 않는다.
	var max_dot := cos(deg_to_rad(45.0))
	_check(choice.dot(alternate) < max_dot, row.id + " 두 갈래 겹침")
	_check(maxf(-forward.dot(choice), -forward.dot(alternate)) < max_dot, row.id + " 진입로와 겹침")
	_check((choice - alternate).dot(right) * arrow.dot(right) > 0.0, row.id + " 장승이 다른 길을 가리킴")
	# 기울기만 맞고 밑동은 반대편에 서 있는 경우도 잡는다.
	var offset := foot - pivot
	var along := choice.dot(offset)
	var shoulder := foot.distance_to(Geometry3D.get_closest_point_to_segment(foot, pivot, toward))
	var other_gap := foot.distance_to(Geometry3D.get_closest_point_to_segment(foot, pivot, other))
	_check(offset.dot(right) * choice.dot(right) > 0.0, row.id + " 성황당 반대편에 설치")
	_check(along > 0.0 and along < pivot.distance_to(toward), row.id + " 성황당 길 입구 이탈")
	_check(shoulder >= 1.5 and shoulder < other_gap, row.id + " 성황당 길 점유 또는 다른 길에 더 가까움")
	_check(minf(pivot.distance_to(toward), pivot.distance_to(other)) > pivot.distance_to(foot), row.id + " 갈래 길이 부족")
	_check(foot.distance_to(home) > _point(row.approach).distance_to(toward), row.id + " 성황당 바로 앞에 설치")
	_access(row.id, pivot, other)


func _access(id: String, start: Vector3, end: Vector3) -> void:
	var count := ceili(start.distance_to(end) / 0.3)
	var before := start
	for i in range(1, count + 1):
		var next := start.lerp(end, float(i) / count)
		if absf(_height(next) - _height(before)) > 0.9 * before.distance_to(next):
			_check(false, id + " 표식 앞 단차")
			return
		before = next


func _visit(_key: String, _rows: Array, _holder: Node) -> void:
	pass
