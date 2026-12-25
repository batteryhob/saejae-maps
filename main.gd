extends Node3D
## Entry point of the stage 1 graybox. Builds the modules in order and is the only writer of `state`.
## Placement lives in data/stage1.gd, marker visuals in game/points.gd, the save format in game/save.gd.

## The main game takes over here. With no listener the player is told so and keeps exploring.
signal boss_requested

const Fog := preload("res://game/fog.gd")
const Points := preload("res://game/points.gd")
const Save := preload("res://game/save.gd")

const WORLD := 1  # physics layer of the ground and the cliffs

const FOG_WALK := 44.0
const FOG_FOX := 26.0

const KICK_REACH := 2.8
const KICK_FACING := 0.5  # cos 60: how far off centre the fire may be
const KICK_FLIGHT := 9.0
const KICK_ASSIST := 0.906  # cos 25: how far off a target the kick may point
const KICK_STEPS := 20
const STUN_REACH := 1.8

const HEIGHT_REACH := 2.6  # keeps markers on the next ledge up out of reach
const SLOW_TICK := 0.15
const HOLD_TIME := 2.0
const AIR_LIMIT := 8.0  # longer than any real fall here
const OUTSIDE_LIMIT := 1.5
const RESCUE_AGAIN := 4.0

const DISCOVER := {prayer = 16.0, fire = 16.0, wish = 10.0, artisan = 10.0, boss = 26.0}
const COMPASS := ["북", "북동", "동", "남동", "남", "남서", "서", "북서"]

# ui/lessons.gd teaches walking, climbing and carrying. Only the kick depends on placement.
const HINT_KICK := "모닥불을 사이에 두고 허수아비를 바라보며 {kick}. 불씨는 바라보는 쪽으로 날아갑니다."
const HINT_MISS := "빗나갔습니다. 나와 모닥불과 허수아비가 한 줄이 되게 서세요."
const HINT_FULL := "소원성취돌은 한 번에 하나만 듭니다."

const SAVE_FAILED := "탐험을 저장하지 못했습니다. 계속할 수는 있지만 게임을 끄면 저장되지 않은 진행은 사라집니다. 기도굴에서 기도하면 저장을 다시 시도합니다."


class Spot:
	var id := ""
	var kind := ""
	var label := ""
	var at := Vector3.ZERO  # where it is used; a dropped stone moves it
	var home := Vector3.ZERO
	var r := 2.5
	var raw: Dictionary = {}

	func is_near(p: Vector3, reach: float, tall := HEIGHT_REACH) -> bool:
		return absf(p.y - at.y) < tall and Vector2(p.x - at.x, p.z - at.z).length() < reach


## Set to "" before adding this node to the tree to run without a save.
## The user argument `-- --fresh` deletes the save and starts over.
var save_path := "user://stage1.save"
var state: Dictionary = {}

var data: Dictionary = {}
var terrain: Node3D
var dressing: Node3D
var points: Points
var player: CharacterBody3D
var hud: CanvasLayer

var _spots: Dictionary = {}  # id -> Spot
var _list: Array = []
var _start: Spot
var _altar: Spot
var _gate: Spot
var _edge := PackedVector2Array()
var _fog: Fog
var _fog_cell := Vector2i(-1, -1)

var _focus: Spot
var _fire: Spot  # the fire a kick would launch right now
var _tip: Spot  # last one-time tip shown, still readable on the spot
var _held: Spot  # focus when interact went down
var _hold := -INF
var _prompt := ["", ""]
var _hint := ""
var _say := ""
var _say_left := 0.0
var _opening := INF  # seconds until the goal is announced
var _slow := 0.0

var _anchor := Vector3.ZERO  # last footing inside the boundary
var _air := 0.0
var _outside := 0.0
var _since_rescue := RESCUE_AGAIN


