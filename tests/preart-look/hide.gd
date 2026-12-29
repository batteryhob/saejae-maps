extends SceneTree
## beats의 hide를 실제 3인칭 카메라로 다시 본다. 읽기만 하고 맵, 실행 코드, 판정 기준은 바꾸지 않는다.
##   mark  데이터 표식 높이. tests/sight.gd의 눈높이와 observer를 그대로 되풀이한다
##   foot  같은 자리에 플레이어를 세우고 72틱 뒤 접지한 발에서 잰 눈높이와 기본 카메라(-8°)
##   up, down  그 자리에서 오른쪽 스틱을 끝까지 밀어 57.5°와 -65°까지 훑는 동안
##   path  길바닥 1 m 간격, 폭 전체에서 목표를 향한 기본 카메라. 어디서부터 드러나는지 찾는다. walk는 길 방향을 볼 때다
## 사용: godot --headless --fixed-fps 60 --path <사본> --script <이 파일> -- <맵> <출력.json> [<floor 또는 beat>=<목표> ...]
## beat를 주면 그 자리의 see도 같은 방법으로 잰다. 가림을 고칠 때 함께 지켜야 할 조망을 확인한다.

const Rig := preload("res://src/player/camera.gd")
const Ground := preload("res://src/geo/ground.gd")
const HEIGHTS := [1.0, 0.35, 2.0]  # 첫 값이 계약의 높이다. 2 m는 표식 자리에 몸이 설 때를 어림한다
const NEAR := 3.0  # docs/contracts.md 4절. 대상 3 m 앞까지 트이면 보인 것으로 센다

var map: Node3D
var actor: CharacterBody3D
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1280, 720)
	if args.size() < 2 or change_scene_to_file("res://maps/%s.tscn" % args[0]) != OK:
		quit(2)
		return
	await scene_changed
	map = current_scene
	if not map._open:
		await map.playable
	for portal: Node in map.props_of("portal"):
		portal.collision_layer = 0
	actor = map.player
	space = map.get_world_3d().direct_space_state
	var spare: Camera3D = Rig.new()
	root.add_child(spare)
	var hides := []
	var beats := {}
	for beat: Dictionary in map.data.beats:
		beats[beat.id] = beat
		for target: String in beat.hide:
			hides.append(await _probe(spare, beat, target))
	var paths := []
	var sees := []
	for pair: String in args.slice(2):
		var at := pair.get_slice("=", 0)
		if beats.has(at):
			sees.append(await _probe(spare, beats[at], pair.get_slice("=", 1)))
		else:
			paths.append(_path(spare, at, pair.get_slice("=", 1)))
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify({"map": args[0], "hides": hides, "sees": sees, "paths": paths}, " "))
	file.close()
	var count := func(key: String) -> int: return hides.filter(func(r: Dictionary) -> bool: return r[key].visible).size()
	print("HIDE %s total=%d mark=%d foot=%d up=%d down=%d off_floor=%d" % [args[0], hides.size(), count.call("mark"),
			count.call("foot"), count.call("up"), count.call("down"),
			hides.filter(func(r: Dictionary) -> bool: return not r.on_floor).size()])
	quit()


func _probe(spare: Camera3D, beat: Dictionary, target: String) -> Dictionary:
	var p: Vector3 = beat.pos
	var base: Vector3 = map.anchor(target)
	var yaw := atan2(p.x - base.x, p.z - base.z)
	spare.snap(yaw, p + Vector3.UP * 1.25)
	var row := {"label": beat.id + "-" + target, "mark_eye_gap": _gap(p + Vector3.UP * 1.6, base + Vector3.UP),
		"mark": _look(spare, base)}
	var floor_hit := _ray(p + Vector3.UP * 1.6, p + Vector3.DOWN * 4.0)
	var spot: Vector3 = floor_hit.get("position", p)
	row["floor_offset"] = snappedf(spot.y - p.y, 0.001)
	await _stand(spot, yaw, 72)
	var foot := actor.global_position
	row["foot_at"] = _xyz(foot)
	row["on_floor"] = actor.is_on_floor()
	row["foot_eye_gap"] = _gap(foot + Vector3.UP * 1.6, base + Vector3.UP)
	row["foot"] = _look(actor.camera, base)
	row["up"] = await _sweep(base, -1.0)
	await _stand(spot, yaw, 30)
	row["down"] = await _sweep(base, 1.0)
	return row


