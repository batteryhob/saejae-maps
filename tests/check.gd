extends SceneTree
## Fast headless checks on the stage data, the save format and the pad layout.
##   godot --headless --path . --script res://tests/check.gd
## Exits 0 when everything holds and 1 otherwise. Loads no scene and never opens the player's save.

const Controls := preload("res://player/controls.gd")
const Fog := preload("res://game/fog.gd")
const Save := preload("res://game/save.gd")

const STAGE := "res://data/stage1.gd"
const MAPS := ["m1", "m2", "m3"]
const WALLS := ["K1", "K2", "K3", "K4", "K5", "K6"]
const COUNTS := {"start": 1, "boss": 1, "wish": 4}
const SECRETS := ["wish", "prayer", "artisan"]  # kinds a fox may lead to
const NO_IDS := ["land", "props"]  # lists nothing refers into
const SLACK := 0.001  # placement is stored as 32-bit floats
# Clockwise from the left: the button and the one action it may do.
const FACE := {"left": [JOY_BUTTON_X, "attack"], "top": [JOY_BUTTON_Y, "jump"],
		"right": [JOY_BUTTON_B, "dodge"], "bottom": [JOY_BUTTON_A, "kick"]}

var _data: Dictionary = {}
var _passed := 0
var _failed := 0