func _ready() -> void:
	set_physics_process(false)
	if OS.get_cmdline_user_args().has("--fresh"):
		Save.erase(save_path)
	var source: GDScript = load("res://data/stage1.gd")
	data = source.get_data()
	_edge = data.edge

	terrain = _module("Terrain", "res://stage/terrain.gd") as Node3D
	terrain.build(data)
	dressing = _module("Dressing", "res://stage/dressing.gd") as Node3D
	dressing.build(data, terrain)
	_read_spots()
	points = Points.new()
	points.name = "Points"
	add_child(points)
	points.build(data, terrain)
	player = _module("Player", "res://player/player.gd") as CharacterBody3D
	player.setup(data, terrain)
	_make_state()
	hud = _module("HUD", "res://ui/hud.gd") as CanvasLayer
	hud.setup(data, terrain, state)

	hud.modal.connect(_on_modal)
	player.drew.connect(_drop)
	player.kicked.connect(_on_kicked)
	player.topped.connect(_on_topped)
	load_game()
	set_physics_process(true)


func _module(title: String, path: String) -> Node:
	var script: GDScript = load(path)
	var node: Node = script.new()
	node.name = title
	add_child(node)
	return node


func _read_spots() -> void:
	for raw: Dictionary in data.points:
		var s := Spot.new()
		s.id = raw.id
		s.kind = raw.kind
		s.label = raw.get("name", "")
		s.r = raw.get("r", 2.5)
		s.raw = raw
		var xf: Transform3D = terrain.place(raw)
		s.home = xf.origin
		match s.kind:
			"start":
				_start = s
			"boss":
				_gate = s
			"prayer":
				# Used at the plinth in front of the cave, not inside it.
				s.home = _on_ground(xf * Vector3(0.0, 0.0, 2.0))
				if raw.get("altar", false):
					_altar = s
		s.at = s.home
		_spots[s.id] = s
		_list.append(s)


func _make_state() -> void:
	_fog = Fog.new(data.bounds)
	state = {
		map = _map_at(_start.at),
		carried = "",
		checkpoint = "",
		pos = _start.at,
		facing = Vector2(0.0, 1.0),
		placed = [],
		dropped = {},  # wish id -> where it was put down
		found = {},
		done = {},
		fog = _fog.image,
		fog_rev = 0,
	}


# --- Saves and spawning ---


## True once progress is on disk. While `save_path` is "" it is false without an error.
func save_game() -> bool:
	return Save.write(save_path, state)


## What a toast may claim after a save: `kept` once it is on disk, `plain` while saving is turned off,
## and `plain` with a warning when the write failed. `state` keeps the progress, so any later save retries it.
func _save_text(saved: bool, kept: String, plain: String) -> String:
	if saved:
		return kept
	return plain if save_path == "" else (plain + "\n" + SAVE_FAILED).strip_edges()


func load_game() -> void:
	_restore(Save.read(save_path, data))


func reset_progress() -> void:
	Save.erase(save_path)
	_restore(Save.blank())


## New game, continue and start over all come through here. The HUD holds `state`, so it is edited in place.
func _restore(saved: Dictionary) -> void:
	for key: String in ["checkpoint", "carried", "placed", "dropped", "found", "done"]:
		state[key] = saved[key]
	_fog.restore(saved.fog)
	_fog_cell = Vector2i(-1, -1)
	state.fog_rev += 1
	_tip = null

	points.reset()
	for s: Spot in _list:
		if s.kind == "wish":
			s.at = state.dropped.get(s.id, s.home)
			if state.dropped.has(s.id):
				points.drop(s.id, s.at, false)
		elif s.kind == "fox" and state.done.has(s.id):
			points.hide_fox(s.id)
	var placed: Array = state.placed
	for level: int in placed.size():
		points.stack(placed[level], level, false)
	if state.carried != "":
		points.carry(state.carried, player.hand)
	points.light(state.checkpoint)
	points.open_gate(_gate_open())
	_spawn(_home())
	# Late enough that the HUD names the map first.
	_opening = 1.5 if state.checkpoint == "" else INF


## At a cave the player looks out over the valley, far enough ahead that the cairn stays behind the camera.
func _home() -> Transform3D:
	var s: Spot = _spots.get(state.checkpoint, _start)
	var xf: Transform3D = terrain.place(s.raw)
	if s.kind == "prayer":
		xf.origin = _on_ground(xf * Vector3(0.0, 0.0, 7.0))
	return xf


