extends "../spring/qa-travel/pad.gd"
## 입력 계획을 패드로 그대로 재생하며 틱마다 게임 카메라의 팔 길이와 정한 자리들이 화면에 들었는지를 적는다. watch.py가 부른다.
## 자리마다 0은 화면 밖, 1은 화면 안이지만 땅이나 벽, 바위에 가림, 2는 보임이다. 수풀과 HUD는 보지 않는다.
##
## 단계에 eye가 있으면 걷는 동안 오른쪽 스틱도 민다. ahead는 가는 쪽, back은 지나온 쪽으로 시점을 돌린다. 몸이 가는 자리는 그대로다.

const CHEST_UP := 1.25
const NEAR_ENOUGH := 0.7  # 자리 앞 이만큼에서 맞으면 그 자리의 땅이다
const EYE_FULL := deg_to_rad(30.0)  # 이보다 많이 틀어졌으면 스틱을 끝까지 민다
const EYE_LEAST := 0.4  # 스틱의 죽은 구간을 넘는 세기

var sheet: FileAccess
var goals := []
var line := PhysicsRayQueryParameters3D.new()


func _initialize() -> void:
	root.set_deferred("size", Vector2i(1280, 720))
	goals = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("WATCH")))
	line.collision_mask = int(OS.get_environment("WATCH_MASK")) if OS.has_environment("WATCH_MASK") else 1  # 65는 grove.py가 세운 나무와 바위도 센다
	super()


func _next_boundary() -> void:  # 표본에서만 그리므로 그리기가 끝나기를 기다리지 않는다
	await process_frame


func _actions(direction: Vector2, run: bool) -> Dictionary:
	var out_ := super(direction, run)
	var eye: String = config.steps[step].get("eye", "")
	if eye.is_empty() or direction == Vector2.ZERO:
		return out_
	var way := atan2(-direction.x, -direction.y) + (PI if eye == "back" else 0.0)
	var off := angle_difference(root.get_camera_3d().global_rotation.y, way)
	if absf(off) > deg_to_rad(4.0):
		out_["look_left" if off > 0.0 else "look_right"] = clampf(absf(off) / EYE_FULL, EYE_LEAST, 1.0)
	return out_


func _dispatch(c: Dictionary) -> void:
	await super(c)  # 화면이 있으면 spring.gd가 표본마다 PNG를 남긴다
	if failure or not c.has("sample"):
		return
	var cam := root.get_camera_3d()
	_note("shot", {"name": c.sample, "file": "%04d-%s.png" % [step, str(c.sample).validate_filename()], "distance_m": travel_m,
		"camera": _xyz(cam.global_position), "yaw_deg": rad_to_deg(cam.global_rotation.y), "pitch_deg": rad_to_deg(cam.global_rotation.x), "fov": cam.fov,
		"pos": last_frame.pos})


func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or paused or not last_frame.has("pos") or journey.get("traveling"):
		return
	var cam := root.get_camera_3d()
	if not cam or not is_instance_valid(actor):
		return
	if not sheet:
		sheet = FileAccess.open(out + "/watch.jsonl", FileAccess.WRITE)
	var eye := cam.global_position
	var page := root.get_visible_rect()
	line.exclude = [actor.get_rid()]
	var seen := []
	for g: Array in goals:
		var at := Vector3(g[0], g[1], g[2])
		if cam.is_position_behind(at) or not page.has_point(cam.unproject_position(at)):
			seen.append(0)
			continue
		line.from = eye
		line.to = at
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(line)
		seen.append(2 if hit.is_empty() or at.distance_to(hit.position) <= NEAR_ENOUGH else 1)
	sheet.store_line(JSON.stringify([tick, snappedf(eye.distance_to(actor.global_position + Vector3.UP * CHEST_UP), 0.001),
		snappedf(eye.x, 0.01), snappedf(eye.y, 0.01), snappedf(eye.z, 0.01), snappedf(rad_to_deg(cam.global_rotation.y), 0.01),
		snappedf(rad_to_deg(cam.global_rotation.x), 0.01), snappedf(cam.fov, 0.1), seen]))
	sheet.flush()
