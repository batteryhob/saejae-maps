extends SceneTree
## 풀밭을 나눠 짓는 일(art/shared/stream_ahead.gd)의 약속. 느린 걸음부터 구르기까지, 프레임이 드물 때와 급히 돌아설 때도
## 설 칸이 빠짐없이 하나씩만 보이는지, 걸어서 넘는 경계에서 한꺼번에 짓지 않는지, 감춘 칸이 쌓이지 않는지,
## 나눠 지은 칸이 한 번에 지은 칸과 같은지, 순간 이동과 이탈 뒤에 남기는 것이 없는지 본다.
## A에서는 열리자마자 -X로 구른다. 출발점이 경계에서 0.6 m라 미리 지을 틈이 가장 적다.
##
##     python3 "$qa" drive "$run" tests/season/stream.gd        # A·L·E·D
##     python3 "$qa" drive "$run" tests/season/stream.gd gkm
##
## STREAM 줄의 hidden(가림)은 설 칸이 감춰진 것, missing(누락)은 아예 없는 것, doubled(겹침)는 서지 않을 칸이 보이는 것이다.
## 셋은 어느 걸음에서나 0이어야 한다. late와 filled는 경계를 넘는 그 자리에서 마저 지은(동기 보완) 경계와 칸의 수다.
## 빈 땅은 보이지 않고 그 프레임만 길어진다. GAITS에서는 0이어야 하고, 미리 지을 틈이 모자라는 시작 회피,
## 8틱씩 묶인 구르기, 과부하, 연속 경계에서는 세기만 한다.
##
## 게임의 다른 일은 멈추고 사람의 자리만 옮겨 식생의 _process를 부른다. 시간은 재지 않는다.
## 포기 하나하나의 자리는 화면이 있는 실행에서만 읽힌다. 화면 없이는 칸마다 그물과 포기 수를 견준다.

const StreamGrid := preload("res://art/shared/stream_grid.gd")
const Player := preload("res://src/player/player.gd")
const SPAN := 64.0  # 걷는 길의 길이(m)
const TICK := 1.0 / 60.0
# 이름, 속도(m/s), 프레임 시간(s)
const GAITS := [["느린 걸음", 0.3, TICK], ["걷기", 4.0, TICK], ["달리기", 6.0, TICK], ["구르기", 11.43, TICK], ["10프레임", 5.0, 0.1], ["4프레임", 6.1, 0.25]]
# 구르기 한 번(21틱)을 한 프레임에 몇 틱씩 묶는가. 게임은 8틱까지 묶으므로 첫 8틱의 2.09 m가 한 프레임에 가장 멀리 가는 걸음이다.
# 21틱을 한 번에 옮기면 4 m라 순간 이동으로 친다
const BUNDLES: Array[int] = [1, 8, 21]
const REACH := 2  # 감춘 칸을 쥐어도 되는 걸음 수
const DEFER := 2  # 걷는 프레임 없이 잇달아 넘을 때 쓰지 않을 칸을 쥐어도 되는 경계 수

var faults := 0
var stage: Node
var host: Node
var flat := false  # D는 cells 하나, 나머지는 tiles와 mid_tiles에 칸을 둔다
var at := Vector2.ZERO
var title := ""  # 지금 걷는 길
var tally := {}  # 그 길에서 센 것
var total := {}
var owed := {}  # 쓰지 않을 감춘 칸 → 그 뒤로 넘은 경계 수
var errors := Errors.new()


class Errors extends Logger:
	var seen := PackedStringArray()
	var gate := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			gate.lock()
			seen.append("%s (%s:%d %s)" % [rationale if rationale else code, file, line, function])
			gate.unlock()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(errors)
	var args := OS.get_cmdline_user_args()
	var maps: String = args[0] if not args.is_empty() else "aled"
	for map in maps:
		await _enter(map)
		_paths(map)
		await _exit(map)
	OS.remove_logger(errors)
	for row in errors.seen:
		_expect(false, "엔진", row)
	print("SEASON_STREAM ", maps, " faults=", faults, " ", total)
	quit(0 if faults == 0 else 1)