func _spawn(xf: Transform3D) -> void:
	player.spawn(xf)
	_anchor = xf.origin
	_air = 0.0
	_outside = 0.0
	state.pos = xf.origin
	state.map = _map_at(xf.origin)
	state.facing = Vector2(xf.basis.z.x, xf.basis.z.z).normalized()


# --- Every tick ---


func _physics_process(delta: float) -> void:
	_watch_fall(delta)
	var p: Vector3 = player.global_position
	var ahead: Vector3 = -player.global_basis.z
	state.pos = p
	state.facing = Vector2(ahead.x, ahead.z).normalized()
	var cell := _fog.cell(p)
	if cell != _fog_cell:
		_fog_cell = cell
		_reveal(p, FOG_WALK)
	if player.locked:
		return

	_aim_fire(p)
	_focus = _nearest(p)
	_poll(delta)
	_show_prompt()

	_opening -= delta
	if _opening <= 0.0:
		_opening = INF
		hud.toast("산군바위로 오르기", "봉우리 아래 바위문까지 가세요. 절벽 하나를 끝까지 오르고 모닥불로 허수아비를 기절시키면 문이 열립니다.")
	_say_left -= delta
	_slow -= delta
	if _slow <= 0.0:
		_slow = SLOW_TICK
		state.map = _map_at(p)
		_discover(p)
		_show_hint(_guide(p))


## Stays with the current map while it still holds, so names never flicker along a border.
func _map_at(p: Vector3) -> String:
	var here: String = state.get("map", "")
	var next := ""
	for m: Dictionary in data.maps:
		var poly: PackedVector2Array = m.poly
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), poly):
			if m.id == here:
				return here
			if next == "":
				next = m.id
	return next if next != "" else here


func _discover(p: Vector3) -> void:
	for s: Spot in _list:
		if not DISCOVER.has(s.kind) or state.found.has(s.id):
			continue
		if s.is_near(p, DISCOVER[s.kind], 12.0):
			state.found[s.id] = true
			if s.kind == "artisan":
				hud.toast(s.label, "장인은 아직 돌아오지 않았습니다.")


func _nearest(p: Vector3) -> Spot:
	if player.mode != "ground":
		return null
	var best: Spot = null
	var best_distance := INF
	for s: Spot in _list:
		if (s == _fire or s.is_near(p, s.r)) and _offer(s)[0] != "":
			var d := p.distance_squared_to(s.at)
			if d < best_distance:
				best = s
				best_distance = d
	return best


## What this marker offers right now, as [action, label]. An empty action means nothing.
func _offer(s: Spot) -> Array:
	match s.kind:
		"wish":
			if state.carried == "" and not state.placed.has(s.id):
				return ["interact", "소원성취돌 들기"]
		"prayer":
			if s == _altar and state.carried != "":
				return ["interact", "소원성취돌 쌓기"]
			return ["interact", "기도하기"]
		"fox":
			if not state.done.has(s.id):
				return ["interact", "꼬리 살피기"]
		"fire":
			if s == _fire:
				return ["kick", "모닥불 차기"]
		"boss":
			return ["interact", "바위문 들어가기" if _gate_open() else "바위문 살피기"]
		"start":
			if state.checkpoint != "":
				return ["interact", "길게 눌러 처음부터"]
	return ["", ""]


## A press uses the marker. Holding starts over at the start point, and frees a stuck player anywhere empty.
func _poll(delta: float) -> void:
	if Input.is_action_just_pressed("interact"):
		_held = _focus
		_hold = 0.0
		if _focus != null:
			_act(_focus)
		return
	var holdable := _held == null or _held.kind == "start"
	if not holdable or _focus != _held or not Input.is_action_pressed("interact"):
		_hold = -INF
		return
	_hold += delta
	if _hold > HOLD_TIME:
		_hold = -INF
		if _held != null:
			reset_progress()
		else:
			_return_stone()
			_spawn(_home())
			_tell("마지막 거점으로 돌아왔습니다.")
	elif _hold > 0.4:
		if _held != null:
			_tell("계속 누르면 저장을 지우고 처음부터 시작합니다.", 0.4)
		else:
			_tell("계속 누르면 마지막 거점으로 돌아갑니다.", 0.4)


