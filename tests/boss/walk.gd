extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/boss/walk.gd
## 출발점부터 이동·시점·회피 입력만 쓴다. 한 곳만 보려면 끝에 -- sangun 처럼 맵 이름을 붙인다.

const MAPS := ["sangun", "seonghwang", "kkuguri", "gangcheori"]
const Player := preload("res://src/player/player.gd")
const AttackSpace := preload("res://tests/boss/attack_space.gd")

var player: Player
var ticks := 0
var distance := 0.0
var clearance := INF
var fault := ""


func _initialize() -> void:
	# 헤드리스의 정사각형 창에서도 검수 화면과 같은 프로젝트 기준 비율(16:9)로 시야를 잰다.
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_run.call_deferred()


func _run() -> void:
	var maps := OS.get_cmdline_user_args()
	if maps.is_empty():
		maps = PackedStringArray(MAPS)
	var failures := 0
	for key in maps:
		if key not in MAPS or change_scene_to_file("res://boss/%s.tscn" % key) != OK:
			push_error("[boss] 장면을 열 수 없음 " + key)
			quit(2)
			return
		await scene_changed
		var stage := current_scene
		for i in 600:
			if stage.ready_to_walk:
				break
			await physics_frame
		if not stage.ready_to_walk or not stage.player is Player:
			push_error("[boss] 이동 준비 실패 " + key)
			quit(2)
			return
		player = stage.player
		for i in 8:
			await physics_frame
		ticks = 0
		distance = 0.0
		fault = ""
		await _round_trip(key)
		if fault.is_empty():
			print("[boss] %s 왕복 %.1f m %d틱 도착 %s" % [key, distance, ticks, player.global_position])
			if key in ["sangun", "gangcheori"] and await _approach(false):
				await _plunge()
		_steer(Vector2.ZERO)
		Input.action_release("dodge")
		if not fault.is_empty():
			failures += 1
			push_error("[boss] %s %d틱 발 위치 %s %s" % [key, ticks, player.global_position, fault])
		else:
			print("[boss] ", key, " PASS")
	quit(1 if failures else 0)


func _round_trip(key: String) -> void:
	var start := player.global_position
	if not player.is_on_floor() or _xz().distance_to(current_scene.data.entry) > 0.35:
		fault = "진입로에서 발을 딛고 시작해야 함"
		return
	fault = AttackSpace.check(current_scene)
	if fault:
		return
	print("[boss] ", key, " 출발 ", start)
	if not _sightline(key):
		return
	if not await _approach(false):
		return
	if not _sightline(key):
		return
	# 마당 가운데 멈춰 선 채 뒤로 한 번 회피한다. 회피가 끝나는 틱까지의 실제 거리를 잰다.
	var before := _xz()
	Input.action_press("dodge")
	await _step()
	Input.action_release("dodge")
	if not fault.is_empty():
		return
	if player.snapshot().state != "dodge":
		fault = "회피 시작 실패"
		return
	for i in 30:
		if player.snapshot().state != "dodge":
			break
		await _step()
		if not fault.is_empty():
			return
	var moved := before.distance_to(_xz())
	if player.snapshot().state != "ground" or absf(moved - Player.DODGE_LENGTH) > 0.2:
		fault = "회피 후 착지 실패 또는 거리 부족 %.2f m" % moved
		return
	print("[boss] ", key, " 회피 %.2f m" % moved)
	if key == "kkuguri":
		if not await _banks():
			return
	else:
		# 반지름 10 m 팔각형을 한 바퀴 돌아 첫 꼭짓점을 다시 밟는다.
		for i in 9:
			if not await _walk(Vector2.RIGHT.rotated(TAU * i / 8.0) * 10.0):
				return
		if not await _walk(Vector2.ZERO):
			return
	if key == "seonghwang":
		# 입구와 공터 중앙을 잇는 직선 위에서 성황당 터까지 걸어갔다 돌아온다.
		if not await _walk(current_scene.data.vista, true) or not await _walk(Vector2.ZERO, true):
			return
	if not await _approach(true):
		return
	# 원래 도착점도 지나 24 m 더 나간 뒤 되돌아온다. 보이지 않는 벽도 여기서 걸린다.
	var entry: Vector2 = current_scene.data.entry
	if not await _walk(entry + Vector2.DOWN * 24.0, true) or not await _walk(entry, true):
		return
	if player.global_position.distance_to(start) > 0.4:
		fault = "출발점의 바닥으로 돌아오지 못함"


# 말굽 한쪽씩 끝까지 걸은 뒤 같은 길을 되짚어 갈림길로 돌아온다.
func _banks() -> bool:
	var fork: Vector2 = current_scene.data.fork
	if not await _walk(fork, true):
		return false
	for bank: Array in current_scene.data.banks:
		var back := bank.slice(0, -1)
		back.reverse()
		for point: Vector2 in bank + back + [fork]:
			if not await _walk(point, true):
				return false
	return true