func _enter(map: String) -> void:
	change_scene_to_file("res://maps/%s.tscn" % map)
	await scene_changed
	stage = current_scene
	if not stage.is_playable():
		await stage.playable
	flat = map == "d"
	host = stage.get_node("Pieces/ground/Skin/" + ("Dressing" if flat else "SeasonStudy"))
	while not host.built:
		await process_frame
	if map == "a":
		await _start(map)
	stage.process_mode = Node.PROCESS_MODE_DISABLED


## 실제 몸으로 한 번 굴러 _roll()의 표가 player.gd와 같은지 보고, 같은 자리에서 틱을 묶어 되풀이한다.
func _start(map: String) -> void:
	var from := _spot()
	var off := 0.0
	_begin(map + " 실제 회피")
	stage.player.camera.yaw = 0.0
	Input.action_press(&"move_left")
	Input.action_press(&"dodge")
	await physics_frame
	for stride: float in _roll(1):
		var was := _spot()
		await physics_frame
		off = maxf(off, _spot().distance_to(was + Vector2.LEFT * stride))
		_standing()
	Input.action_release(&"move_left")
	Input.action_release(&"dodge")
	_expect(off < 0.005, title, "한 틱에 간 거리가 구르기 표와 %.3f m 다르다" % off)
	for ticks in BUNDLES:
		_begin("%s 시작 -X %d틱씩" % [map, ticks])
		_leap(from)
		for stride: float in _roll(ticks):
			_tread(at + Vector2.LEFT * stride, ticks * TICK)
		_judge(1, false)


## 구르기 한 번을 ticks틱씩 묶어 프레임마다 가는 거리(m). player.gd의 _tick_dodge()처럼 앞에서 빠르고 뒤에서 느리다.
static func _roll(ticks: int) -> Array:
	var whole := roundi(Player.DODGE_TIME / TICK)
	var out := []
	for n in whole:
		if n % ticks == 0:
			out.append(0.0)
		out[-1] += Player.DODGE_LENGTH / whole * lerpf(1.6, 0.4, (n + 0.5) / whole)
	return out


func _paths(map: String) -> void:
	var area: Rect2 = host.RECT if flat else host.bounds
	var way := Vector2.DOWN if area.size.y > area.size.x else Vector2.RIGHT
	var mid := (area.get_center() / StreamGrid.SIZE).floor() * StreamGrid.SIZE + Vector2.ONE * (StreamGrid.SIZE * 0.5)
	_leap(mid)
	var bare := _children()
	for gait: Array in GAITS:
		_course("%s %s" % [map, gait[0]], mid, way, [gait[1] * gait[2]], gait[2], true)
	_course(map + " 구르기 8틱씩", mid, way, _roll(8), 8 * TICK, false)
	_course(map + " 과부하 4프레임", mid, way, [11.6 * 0.25], 0.25, false)
	_corner(map, mid, way)
	_leap(mid)
	_expect(host.ahead._kept.is_empty() and _children() == bare, map, "순간 이동한 뒤 칸이 남았다: %d → %d" % [bare, _children()])
	_begin(map + " delta 0")
	var hidden := 0
	for n in 40:  # 도구는 delta 0으로 자리만 옮긴다
		_step(at + way * 0.5, 0.0)
		hidden += host.ahead._kept.size()
	_standing()
	_expect(hidden == 0, map, "delta 0으로 불렀는데 칸을 감추어 두었다")


func _course(name: String, mid: Vector2, way: Vector2, strides: Array, delta: float, ahead: bool) -> void:
	var span := SPAN * (0.3 if strides.max() < delta else 1.0)
	_begin(name)
	_leap(mid - way * span)
	_walk(mid + way * span, strides, delta)
	_walk(mid + way * (span - 21.0), strides, delta)  # 급히 돌아서 지나온 경계를 도로 넘는다
	_walk(at + (way + way.orthogonal()) * 24.0, strides, delta)
	for n in 4:  # 경계의 여유 안에서 흔든다
		_walk(at + way * 1.5 * (1 - n % 2 * 2), strides, delta)
	_judge(8, ahead)


