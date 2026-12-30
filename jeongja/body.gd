extends StaticBody3D
## 정자의 충돌. 마루와 계단을 딛고 기둥과 난간에 막히며, 지붕은 카메라가 뚫지 않게 막는다. 잡고 오를 수는 없다.
## 치수는 jeongja.glb를 잰 값(m)이다. 물리 물체에는 배율을 걸 수 없어 정자의 배율을 치수에 곱한다.

const FLOOR := 0.76
const BURY := 0.6  # 고르지 않은 땅에서 마루 밑과 계단 끝이 뜨지 않게 묻는 깊이
const STAIR := Vector3(0.84, 1.86, 0.67)  # 반폭, 마루 끝의 z, 디딤코를 이은 기울기(34도). 바닥 한계 40도 안이다
const POSTS := [Vector2(-2.05, -1.75), Vector2(-2.05, 0.0), Vector2(-2.05, 1.75), Vector2(2.05, -1.75), Vector2(2.05, 0.0), Vector2(2.05, 1.75)]


func _init() -> void:
	name = "Body"
	top_level = true
	collision_layer = 1
	collision_mask = 0


## 정자와 같은 자리에 선다. 정자가 트리에 들어간 뒤에 부른다.
func stand(house: Node3D) -> void:
	var k := house.global_basis.get_scale().y
	house.add_child(self)
	global_transform = Transform3D(house.global_basis.orthonormalized(), house.global_position)
	_box(Vector3(-2.11, -BURY, -1.86) * k, Vector3(2.11, FLOOR, 1.86) * k)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(2.05 * side - 0.05, FLOOR, -1.75) * k, Vector3(2.05 * side + 0.05, 1.19, 1.75) * k)
	_box(Vector3(-2.05, FLOOR, -1.80) * k, Vector3(2.05, 1.19, -1.70) * k)
	for post: Vector2 in POSTS:
		var pole := CylinderShape3D.new()
		pole.radius = 0.13 * k
		pole.height = (2.94 - FLOOR) * k
		_hold(pole, Vector3(post.x, (2.94 + FLOOR) * 0.5, post.y) * k)
	var toe := STAIR.y + (FLOOR + BURY) / STAIR.z
	var ramp := PackedVector3Array()
	var roof := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for spot: Vector2 in [Vector2(FLOOR, STAIR.y), Vector2(-BURY, STAIR.y), Vector2(-BURY, toe)]:
			ramp.append(Vector3(STAIR.x * side, spot.x, spot.y) * k)
		roof.append(Vector3(1.95 * side, 5.2, 0.0) * k)
		for end: float in [-1.0, 1.0]:
			roof.append(Vector3(2.3 * side, 3.02, 1.95 * end) * k)
			roof.append(Vector3(3.32 * side, 3.24, 2.88 * end) * k)
			roof.append(Vector3(3.40 * side, 3.70, 2.96 * end) * k)
			roof.append(Vector3(1.75 * side, 4.35, 1.35 * end) * k)
	for points: PackedVector3Array in [ramp, roof]:
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		_hold(hull, Vector3.ZERO)


func _box(from: Vector3, to: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = to - from
	_hold(box, (from + to) * 0.5)


func _hold(shape: Shape3D, at: Vector3) -> void:
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = at
	add_child(holder)