func _act(s: Spot) -> void:
	match s.kind:
		"wish":
			_take(s)
		"prayer":
			if s == _altar and state.carried != "":
				_stack()
			else:
				var saved := _rest_at(s)
				hud.toast(s.label, _save_text(saved, "탐험을 저장했습니다. 다음에는 여기서 이어집니다.", "이곳이 마지막 거점입니다."))
		"fox":
			_follow_fox(s)
		"boss":
			_try_gate()


# --- Wish stones ---


func _take(s: Spot) -> void:
	state.carried = s.id
	state.dropped.erase(s.id)
	state.found[s.id] = true
	state.found[_altar.id] = true
	points.carry(s.id, player.hand)
	if not state.done.has("carried"):
		state.done["carried"] = true
		hud.toast(s.label, "기도굴 앞 기단에 쌓으세요. %s" % _bearing(_altar.at))


func _drop() -> void:
	var id: String = state.carried
	if id == "":
		return
	var s: Spot = _spots[id]
	s.at = player.safe_pos
	state.carried = ""
	state.dropped[id] = s.at
	points.drop(id, s.at)


## A stuck player may be holding the stone somewhere unreachable, so it goes back where it was found.
func _return_stone() -> void:
	var id: String = state.carried
	if id == "":
		return
	var s: Spot = _spots[id]
	s.at = s.home
	state.carried = ""
	points.drop(id, s.home, false)


func _stack() -> void:
	var id: String = state.carried
	var placed: Array = state.placed
	state.carried = ""
	placed.append(id)
	points.stack(id, placed.size() - 1, true)
	var saved := _rest_at(_altar)
	if placed.size() < Save.WISH_MAX:
		hud.toast("소원성취돌 %d / %d" % [placed.size(), Save.WISH_MAX],
				_save_text(saved, "기단에 올리고 탐험을 저장했습니다.", "기단에 올렸습니다."))
	else:
		hud.toast("다섯 층을 모두 쌓았습니다",
				_save_text(saved, "이 산의 소원성취돌을 전부 모으고 탐험을 저장했습니다.", "이 산의 소원성취돌을 전부 모았습니다."))


# --- Prayer caves, foxes, the gate ---


## True when the save reached the disk. The checkpoint holds for this session either way.
func _rest_at(s: Spot) -> bool:
	state.checkpoint = s.id
	state.found[s.id] = true
	points.light(s.id)
	return save_game()


func _follow_fox(s: Spot) -> void:
	state.done[s.id] = true
	state.found[s.id] = true
	var lines := PackedStringArray()
	var toward := s.at + Vector3.FORWARD
	for id: String in s.raw.reveals:
		var target: Spot = _spots[id]
		if lines.is_empty():
			toward = target.at
		state.found[id] = true
		_reveal(target.at, FOG_FOX)
		lines.append("%s, %s" % [target.label, _bearing(target.at)])
	points.flee(s.id, toward)
	hud.toast("억새여우가 지도에 표시한 곳", "\n".join(lines))


func _gate_open() -> bool:
	return state.done.has("climb") and state.done.has("stun")


func _try_gate() -> void:
	if not _gate_open():
		hud.toast("아직 열리지 않습니다", "\n".join(_missing()))
		return
	_drop()
	state.done["gate"] = true
	var text := ""
	if boss_requested.get_connections().is_empty():
		text = "여기서 보스전으로 이어집니다. 이 그레이박스는 여기까지입니다."
	text = _save_text(save_game(), text, text)  # with a listener, only a failed save leaves words here
	if text != "":
		hud.toast("산군전 입구", text)
	boss_requested.emit()


