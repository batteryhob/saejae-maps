extends SceneTree
## 고정된 게임 카메라에서 계절 효과를 연속 촬영한다. 게임은 초당 60틱, 렌더는 15장.
## --disable-render-loop --fixed-fps 60 --script tools/woodland/audit/season_clips.gd -- <목록.json> <저장 폴더> <이름>
## 목록에는 맵 ID별로 이름, 플레이어 위치(x, z), 시선 각도, 준비 시간(초), 장수를 기록한다.

var lapped := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var taken := 0
	if args.size() != 3:
		quit(1)
		return
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var only := args[2]
	DirAccess.make_dir_recursive_absolute(args[1])
	for id: String in book:
		var views: Array = book[id].filter(func(v: Dictionary) -> bool: return v.name == only)
		if views.is_empty():
			continue
		lapped = Time.get_ticks_msec()
		if change_scene_to_file("res://maps/%s.tscn" % id) != OK:
			quit(1)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		for n in 224: # 맵 이름과 첫 안내가 걷힐 때까지
			await process_frame
		print("OPEN %s %.1f s" % [id, (Time.get_ticks_msec() - lapped) / 1000.0])
		for view: Dictionary in views:
			if not await take(stage, view, args[1]):
				quit(1)
				return
			taken += 1
	quit(0 if taken == 1 else 1)


func take(stage, view: Dictionary, folder: String) -> bool:
	lapped = Time.get_ticks_msec()
	var at := Vector2(view.at[0], view.at[1])
	var y: float = view.y if view.get("y") != null else stage.ground.height(at.x, at.y)
	var player = stage.player
	player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(view.yaw)), Vector3(at.x, y, at.y)))
	player.camera.pitch = deg_to_rad(view.pitch)
	var warm := int(view.warm)
	var count := int(view.frames)
	if warm < 1 or count < 2:
		return false
	for n in warm * 60:
		await process_frame
	RenderingServer.force_draw(false, float(warm))
	for n in count:
		for tick in 4:
			await process_frame
		if not player.is_on_floor():
			push_error("공중에서 찍힌 장면 %s %d" % [view.name, n])
			return false
		RenderingServer.force_draw(false, 1.0 / 15.0)
		var filename := folder.path_join("%s-%03d.png" % [view.name, n])
		if root.get_texture().get_image().save_png(filename) != OK:
			return false
	print("SHOT %s feet=%s eye=%s yaw=%.1f pitch=%.1f floor=%s draws=%d tris=%d %.1f s" % [view.name, player.global_position.snappedf(0.01),
		player.camera.global_position.snappedf(0.01), rad_to_deg(player.camera.yaw), rad_to_deg(player.camera.pitch), player.is_on_floor(),
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), (Time.get_ticks_msec() - lapped) / 1000.0])
	return true
