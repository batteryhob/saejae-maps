extends "pad.gd"
## 패드 재생 중에 세 가지를 남긴다. 지도 표식이 바뀐 틱, 표적이 화면에 들고 트인 틱, 이름 붙인 자리의 게임 화면.
## 사람, 카메라, 안개, 맵에는 쓰지 않는다. 화면은 이름 붙인 자리에서만 그리므로 재생의 틱과 자리는 화면 없이 돌린 것과 같다.
## live.py가 pad.gd, probe.gd와 한 폴더에 놓고 돌린다.

const Probe = preload("probe.gd")

var spots := []      # [{key, at}] 표적의 자리. 맵에 들 때마다 다시 읽는다
var spots_of := ""
var sheet: FileAccess
var pins_now := []
var taken := {}
var sight := PhysicsRayQueryParameters3D.new()


func _next_boundary() -> void:
	await process_frame


func _dispatch(c: Dictionary) -> void:
	await super(c)
	if not failure and c.has("view"):
		_capture(str(c.view))


func _note(event: String, data: Variant) -> void:
	super(event, data)
	if event != "climb" or failure or step < 0:
		return
	for check: Dictionary in config.steps[step].get("views", []):
		if check.has("name") and data.name == check.name and data.step_tick == check.tick:
			_capture(str(check.label))


func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or not last_frame.has("pos") or journey.get("traveling"):
		return
	_pins()
	_watch()
	if step < 0 or step >= config.steps.size():
		return
	for check: Dictionary in config.steps[step].get("views", []):
		if check.has("near") and not taken.has(check.label):
			var gap := Vector2(last_frame.pos[0] - check.near[0], last_frame.pos[2] - check.near[1])
			if gap.length() <= float(check.get("r", 0.6)):
				_capture(str(check.label))


## 표식이 늘거나 준 틱과 그때의 자리
func _pins() -> void:
	var ids := _pin_ids()
	if ids == pins_now:
		return
	_note("pins", {"on": ids.filter(func(i: String) -> bool: return i not in pins_now),
		"off": pins_now.filter(func(i: String) -> bool: return i not in ids), "pos": last_frame.pos, "floor": last_frame.floor})
	pins_now = ids


func _spots() -> void:
	spots_of = scene_id
	spots.clear()
	for spec: String in config.get("watch", {}).get(scene_id, []):
		var key := spec.get_slice("|", 0)
		var dy := spec.get_slice("|", 1).to_float() if spec.contains("|") else 0.6
		spots.append({"key": key, "at": Probe.position(world, key) + Vector3.UP * dy})
	_note("watch", spots.map(func(s: Dictionary) -> Array: return [s.key, _xyz(s.at)]))


## 표적마다 0 가림, 1 화면 안이지만 가림, 2 트였지만 화면 밖, 3 화면 안에 들고 트임
func _watch() -> void:
	if spots_of != scene_id:
		_spots()
	var cam := root.get_camera_3d()
	if not cam or cam != actor.get("camera"):
		return
	if not sheet:
		sheet = FileAccess.open(out.path_join("watch.jsonl"), FileAccess.WRITE)
	var space := cam.get_world_3d().direct_space_state
	var code := ""
	sight.collision_mask = 1
	sight.from = cam.global_position
	for spot: Dictionary in spots:
		sight.to = spot.at
		var clear := space.intersect_ray(sight).is_empty()
		var framed := cam.is_position_in_frustum(spot.at)
		code += str((2 if clear else 0) + (1 if framed else 0))
	sheet.store_line(JSON.stringify({"t": tick, "m": scene_id, "c": _xyz(cam.global_position),
		"yaw": rad_to_deg(cam.global_rotation.y), "pitch": rad_to_deg(cam.global_rotation.x), "s": code}))


func _capture(label: String) -> void:
	taken[label] = true
	var cam := root.get_camera_3d()
	if not cam or not is_instance_valid(actor) or cam != actor.get("camera") or not label.is_valid_filename():
		_fail("Wrong gameplay camera " + label)
		return
	var atlas: Control = world.get_node("Hud").get("_atlas")
	var pins := {}
	for p: Dictionary in atlas.get("_pins"):
		pins[p.id] = {"kind": p.kind, "pos": _xyz(p.pos)}
	var info: Dictionary = Probe.observe(world, cam, config.get("watch", {}).get(scene_id, []))
	info.merge({"label": label, "field": scene_id, "frame": last_frame, "actor": _xyz(actor.global_position),
		"pins": pins, "full": bool(atlas.get("full")), "tick": tick, "step": step})
	if DisplayServer.get_name() != "headless" and not Probe.render_view(root, out.path_join(label + ".png")):
		_fail("Render failed " + label)
		return
	_note("view", info)


func _finish() -> void:
	if sheet:
		sheet.close()
	super()
