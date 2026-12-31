extends RefCounted
## 관문 너머의 길은 보이되, 탐험 구역에서 맵 끝으로 걸어나가지 않게 한다.
## 출구 신호보다 뒤에 두고 지형/카메라가 읽지 않는 플레이어 전용 경계층을 쓴다.
const FRONT := {"c": 11.0, "f": 20.0, "i": 20.0, "l": 11.5, "o": 16.0}
const SIZE := Vector3(36, 20, 3)


static func seat(key: String, row: Dictionary) -> Transform3D:
	var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(row.yaw)), row.pos)
	return frame.translated_local(Vector3(0, 0, -FRONT[key] - SIZE.z * 0.5))


static func install(stage: Node3D, key: String, row: Dictionary) -> void:
	if not FRONT.has(key):
		return
	var body := StaticBody3D.new()
	body.name = "PassBoundary"
	body.transform = seat(key, row)
	body.collision_layer = 16
	body.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = SIZE
	var solid := CollisionShape3D.new()
	solid.shape = box
	body.add_child(solid)
	stage.add_child(body)