func _sightline(key: String) -> bool:
	match key:
		"seonghwang":
			return _shrine_ahead()
		"kkuguri":
			# 진입과 갈림길에서 본류 정면과 오른쪽 굽이가 둔덕 위로 보여야 한다.
			var camera := player.camera
			var space := player.get_world_3d().direct_space_state
			var targets := [Vector2(-4, -23), Vector2(18, -25)]
			# 입구 정면에서 두 둔덕의 바깥 물길도 시야에 들어온다.
			if _xz().distance_to(current_scene.data.entry) < 0.35:
				targets.append_array([Vector2(-33, 2), Vector2(33, 2)])
			for at: Vector2 in targets:
				var water: Dictionary = current_scene.water.at(at.x, at.y)
				if not water.get("wet", false):
					fault = "진입 시야의 강이 마름 %s" % at
					return false
				var focus := Vector3(at.x, water.surface, at.y)
				var ray := PhysicsRayQueryParameters3D.create(camera.global_position, focus, Player.LAYER_WORLD)
				if not camera.is_position_in_frustum(focus) or not space.intersect_ray(ray).is_empty():
					fault = "진입 시야에서 강이 가려짐 %s" % focus
					return false
	return true


# 시점 보정 없이 입구와 중앙에서 성황당 터의 중심이 화면 중앙선에 보이는지 검사한다.
func _shrine_ahead() -> bool:
	var at: Vector2 = current_scene.data.vista
	var focus := Vector3(at.x, current_scene.ground.height(at.x, at.y), at.y)
	var camera := player.camera
	var screen := camera.get_viewport().get_visible_rect()
	var point := camera.unproject_position(focus)
	if camera.is_position_behind(focus) or not screen.has_point(point) or absf(point.x - screen.get_center().x) > 1.0:
		fault = "성황당 터가 정면에서 벗어남 %s" % point
		return false
	print("[boss] 성황당 터 화면 위치 ", point, " 화면 폭 ", screen.size.x)
	return true


func _approach(returning: bool) -> bool:
	var points: Array = current_scene.data.approach.duplicate()
	if returning:
		points.reverse()
	points.append(current_scene.data.entry if returning else current_scene.data.get("fork", Vector2.ZERO))
	clearance = INF
	for point: Vector2 in points:
		if not await _walk(point, true):
			return false
	print("[boss] %s 카메라와 지면 사이 최소 높이 %.3f m" % ["귀환" if returning else "진입", clearance])
	return true


func _plunge() -> void:
	# kill_y를 지난 틱에 플레이어가 곧바로 복귀한다. 직전 틱의 발 높이와 마지막 안전 지점을 대조한다.
	var kill: float = current_scene.data.kill_y
	var low := player.global_position.y
	var crossed := false
	_steer(Vector2.UP)
	for i in 1200:
		var before := player.global_position
		var safe: Vector3 = player.snapshot().safe
		await physics_frame
		ticks += 1
		var now := player.global_position
		low = minf(low, now.y)
		if now.z < -19.0 and absf(now.x) < 0.5:
			crossed = true
		if now.y - before.y <= 8.0:
			continue
		_steer(Vector2.ZERO)
		if not crossed or before.y > kill + 1.0 or now.distance_to(safe) > 0.1:
			fault = "예상 밖 복귀 %s → %s 안전 지점 %s" % [before, now, safe]
			return
		for j in 30:
			await physics_frame
			ticks += 1
		if not player.is_on_floor() or player.global_position.distance_to(safe) > 0.35:
			fault = "낙하 복귀 후 안전 지점에 서지 못함"
			return
		print("[boss] 북쪽 낙하 최저 %.2f m (kill_y %.2f m) 안전 지점 %s 복귀 %s" % [
				low, kill, safe, player.global_position])
		return
	fault = "북쪽 낙하 복귀 실패, 최저 %.2f m" % low


func _walk(target: Vector2, look_ahead := false) -> bool:
	# 평지 4 m/s에서 1 m에 15틱. 비탈과 가감속을 고려하되 길이 막히면 실패한다.
	var limit := ceili(_xz().distance_to(target) * 30.0) + 60
	for i in limit:
		if _xz().distance_to(target) < 0.22:
			break
		_steer(_xz().direction_to(target), look_ahead)
		await _step()
		if not fault.is_empty():
			return false
	_steer(Vector2.ZERO)
	for i in 8:
		await _step()
		if not fault.is_empty():
			return false
	if _xz().distance_to(target) > 0.35 or player.snapshot().state != "ground":
		fault = "목표 %s 보행 실패" % target
		return false
	print("[boss] ", ticks, "틱 도착 ", player.global_position)
	return true


func _step() -> void:
	var before := player.global_position
	await physics_frame
	ticks += 1
	var step := before.distance_to(player.global_position)
	distance += step
	var eye := player.camera.global_position
	var gap: float = eye.y - current_scene.ground.height(eye.x, eye.z)
	clearance = minf(clearance, gap)
	if not player.is_on_floor() or player.is_on_wall():
		fault = "바닥 이탈 또는 벽 접촉"
	elif current_scene.data.has("banks") and current_scene.water.at(_xz().x, _xz().y).get("wet", false):
		fault = "둔덕에서 물로 이탈"
	elif step > 0.5:
		fault = "한 틱에 %.2f m 이동" % step
	elif gap <= 0.0:
		fault = "카메라 %s 지면 침범 %.3f m" % [eye, -gap]


func _xz() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


func _steer(way: Vector2, look_ahead := false) -> void:
	var stick := way.rotated(player.camera.yaw)
	var turn := clampf(atan2(-stick.x, -stick.y) * 2.0, -1.0, 1.0) if look_ahead else 0.0
	for action: Array in [["move_right", stick.x], ["move_left", -stick.x],
			["move_back", stick.y], ["move_forward", -stick.y], ["look_left", turn], ["look_right", -turn]]:
		if action[1] > 0.0:
			Input.action_press(action[0], action[1])
		else:
			Input.action_release(action[0])
