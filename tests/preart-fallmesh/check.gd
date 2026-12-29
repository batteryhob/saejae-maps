extends SceneTree
## 회색 검수용 낙수 면을 실제 벽의 충돌과 견준다. 화면은 필요 없다.
## godot --headless --path . --script res://tests/preart-fallmesh/check.gd -- a d g h i
## 물줄기가 벼랑 끝 아래에서 도로 좁아지거나 벽이 낙수 면을 뚫으면 종료값이 1이다.
## 점이 벽 앞에 있는지만 보면 점 사이로 나온 바위를 놓친다. 그래서 이웃한 점을 잇는 변마다 벽을 만나는지 본다.

const Blockout := preload("res://src/view/water_blockout.gd")
const Water := preload("res://src/geo/water.gd")
const LIP := 0.75  # 벼랑 끝의 둥근 머리. 윗물이 넘어오는 띠는 바위에 얹히므로 재지 않는다
const KEEP := 0.98  # 물줄기가 설계 폭에서 차지하는 몫이 위에서 가장 컸던 몫의 이만큼 아래로 줄지 않는다


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var failed := OS.get_cmdline_user_args().is_empty()
	for id: String in OS.get_cmdline_user_args():
		change_scene_to_file("res://maps/%s.tscn" % id)
		await scene_changed
		if not current_scene._open:
			await current_scene.playable
		var water := Water.of(current_scene)
		for fall: Dictionary in water.falls():
			if fall["wall"] != "":
				failed = not _measure(current_scene, water, fall) or failed
	quit(1 if failed else 0)


func _measure(map: Node3D, water: RefCounted, fall: Dictionary) -> bool:
	var maker := Blockout.new()
	maker._drop(map, water, fall)
	var dots: PackedVector3Array = maker._verts
	var count := Blockout.COLUMNS + 1
	var rows := dots.size() / count
	var wall: RefCounted = map.walls[fall["wall"]]
	var half: float = fall["width"] * 0.5
	var most := 0.0
	var ratio := 1.0
	var pierced := PackedVector3Array()
	for n: int in range(2, rows - 1):  # 앞의 두 줄은 윗물길의 끝과 벼랑 끝, 마지막은 소에 닿는 줄이다
		var y := dots[n * count].y
		# 벽이 굽거나 요철이 있으면 폭이 같아도 양 끝 사이의 거리는 높이마다 다르다. 같은 높이의 설계 폭과 견준다
		var full: float = wall.point(fall["axis"] - half, y).distance_to(wall.point(fall["axis"] + half, y))
		var share := dots[n * count].distance_to(dots[n * count + count - 1]) / full
		most = maxf(most, share)
		ratio = minf(ratio, share / most)
		if n == rows - 2 or y > fall["line"][1]["pos"].y - LIP:
			continue
		for j: int in count:
			var a := n * count + j
			for b: int in ([a + 1, a + count, a + count + 1] if j < count - 1 else [a + count]):
				var hit := map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(dots[a], dots[b]))
				if not hit.is_empty() and hit["collider"].get_meta("id", "") == fall["wall"]:
					pierced.append(hit["position"])
	var good := pierced.is_empty() and ratio >= KEEP
	print("FALL %s %s 설계 폭 %.2f m, 도로 좁아진 비율 %.3f, 벽이 뚫은 변 %d%s" % [
			fall["id"], "통과" if good else "실패", fall["width"], ratio, pierced.size(), "" if pierced.is_empty() else " 첫 자리 %s" % pierced[0]])
	return good
