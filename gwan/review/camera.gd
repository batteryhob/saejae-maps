extends Camera3D
## 관문 검수 전용. 좌우 또는 1~2로 맵을, 위아래로 시점을 바꾼다. 스페이스는 문, D는 문 앞 시점이다.
const MAPS := ["f", "i"]
const VIEWS := "res://gwan/review/views.json"

var _map_index := 0
var _shot_index := 0
var _shots: Array = []
var _active := false


func _ready() -> void:
	var level = get_parent()
	var data: Dictionary = level.data_script.get_script_constant_map()["DATA"]
	if data["map"] not in MAPS:
		queue_free()
		return
	await level.playable
	# 원본 맵의 --entry=BOSS 도착 위치를 그대로 쓴다. 숲의 상세도와 수면은 플레이어를 기준으로 한다.
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.player.place(level._arrival("BOSS"))
	level.player.hide()
	var hud := get_node_or_null("../Hud") as CanvasLayer
	if hud:
		hud.hide()
		hud.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var key: String = level.data["map"]
	_map_index = MAPS.find(key)
	var views = JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	if not views is Dictionary or not views.get(key) is Array or views[key].is_empty():
		push_error("관문 시점이 없습니다. %s (%s)" % [VIEWS, key])
		return
	_shots = views[key]
	var tower: Node3D = level.get_node("Props/BOSS/Skin/Tower")
	var high := key == "l"
	var eye := tower.to_global(Vector3(2.2, 6.7, 18.5) if high else Vector3(3.2, 2.45, 22.4))
	var look := tower.to_global(Vector3(0, 7.45 if high else 5.0, 6.6))
	_shots.append({"eye": [eye.x, eye.y, eye.z], "look": [look.x, look.y, look.z], "fov": 43.0})
	near = 0.12
	far = 2400.0
	_choose(0)
	make_current()
	_active = true


func _point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _choose(index: int) -> void:
	_shot_index = posmod(index, _shots.size())
	var shot: Dictionary = _shots[_shot_index]
	global_position = _point(shot["eye"])
	var target := _point(shot["look"])
	var vertical := absf(global_position.direction_to(target).dot(Vector3.UP)) > 0.99999
	look_at(target, Vector3.FORWARD if vertical else Vector3.UP)
	fov = float(shot.get("fov", 43.0))
	force_update_transform()


func _input(event: InputEvent) -> void:
	if not _active or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_LEFT: _switch(_map_index - 1)
		KEY_RIGHT: _switch(_map_index + 1)
		KEY_1, KEY_KP_1: _switch(0)
		KEY_2, KEY_KP_2: _switch(1)
		KEY_SPACE: get_node("../Props/BOSS/Skin").toggle_preview()
		KEY_D: _choose(-1)
		KEY_UP: _choose(_shot_index - 1)
		KEY_DOWN: _choose(_shot_index + 1)
		_: return
	get_viewport().set_input_as_handled()


func _switch(index: int) -> void:
	var next := posmod(index, MAPS.size())
	if next == _map_index:
		_choose(0)
		return
	_active = false
	_open.call_deferred("res://gwan/review/%s.tscn" % MAPS[next])


func _open(path: String) -> void:
	if get_tree().change_scene_to_file(path) != OK:
		_active = true
		push_error("관문 검수 장면을 열 수 없습니다. " + path)