func _stand(spot: Vector3, yaw: float, ticks: int) -> void:
	actor.place(Transform3D(Basis(Vector3.UP, yaw), spot))
	for n: int in ticks:
		await physics_frame


func _sweep(base: Vector3, way: float) -> Dictionary:
	var seen := []
	_stick(way)
	for n: int in range(1, 61):
		await physics_frame
		if _look(actor.camera, base).visible:
			seen.append([n, snappedf(rad_to_deg(actor.camera.pitch), 0.1)])
	var last := _look(actor.camera, base)
	_stick(0.0)
	await physics_frame
	return {"visible": not seen.is_empty(), "ticks": seen.size(), "first": seen[0] if seen else [],
		"last": seen[-1] if seen else [], "end_pitch": last.pitch, "end_camera": last.camera, "end_gap": last.gap}


func _path(spare: Camera3D, floor_id: String, target: String) -> Dictionary:
	var base: Vector3 = map.anchor(target)
	var row: Dictionary = map.data.floors.filter(func(r: Dictionary) -> bool: return r.id == floor_id)[0]
	var steps: Array = Ground.trace(row.pts, 1.0)
	var out := []
	for n: int in steps.size() - 1:
		var s: PackedFloat32Array = steps[n]
		var way := Vector3(steps[n + 1][0] - s[0], 0.0, steps[n + 1][2] - s[2]).normalized()
		var tally := {"s": snappedf(s[3], 0.1), "x": snappedf(s[0], 0.1), "z": snappedf(s[2], 0.1),
			"turn": snappedf(rad_to_deg(way.signed_angle_to(Vector3(base.x - s[0], 0.0, base.z - s[2]), Vector3.UP)), 1.0),
			"spots": 0, "eye": 0, "camera": [0, 0, 0], "walk": 0}
		for k: int in range(-int(s[4]), int(s[5]) + 1):
			var over := Vector3(s[0], s[1], s[2]) + way.cross(Vector3.UP) * k
			var hit := _ray(over + Vector3.UP * 5.0, over + Vector3.DOWN * 4.0)
			if hit.is_empty():
				continue
			var foot: Vector3 = hit.position
			spare.snap(atan2(foot.x - base.x, foot.z - base.z), foot + Vector3.UP * 1.25)
			tally.spots += 1
			tally.eye += int(_gap(foot + Vector3.UP * 1.6, base + Vector3.UP) <= NEAR)
			for i: int in HEIGHTS.size():
				tally.camera[i] += int(_gap(spare.global_position, base + Vector3.UP * HEIGHTS[i]) <= NEAR)
			spare.snap(atan2(-way.x, -way.z), foot + Vector3.UP * 1.25)
			tally.walk += int(_look(spare, base).visible)
		out.append(tally)
	return {"floor": floor_id, "target": target, "steps": out}


func _look(cam: Camera3D, base: Vector3) -> Dictionary:
	var q := base + Vector3.UP
	var gaps := HEIGHTS.map(func(h: float) -> float: return _gap(cam.global_position, base + Vector3.UP * h))
	var framed := cam.is_position_in_frustum(q)
	var pixel := cam.unproject_position(q) if framed else Vector2.ZERO
	return {"visible": framed and gaps[0] <= NEAR, "in_frame": framed, "gap": gaps, "camera": _xyz(cam.global_position),
		"pitch": snappedf(rad_to_deg(cam.global_rotation.x), 0.1), "pixel": [roundi(pixel.x), roundi(pixel.y)],
		"d": snappedf(cam.global_position.distance_to(q), 0.1)}


func _stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_RIGHT_Y
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 막힌 데서 목표까지 남은 거리. 트였으면 0이다.
func _gap(from: Vector3, to: Vector3) -> float:
	var hit := _ray(from, to)
	return 0.0 if hit.is_empty() else snappedf(to.distance_to(hit.position), 0.01)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _xyz(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