## What the gate still asks for, each with the nearest place to do it.
func _missing() -> PackedStringArray:
	var lines := PackedStringArray()
	if not state.done.has("climb"):
		var names := {}
		for cliff: Dictionary in data.cliffs:
			names[cliff.id] = cliff.get("name", "절벽")
		var walls: Array = []
		for ledge: Dictionary in terrain.ledges:
			if not ledge.top:
				var xf: Transform3D = ledge.xf
				walls.append([names[ledge.cliff], xf.origin])
		lines.append("절벽 하나를 끝까지 오르세요. %s" % _way_to(walls))
	if not state.done.has("stun"):
		var fires: Array = []
		for s: Spot in _list:
			if s.kind == "fire":
				state.found[s.id] = true
				fires.append([s.label, s.at])
		lines.append("모닥불로 허수아비를 기절시키세요. %s" % _way_to(fires))
	return lines


## One of the gate's two conditions. The second puts the gate on the map.
func _learn(key: String, title: String, body: String) -> void:
	if state.done.has(key):
		return
	state.done[key] = true
	points.open_gate(_gate_open())
	if _gate_open():
		state.found[_gate.id] = true
		body += "\n바위문이 열렸습니다. %s" % _bearing(_gate.at)
	hud.toast(title, body)


# --- Climbing and fires ---


func _on_topped(_cliff: String) -> void:
	_learn("climb", "첫 등반", "턱을 골라 절벽 꼭대기에 올랐습니다.")


