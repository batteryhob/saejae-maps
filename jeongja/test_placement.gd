extends SceneTree
## godot --headless --path . --script res://jeongja/test_placement.gd [-- i j l]
## 검수 장면을 직접 열어도 보류한 맵에는 정자나 고정 카메라가 남지 않아야 한다.

const Overlook = preload("res://jeongja/overlook.gd")
const GateReview = preload("res://gwan/review/camera.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if Overlook.MAPS != "abcdefghi" or GateReview.MAPS != ["f", "i"]:
		push_error("검수 목록에 보류 구간이 포함되거나 기존 구간이 빠짐")
		quit(1)
		return
	var cases := OS.get_cmdline_user_args()
	if cases.is_empty():
		cases = PackedStringArray(["i", "j", "k", "l", "m", "n", "o"])
	for key: String in cases:
		if change_scene_to_file("res://jeongja/maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		await Signal(current_scene, &"playable")
		for i in 8:
			await process_frame
		var placement := current_scene.get_node("PavilionSite")
		var enabled := key in "abcdefghi"
		if placement.key != key or is_instance_valid(placement.house) != enabled:
			push_error("정자 배치 범위 오류 " + key)
			quit(1)
			return
		if current_scene.has_node("Review") != enabled or current_scene.player.visible == enabled:
			push_error("검수 시점 또는 플레이어 표시 오류 " + key)
			quit(1)
			return
		print("[jeongja] PASS ", key, " installed=", enabled)
	quit(0)
