extends SceneTree
## HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/vistas15/bridge_walk.gd
## 홍예다리 A·B·F·K의 들목에서 다리를 건너 반대쪽 길까지 석등 옆을
## 양방향으로 걸을 때 몸과 게임 카메라를 막지 않는지 본다. 끝에 -- ab를 붙이면 그 맵만 돈다. 저장은 하지 않는다.

# 들목 → 다리 두 끝 → 반대쪽 길 (x, z)
const WAYS := {
	"a": [Vector2(-211, 1), Vector2(-214.4, -8), Vector2(-215, -13.6), Vector2(-216.3, -15.2), Vector2(-228, -14), Vector2(-231, -14.8), Vector2(-234.5, -20.5)],
	"b": [Vector2(-101, -214.8), Vector2(-91.5, -209), Vector2(-76.5, -205.1), Vector2(-75.2, -205.4), Vector2(-72.8, -210), Vector2(-69.8, -214.6)],
	"f": [Vector2(-182, -300), Vector2(-186, -320), Vector2(-188, -344), Vector2(-202, -354)],
	# k_fs1의 끝 굽이에서 서쪽 홍예를 지나 k_fk1의 남쪽 길까지.
	"k": [Vector2(-101, -4), Vector2(-104, -20), Vector2(-103, -22.26), Vector2(-98, -22), Vector2(-41, -19), Vector2(-36, -18.74), Vector2(-36, 6)],
}
const LANE := 1.5  # 걷는 줄에서 석등 축까지 비워 둘 거리(m). 거리에는 기단과 몸의 반지름도 포함한다
const HIDDEN := 0.2  # 석등이 카메라와 몸 사이를 지나가도 되는 시간(초)
const TURN := 3.0  # 굽이에서 시선을 걷는 쪽으로 돌리는 빠르기(rad/s)

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, tag: String) -> void:
	if not ok:
		failures += 1
		push_error("[bridgehead] " + tag)


func _run() -> void:
	var wanted: String = "abfk" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	for key: String in wanted.split(""):
		change_scene_to_file("res://maps/%s.tscn" % key)
		await scene_changed
		var stage := current_scene
		if not stage.snapshot().playable:
			await Signal(stage, &"playable")
		var row := stage.piece(key + "_l1").get_node_or_null(^"Skin/Seokdeung") as Node3D
		var lamps := row.get_children() if row else []
		_check(lamps.size() == 4, key + " 다리 양 끝에 석등 한 쌍씩 필요")
		var way: Array = WAYS[key].duplicate()
		for _turn in 2:
			await _walk(stage, lamps, way, key)
			way.reverse()
	print("[bridgehead] maps=", wanted, " failures=", failures)
	quit(0 if failures == 0 else 1)


# 처음에 한 번만 세워 두고 이동 입력만으로 걷는다. 시선은 걷는 쪽을 따라 돌려 카메라가 굽이 바깥을 돌아 나가게 한다.
func _walk(stage: Node, lamps: Array, way: Array, key: String) -> void:
	var player: CharacterBody3D = stage.player
	var ahead: Vector2 = way[1] - way[0]
	player.place(Transform3D(Basis.looking_at(Vector3(ahead.x, 0.0, ahead.y)), Vector3(way[0].x, stage.ground.height(way[0].x, way[0].y), way[0].y)))
	for _i in 8:
		await physics_frame
	var next := 1
	var ticks := 0
	var brushed := 0
	var airborne := 0
	var near := {}
	var hidden := {}
	while next < way.size() and ticks < 3600:
		var here := Vector2(player.global_position.x, player.global_position.z)
		if here.distance_to(way[next]) < 0.4:
			next += 1
			continue
		var push := here.direction_to(way[next])
		player.camera.yaw = rotate_toward(player.camera.yaw, atan2(-push.x, -push.y), TURN / 60.0)
		_steer(player, push)
		await physics_frame
		ticks += 1
		airborne += int(not player.is_on_floor())
		brushed += int(player.is_on_wall())
		var eye := root.get_camera_3d().global_position
		var body := player.global_position + Vector3.UP * 1.2
		for lamp: Node3D in lamps:
			var at := lamp.global_position
			near[lamp.name] = minf(near.get(lamp.name, INF), Vector2(at.x, at.z).distance_to(here))
			var pair := Geometry3D.get_closest_points_between_segments(eye, body, at, at + Vector3.UP * 2.5)
			hidden[lamp.name] = hidden.get(lamp.name, 0) + int(pair[0].distance_to(pair[1]) < 0.53)
	_steer(player, Vector2.ZERO)
	_check(next == way.size() and brushed == 0 and airborne == 0, "%s 보행 실패 %s 쓸린 틱 %d 뜬 틱 %d" % [key, player.global_position, brushed, airborne])
	for lamp: Node3D in lamps:
		_check(near[lamp.name] > LANE, "%s %s 걷는 줄에서 %.2f m" % [key, lamp.name, near[lamp.name]])
		_check(hidden[lamp.name] / 60.0 <= HIDDEN, "%s %s 카메라를 %.1f초 가린다" % [key, lamp.name, hidden[lamp.name] / 60.0])
	print("[bridgehead] ", key, " ", way[0], " → ", way[-1], " ticks=", ticks, " near=", near, " hidden=", hidden, " brushed=", brushed, " airborne=", airborne)


func _steer(player: CharacterBody3D, push: Vector2) -> void:
	var yaw: float = player.camera.yaw
	var ahead := push.dot(Vector2(-sin(yaw), -cos(yaw)))
	var side := push.dot(Vector2(cos(yaw), -sin(yaw)))
	for row: Array in [["move_forward", ahead], ["move_back", -ahead], ["move_right", side], ["move_left", -side]]:
		if row[1] > 0.0:
			Input.action_press(row[0], minf(row[1], 1.0))
		else:
			Input.action_release(row[0])
