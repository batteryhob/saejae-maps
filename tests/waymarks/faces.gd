extends SceneTree
## GL Compatibility에서 목판의 양쪽을 같은 조명으로 두 번 렌더링한다.
## 먹을 지운 대조군과 비교했을 때 진입면만 달라져야 한다.
const Forks = preload("res://waymark/forks.gd")
const Timber = preload("res://waymark/timber.gd")

var view := SubViewport.new()
var camera := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("이정표 앞뒷면 검사는 화면이 필요합니다.")
		quit(2)
		return
	view.size = Vector2i(512, 160)
	view.transparent_bg = true
	view.own_world_3d = true
	root.add_child(view)
	view.add_child(camera)
	camera.set_orthogonal(0.40, 0.05, 4.0)
	var blank := ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_R8))
	var labels := {}
	for stage: Dictionary in Forks.Schema.STAGES:
		var title: String = Forks.MapData.of(stage.maps.back()).title
		for key in stage.maps:
			for row: Dictionary in Forks.SITES.data[key]:
				if row.has("m"):
					var ink := Timber.label(title, snappedf(row.m / Forks.RI, 0.1))
					if not ink:
						quit(1)
						return
					labels[row.id] = ink
	var failures := 0
	for mirror in [false, true]:
		var sign := Timber.make(false, mirror, blank)
		if not sign:
			quit(1)
			return
		view.add_child(sign)
		var board := sign.find_child("Board", true, false) as MeshInstance3D
		var paint := board.get_active_material(0) as ShaderMaterial
		var center := board.to_global(board.get_aabb().get_center())
		for front in [true, false]:
			camera.look_at_from_position(center + (Vector3.FORWARD if front else Vector3.BACK), center)
			await process_frame
			var wood := _render(paint, blank)
			# 빈 화면 두 장이 같아도 뒷면 검사를 통과시키지 않는다.
			if wood.get_used_rect().size.x < view.size.x * 0.9:
				push_error("목판이 보이지 않습니다.")
				quit(1)
				return
			var reference := wood.get_data()
			for id in labels:
				var changed := _render(paint, labels[id]).get_data() != reference
				if changed != front:
					failures += 1
					push_error("%s 반전=%s 정면=%s 글씨 변화=%s" % [id, mirror, front, changed])
		sign.free()
	print("[waymark_faces] labels=%d directions=2 failures=%d" % [labels.size(), failures])
	quit(0 if labels.size() == 30 and failures == 0 else 1)


func _render(paint: ShaderMaterial, letters: Texture2D) -> Image:
	paint.set_shader_parameter("letters", letters)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false, 1.0 / 60.0)
	return view.get_texture().get_image()