## 경계를 따라 지그재그로 나아가 프레임마다 다른 칸으로 넘는다. 걷는 프레임에만 풀면 D에서 감춘 칸이 1,300개를 넘게 쌓인다.
func _corner(map: String, mid: Vector2, way: Vector2) -> void:
	var side := way.orthogonal()
	var line := mid + side * (StreamGrid.SIZE * 0.5) - way * 200.0
	_begin(map + " 연속 경계")
	_leap(line - side * 0.75)
	for n in range(1, 801):
		_tread(line + way * n * 0.5 + side * (0.75 if n % 2 else -0.75), 0.25)
	_judge(800, false)


func _begin(name: String) -> void:
	title = name
	tally = {"crossings": 0, "hidden": 0, "missing": 0, "doubled": 0, "late": 0, "filled": 0, "unneeded": 0, "stale": 0, "most": 0, "rest": 0}
	owed = {}


## ahead면 모든 경계가 미리 지어져 있어야 한다.
func _judge(crossings: int, ahead: bool) -> void:
	_expect(tally.crossings >= crossings, title, "경계를 %d번만 넘었다" % tally.crossings)
	_expect(tally.late == 0 or not ahead, title, "경계 %d곳에서 덜 지은 칸을 그 자리에서 지었다" % tally.late)
	_expect(tally.unneeded == 0, title, "두 걸음 안에서 쓰지 않을 칸을 %d개 쥐고 있었다" % tally.unneeded)
	_expect(tally.stale <= DEFER, title, "쓰지 않을 칸을 경계 %d곳을 넘도록 풀지 않았다" % tally.stale)
	_alike()
	print("STREAM ", title, " ", tally)
	for key: String in ["hidden", "missing", "doubled", "late", "filled"]:
		total[key] = total.get(key, 0) + tally[key]


## strides는 프레임마다 가는 거리다. 끝나면 처음부터 되풀이한다.
func _walk(to: Vector2, strides: Array, delta: float) -> void:
	var n := 0
	while at.distance_to(to) > 0.001:
		_tread(at.move_toward(to, strides[n % strides.size()]), delta)
		n += 1


func _tread(next: Vector2, delta: float) -> void:
	var center := StreamGrid.center(next, host.last)
	if center != host.last:
		tally.crossings += 1
		if tally.rest > 1:  # 두 경계를 연달은 프레임에 넘으면 그사이에 풀 틈이 없다. 그때는 stale로 본다
			tally.unneeded += _unneeded().size()
		tally.rest = 0
		var raw := 0
		for key: Vector3i in host.fresh(center):
			raw += int(not host.ahead._kept.has(key) or host.ahead._open.has(key))
		tally.filled += raw
		tally.late += int(raw > 0)
	tally.rest += 1
	_step(next, delta)
	if tally.rest == 1:
		_standing()
		var still := {}
		for key: Vector3i in _unneeded():
			still[key] = owed.get(key, 0) + 1
			tally.stale = maxi(tally.stale, still[key])
		owed = still
	tally.most = maxi(tally.most, host.ahead._kept.size())


## 지금 중심에서 REACH걸음 안의 어느 중심에서도 서지 않는 감춘 칸.
func _unneeded() -> Array:
	return host.ahead._kept.keys().filter(func(key: Vector3i) -> bool:
		for z in range(-REACH, REACH + 1):
			for x in range(-REACH, REACH + 1):
				if host.tier(Vector2i(key.x, key.y), host.last + Vector2i(x, z)) == key.z:
					return false
		return true)


func _spot() -> Vector2:
	return Vector2(stage.player.global_position.x, stage.player.global_position.z)


func _step(to: Vector2, delta: float) -> void:
	at = to
	stage.player.global_position = Vector3(at.x, 0.0, at.y)
	host._process(delta)


func _leap(to: Vector2) -> void:
	_step(to + Vector2(200.0, 0.0), TICK)
	_step(to, TICK)