func _initialize() -> void:
	# A script error only ends the step it happens in, so each step answers true once it finishes.
	for step: Callable in [_read, _ids, _maps, _walls, _points, _saves, _pads]:
		var finished: Variant = step.call()
		if not finished:
			_check(false, "%s stopped on a script error" % [step.get_method()])
	print("VERDICT %s, %d passed, %d failed" % ["FAIL" if _failed > 0 else "PASS", _passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(good: bool, label: String) -> void:
	print("PASS " if good else "FAIL ", label)
	_passed += int(good)
	_failed += int(not good)


func _read() -> bool:
	var source: GDScript = load(STAGE)
	_data = source.get_data()
	return true


## Saves, foxes and the map refer to things by id, so an id names one thing across every list.
func _ids() -> bool:
	var seen: Dictionary = {}
	var bad := PackedStringArray()
	for list: String in _data:
		if not _data[list] is Array or NO_IDS.has(list):
			continue
		for item: Dictionary in _data[list]:
			var id: Variant = item.get("id")
			if not id is String or id == "" or seen.has(id):
				bad.append("%s %s" % [list, id])
			seen[id] = true
	_check(bad.is_empty(), "%d ids, each used once" % [seen.size()] if bad.is_empty() else "ids empty or reused: " + ", ".join(bad))
	return true


func _maps() -> bool:
	var ids: Array = []
	for region: Dictionary in _data["maps"]:
		var outline: PackedVector2Array = region["poly"]
		_check(region["name"] != "" and outline.size() > 2, "%s has a name and an outline" % [region["id"]])
		ids.append(region["id"])
	ids.sort()
	_check(ids == MAPS, "three maps, m1 to m3")
	return true


func _walls() -> bool:
	var rules: Dictionary = _data["rules"]
	var up: float = rules["reach_up"] + SLACK
	var side: float = rules["reach_side"] + SLACK
	var ids: Array = []
	for cliff: Dictionary in _data["cliffs"]:
		var ledges: PackedVector4Array = cliff.get("ledges", PackedVector4Array())
		if ledges.is_empty():
			continue  # scenery, not a climb
		_check(_climbs(cliff, ledges, up, side), "%s climbs from its foot to its lip" % [cliff["id"]])
		ids.append(cliff["id"])
	ids.sort()
	_check(ids == WALLS, "six climbing walls, K1 to K6")
	return true


## Upward hops only, as the contract derives them: a lip at most reach_up higher, ledge edges at
## most reach_side apart. The ground and the wall's own lip run its whole length.
func _climbs(cliff: Dictionary, packed: PackedVector4Array, up: float, side: float) -> bool:
	var ledges: Array = Array(packed)
	ledges.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.y < b.y)
	var held: Array = []  # ledges reached, lowest first
	for to: Vector4 in ledges:
		var ok := to.y - _wall_y(cliff, to.x, false) <= up
		for from: Vector4 in held:
			var gap := absf(to.x - from.x) - (to.z + from.z) * 0.5
			ok = ok or (to.y > from.y and to.y - from.y <= up and gap <= side)
		if ok and _wall_y(cliff, to.x, true) - to.y <= up:
			return true
		if ok:
			held.append(to)
	return false


## Ground or lip height `u` metres along the foot, measured flat as stage/terrain_cliff.gd does.
func _wall_y(cliff: Dictionary, u: float, lip: bool) -> float:
	var foot: PackedVector3Array = cliff["foot"]
	var top: PackedFloat32Array = cliff["top"]
	var left := u
	for i: int in foot.size() - 1:
		var run := Vector2(foot[i + 1].x - foot[i].x, foot[i + 1].z - foot[i].z).length()
		if left <= run or i == foot.size() - 2:
			var t := clampf(left / maxf(run, 0.001), 0.0, 1.0)
			return lerpf(top[i], top[i + 1], t) if lip else lerpf(foot[i].y, foot[i + 1].y, t)
		left -= run
	return INF


func _points() -> bool:
	var kinds: Dictionary = {}
	var altars := 0
	for point: Dictionary in _data["points"]:
		kinds[point["id"]] = point["kind"]
		if point["kind"] == "prayer" and point.get("altar", false):
			altars += 1
	_check(altars == 1, "one altar, at a prayer cave")
	for kind: String in COUNTS:
		_check(kinds.values().count(kind) == COUNTS[kind], "%s points: %d" % [kind, COUNTS[kind]])
	for point: Dictionary in _data["points"]:
		if point["kind"] != "fox":
			continue
		var reveals: Array = point.get("reveals", [])
		var sound := not reveals.is_empty()
		for id: String in reveals:
			sound = sound and SECRETS.has(kinds.get(id, ""))
		_check(sound, "%s leads to a wish, a prayer cave or the artisan" % [point["id"]])
	return true


## A round trip through a file of its own in user://, filled with ids from the real stage.
func _saves() -> bool:
	var path: String = "user://check-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()]
	var bounds: Rect2 = _data["bounds"]
	var fog := Fog.new(bounds)
	_check(fog.reveal(Vector3(bounds.get_center().x, 0.0, bounds.get_center().y), 40.0), "walking lifts the fog")
	var ids: Dictionary = {"wish": [], "prayer": []}
	for point: Dictionary in _data["points"]:
		if ids.has(point["kind"]):
			ids[point["kind"]].append(point["id"])
	var wishes: Array = ids["wish"]
	var cave: String = ids["prayer"][0]
	var state := {
		checkpoint = cave, carried = wishes[0], placed = [wishes[1], wishes[2]],
		dropped = {wishes[3]: Vector3(1.5, 2.25, -3.0)}, found = {cave: true},
		done = {"climb": true}, fog = fog.image,
	}
	var wrote: bool = Save.write(path, state)
	var back: Dictionary = Save.read(path, _data)
	Save.erase(path)
	_check(wrote and not FileAccess.file_exists(path), "a save is written, then erased")
	for key: String in ["checkpoint", "carried", "placed", "dropped", "found", "done"]:
		_check(back[key] == state[key], "the save keeps %s" % [key])
	var redrawn := Fog.new(bounds)
	redrawn.restore(back["fog"])
	_check(redrawn.image.get_data() == fog.image.get_data(), "the save keeps the fog")
	_check(Save.read(path, _data) == Save.blank(), "with no file the game starts blank")
	return true


func _pads() -> bool:
	Controls.register()
	for side: String in FACE:
		var button: JoyButton = FACE[side][0]
		var action: String = FACE[side][1]
		var press := InputEventJoypadButton.new()
		press.button_index = button
		press.pressed = true
		var fired: Array = []
		for known: String in Controls.KEYS:
			if InputMap.event_is_action(press, known):
				fired.append(known)
		_check(fired == [action], "the %s face button does only %s" % [side, action])
	return true
