extends "res://tests/spring/qa-eye/sight.gd"
## 시선 계약을 그대로 유지한다. 기본 각도에서 놓친 대상만 같은 자리·같은 방위로 세로 시점을 움직여 본다.
## 정지한 카메라를 대상으로 look/follow를 60 Hz로 계산한다. 실제 등장인물과 수관의 픽셀 가림은 따로 본다.

const DT := 1.0 / 60.0
const STEPS := 46


func observe(beat: Dictionary, role: String, target: String):
	super.observe(beat, role, target)
	var row: Dictionary = records.back()
	if role != "see" or (row.in_frame and row.observer.clear):
		return
	var q: Vector3 = level.anchor(target) + Vector3.UP
	var chest: Vector3 = beat.pos + Vector3.UP * 1.25
	var yaw := atan2(chest.x - q.x, chest.z - q.z)
	row["vertical"] = {}
	for action: StringName in [&"look_up", &"look_down"]:
		cam.snap(yaw, chest)
		var first := -1
		var longest := 0
		var chain := 0
		var pitch := 0.0
		Input.action_press(action)
		for tick: int in range(1, STEPS + 1):
			cam.look(DT)
			cam.follow(DT, chest, Vector3.ZERO, false)
			if cam.is_position_in_frustum(q) and ray_info(cam.global_position, q).clear:
				chain += 1
				longest = maxi(chain, longest)
				if first < 0:
					first = tick
					pitch = rad_to_deg(cam.pitch)
			else:
				chain = 0
		Input.action_release(action)
		row.vertical[action] = {"first_tick": first, "first_pitch_deg": pitch if first >= 0 else null, "longest": longest}