## 중심에서 설 칸이 제 정밀도로 하나씩만 보이고, 감춘 칸은 보이지 않는다.
func _standing() -> void:
	var due := {}
	for z in range(-StreamGrid.TREE_WINDOW, StreamGrid.TREE_WINDOW + 1):
		for x in range(-StreamGrid.TREE_WINDOW, StreamGrid.TREE_WINDOW + 1):
			var id: Vector2i = host.last + Vector2i(x, z)
			if host.tier(id, host.last) >= 0:
				due[Vector3i(id.x, id.y, host.tier(id, host.last))] = true
	var beds := _beds()
	var kept: Dictionary = host.ahead._kept
	var hidden := 0
	var missing := 0
	var doubled := 0
	for key: Vector3i in due:
		if beds.has(key):
			hidden += int(not beds[key].visible)
		elif kept.has(key):
			hidden += 1
		else:
			missing += 1
	for key: Vector3i in beds:
		doubled += int(not due.has(key) or kept.has(key))
	for key: Vector3i in kept:
		doubled += int(kept[key].visible)
	var told: bool = tally.hidden + tally.missing + tally.doubled > 0  # 길마다 처음 어긋난 자리만 적는다
	tally.hidden += hidden
	tally.missing += missing
	tally.doubled += doubled
	_expect(told or hidden + missing + doubled == 0, title, "%s에서 설 칸 %d개 가운데 가림 %d, 누락 %d, 겹침 %d" % [host.last, due.size(), hidden, missing, doubled])


func _beds() -> Dictionary:
	var out := {}
	if flat:
		for id: Vector2i in host.cells:
			out[Vector3i(id.x, id.y, host.cells[id].get_meta("lod"))] = host.cells[id]
		return out
	for id: Vector2i in host.tiles:
		out[Vector3i(id.x, id.y, 0)] = host.tiles[id]
	for id: Vector2i in host.mid_tiles:
		out[Vector3i(id.x, id.y, 1)] = host.mid_tiles[id]
	return out


## 걸으며 지은 칸을 같은 자리에 한 번에 지은 칸과 견준다.
func _alike() -> void:
	var beds := _beds()
	var off := 0
	for key: Vector3i in beds:
		if key.z == 2 or posmod(key.x + key.y, 3):
			continue
		var id := Vector2i(key.x, key.y)
		var once: Node = host.tile(id, Vector2(id * StreamGrid.SIZE), key.z, true) if flat else host._meadow(id, true) if key.z else _plain(id)
		off += int(_recipe(beds[key]) != _recipe(once))
		once.free()
	_expect(off == 0, title, "나눠 지은 칸 %d개가 한 번에 지은 칸과 다르다" % off)


## 가까운 칸은 _meadow()가 포기 수를 다시 센다. 셈을 되돌려 놓는다.
func _plain(id: Vector2i) -> Node:
	var counts: Dictionary = host.counts.duplicate()
	var said: Dictionary = host.lower_counts[id]
	var out: Node = host._meadow(id)
	_expect(said == host.lower_counts[id], str(id), "선 포기 수가 한 번에 지은 칸과 다르다")
	host.counts = counts
	host.lower_counts[id] = said
	return out


func _recipe(bed: Node) -> Array:
	var out := []
	for view: Node in bed.get_children():
		if view is MultiMeshInstance3D:
			out.append([view.get_meta(&"catalog", ""), view.multimesh.instance_count, hash(view.multimesh.buffer), view.cast_shadow, view.visibility_range_end])
		else:
			out.append([view.get_class(), view.get_aabb()])
	return out


func _children() -> int:
	return (host.scenery if flat else host).get_child_count()


## 짓는 도중에 맵을 떠난다.
func _exit(map: String) -> void:
	_begin(map + " 이탈")
	_walk(at + Vector2(4.0, 2.0), [6.0 * TICK], TICK)
	var beds: Array = host.ahead._kept.values()
	_expect(not host.ahead._open.is_empty() or not beds.is_empty(), map, "떠날 때 짓는 칸이 없었다")
	stage.process_mode = Node.PROCESS_MODE_INHERIT
	change_scene_to_file("res://main.tscn")
	await scene_changed
	for i in 4:
		await physics_frame
	_expect(beds.all(func(bed) -> bool: return not is_instance_valid(bed)) and not is_instance_valid(host), map, "떠난 맵의 칸이 남았다")
	_expect(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, map, "주인 없는 노드가 %d개 남았다" % Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _expect(good: bool, where: String, what: String) -> void:
	if not good:
		faults += 1
		printerr("STREAM FAULT ", where, ": ", what)
