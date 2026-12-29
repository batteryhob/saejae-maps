extends SceneTree
## 새 물의 계약과 바위 관계를 잰다. 인자: 맵들. 입술의 접점(nine.gd의 규칙), 바위 뒤에 숨은 낙수 줄, 면을 뚫은 바위, 목과 물길의 이음, 걸린 시간.
## 재는 물은 맵이 실제로 세운 SummerWater다. 만드는 시간만 한 벌을 더 세워 재고, 재자마자 지운다.
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	for id: String in OS.get_cmdline_user_args()[0]:
		change_scene_to_file("res://maps/%s.tscn" % id)
		await scene_changed
		var stage = current_scene
		if not stage._open:
			await stage.playable
		for n in 4:
			await physics_frame
		var node := stage.find_child("SummerWater", true, false) as MeshInstance3D
		if node == null:
			push_error("%s: 맵에 SummerWater가 없다" % id)
			quit(1)
			return
		_measure(id, stage, node)
	quit()


## 맵 하나를 잰다. 그물을 든 채 맵을 바꾸면, 그려진 적 없는 노드는 지워질 때 재질부터 잃고 렌더러가 죽은 재질을 찾는다.
## ("material" is null) 그래서 그물은 이 함수 안에서만 들고 맵을 바꾸기 전에 놓는다.
func _measure(id: String, stage, node: MeshInstance3D) -> void:
	var water = load("res://src/geo/water.gd").of(stage)
	var host := Node3D.new()
	stage.add_child(host)
	var from := Time.get_ticks_msec()
	load("res://art/shared/hydro/summer.gd").new().build(stage, host, water)
	var took := Time.get_ticks_msec() - from
	host.free()
	var mesh: ArrayMesh = node.mesh
	var river := mesh.surface_get_arrays(mesh.surface_find_by_name("channel"))
	var sheet := mesh.surface_get_arrays(mesh.surface_find_by_name("fall"))
	var clock := Time.get_ticks_usec()
	for k in 200:
		water.at(stage.player.global_position.x + k * .1, stage.player.global_position.z)
	print("MAP %s build %d ms  channel %d  fall %d  at() %.1f us" % [id, took, river[0].size(), sheet[0].size(), (Time.get_ticks_usec() - clock) / 200.0])
	var rim := {}
	var bad := 0
	for i in river[0].size():
		if river[Mesh.ARRAY_TEX_UV2][i].y < -2.99:
			rim[river[0][i]] = true
		if not river[0][i].is_finite():
			bad += 1
	for p: Vector3 in sheet[0]:
		if not p.is_finite():
			bad += 1
	var joined := {}
	for p: Vector3 in sheet[0]:
		if rim.has(p):
			joined[p] = true
	var space := stage.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var at := 0
	for fall: Dictionary in water.falls():
		var want := maxi(12, ceili(fall.width * 2.5)) + 1
		var shared := 0
		for p: Vector3 in joined:
			if p.distance_to(fall.line[1].pos) < fall.width + 2.0:
				shared += 1
		var columns := (want - 1) * 2 + 1
		var rows := []
		while at < sheet[0].size():
			rows.append(at)
			at += columns
			if sheet[Mesh.ARRAY_TEX_UV][at - columns].y > 1.11:
				break
		var below: Dictionary = water.sections(fall.to)[0]
		var above: Dictionary = water.sections(fall.from)[-1]
		var lip: Vector3 = sheet[0][rows[0] + columns / 2]
		var foot: Vector3 = sheet[0][rows[-2] + columns / 2]
		var out := Vector3(below.center.x - above.center.x, 0, below.center.z - above.center.z).normalized()
		var hidden := 0
		var pierced := 0
		var cells := 0
		for n in rows.size() - 1:
			if sheet[0][rows[n] + columns / 2].y < below.surface - 0.02:
				rows = rows.slice(0, n + 1)
				break
			var seen := 0
			for j in range(columns / 5, columns - columns / 5):
				var p: Vector3 = sheet[0][rows[n] + j]
				# 앞에서 물을 보는 눈길. 벽이 없는 낙차는 지면만 따진다.
				var ray := PhysicsRayQueryParameters3D.create(p + out * 5.0 + Vector3.UP * 0.6, p + out * 0.01, 1)
				var hit := space.intersect_ray(ray)
				var ground_only: bool = fall.wall.is_empty()
				var blocked := not hit.is_empty()
				if ground_only:
					blocked = stage.ground.height(p.x, p.z) > p.y + 0.005
				if not blocked:
					seen += 1
			if seen < (columns - 2 * (columns / 5)) / 2:
				hidden += 1
		# 칸의 가운데에서 바위가 면보다 나왔는가
		for n in rows.size() - 2:
			for j in range(1, columns - 2):
				var mid: Vector3 = (sheet[0][rows[n] + j] + sheet[0][rows[n + 1] + j + 1]) * 0.5
				cells += 1
				if fall.wall.is_empty():
					if stage.ground.height(mid.x, mid.z) > mid.y + 0.005:
						pierced += 1
				else:
					var ray := PhysicsRayQueryParameters3D.create(mid + out * 0.6, mid + out * 0.005, 1)
					if not space.intersect_ray(ray).is_empty():
						pierced += 1
		print("  %s wall '%s' crest %d/%d  rows %d hidden %d  cells %d pierced %d  lip %.2f above foot, sheet foot to pool %.2f m" % [fall.id, fall.wall, shared, want, rows.size(), hidden, cells, pierced, lip.y - foot.y, foot.y - below.surface])
	print("  bad %d" % bad)