func _on_kicked(pos: Vector3, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var fire := _fire_before(pos, flat)
	if fire == null:
		return
	var arc := _arc(fire, flat)
	points.launch(fire.id, arc, _on_landed.bind(arc[arc.size() - 1]))


func _on_landed(at: Vector3) -> void:
	var hits := _targets_at(at)
	for id: String in hits:
		points.stun(id)
	if not hits.is_empty():
		_learn("stun", "기절", "불씨에 맞은 적은 잠시 멈춥니다. 그 틈에 다가가세요.")
	elif not state.done.has("stun"):
		_tell(HINT_MISS)


func _targets_at(at: Vector3) -> PackedStringArray:
	var hits := PackedStringArray()
	for s: Spot in _list:
		if s.kind == "fire" and points.target(s.id).distance_to(at) < STUN_REACH:
			hits.append(s.id)
	return hits


func _fire_before(pos: Vector3, dir: Vector3) -> Spot:
	var best: Spot = null
	var best_distance := KICK_REACH
	for s: Spot in _list:
		if s.kind != "fire" or absf(pos.y - s.at.y) > HEIGHT_REACH or not points.is_lit(s.id):
			continue
		var to := Vector3(s.at.x - pos.x, 0.0, s.at.z - pos.z)
		var d := to.length()
		# A foot already in the embers has no meaningful direction to them.
		if d < best_distance and (d < 0.9 or to.dot(dir) > d * KICK_FACING):
			best = s
			best_distance = d
	return best


## Path of the kicked embers: to a target ahead if there is one, else to the ground that way.
func _arc(fire: Spot, dir: Vector3) -> PackedVector3Array:
	var from := fire.at + Vector3.UP * 0.5
	var to := _on_ground(from + dir * KICK_FLIGHT) + Vector3.UP * 0.2
	var limit := maxf(KICK_FLIGHT, _flat_distance(points.target(fire.id), fire.at)) + 1.0
	var best := KICK_ASSIST
	var aimed := false
	for s: Spot in _list:
		if s.kind != "fire":
			continue
		var mark := points.target(s.id)
		var way := Vector3(mark.x - fire.at.x, 0.0, mark.z - fire.at.z)
		var facing := way.normalized().dot(dir)
		if way.length() < limit and facing > best:
			best = facing
			to = mark
			aimed = true
	var peak := maxf(1.2, from.distance_to(to) * 0.18)
	var arc := PackedVector3Array()
	for i: int in KICK_STEPS + 1:
		var t := float(i) / KICK_STEPS
		var q := from.lerp(to, t) + Vector3.UP * (peak * 4.0 * t * (1.0 - t))
		var ground := _on_ground(q) + Vector3.UP * 0.2
		if not aimed and i > 0 and q.y < ground.y:
			arc.append(ground)
			break
		arc.append(q)
	return arc


func _aim_fire(p: Vector3) -> void:
	var facing: Vector2 = state.facing
	var dir := Vector3(facing.x, 0.0, facing.y)
	_fire = _fire_before(p, dir) if player.mode == "ground" else null
	if _fire == null:
		points.hide_aim()
		return
	var arc := _arc(_fire, dir)
	points.show_aim(arc, not _targets_at(arc[arc.size() - 1]).is_empty())


# --- Guidance ---


func _guide(p: Vector3) -> String:
	if _say_left > 0.0:
		return _say
	var text := ""
	for s: Spot in _list:
		match s.kind:
			"tip":
				if s.is_near(p, s.r, 6.0) and _is_fresh(s):
					return s.raw.text
			"wish":
				var loaded: bool = state.carried != "" and state.carried != s.id
				if loaded and not state.placed.has(s.id) and s.is_near(p, s.r):
					text = HINT_FULL
			"fire":
				if not state.done.has("stun") and s.is_near(p, 9.0):
					text = HINT_KICK
	return text


## Tips sharing a `once` value teach the same thing, so only the first one met speaks,
## and none do once `done` has that lesson.
func _is_fresh(s: Spot) -> bool:
	var once: String = s.raw.get("once", "")
	if once == "" or s == _tip:
		return true
	var key := "tip_" + once
	if state.done.has(once) or state.done.has(key):
		return false
	state.done[key] = true
	_tip = s
	return true


func _tell(text: String, time := 4.0) -> void:
	_say = text
	_say_left = time
	_slow = 0.0


func _show_hint(text: String) -> void:
	if text != _hint:
		_hint = text
		hud.hint(text)


func _show_prompt() -> void:
	var next: Array = _offer(_focus) if _focus != null else ["", ""]
	if next != _prompt:
		_prompt = next
		hud.prompt(next[0], next[1])


## Locking alone lets a dodge or a fall play out behind the screen, so the world stops too.
## The HUD always processes, which keeps its buttons working and lets it close the screen.
func _on_modal(open: bool) -> void:
	player.locked = open
	get_tree().paused = open


# --- Falls and fog ---


## Undoes a drop through the world, a fall that never lands, or a way past the boundary.
## A second one right after means the footing itself is bad, so the player goes back to the checkpoint.
func _watch_fall(delta: float) -> void:
	var p: Vector3 = player.global_position
	var falling: bool = player.mode == "air"
	var inside := Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), _edge)
	_since_rescue += delta
	_air = _air + delta if falling else 0.0
	_outside = 0.0 if inside else _outside + delta
	if inside and player.mode == "ground":
		_anchor = player.safe_pos
	var under := falling and p.y < _on_ground(p).y - 3.0 and not _has_floor(p)
	if not under and _air < AIR_LIMIT and _outside < OUTSIDE_LIMIT:
		return
	if _since_rescue < RESCUE_AGAIN:
		_spawn(_home())
	else:
		var facing: Vector2 = state.facing
		_spawn(Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), _anchor))
	_since_rescue = 0.0
	_tell("길을 벗어나 마지막으로 디딘 곳으로 돌아왔습니다.")


## Beside an overhang `terrain.height` answers for the rock above, so only a ray tells a jump from a hole.
func _has_floor(p: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.DOWN * 300.0, WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _reveal(at: Vector3, radius: float) -> void:
	if _fog.reveal(at, radius):
		state.fog_rev += 1


# --- Helpers ---


func _on_ground(p: Vector3) -> Vector3:
	var y: float = terrain.height(p.x, p.z)
	return Vector3(p.x, y, p.z)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Names the closest of `places`, given as [name, position], and which way it lies.
func _way_to(places: Array) -> String:
	var here: Vector3 = state.pos
	var best := INF
	var words := ""
	for place: Array in places:
		var at: Vector3 = place[1]
		if here.distance_to(at) < best:
			best = here.distance_to(at)
			words = "%s, %s" % [place[0], _bearing(at)]
	return words


func _bearing(to: Vector3) -> String:
	var here: Vector3 = state.pos
	var way := to - here
	var sector := posmod(roundi(atan2(way.x, -way.z) / (TAU / 8.0)), 8)
	return "%s쪽 %dm" % [COMPASS[sector], roundi(_flat_distance(to, here) / 10.0) * 10]
