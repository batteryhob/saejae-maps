extends Node
## 정자가 앉은 자리의 낮은 풀을 비운다. 땅의 그림(Skin) 바로 밑에 두면 풀을 심는 쪽이 찾아 묻는다(art/shared/footprint.gd).
## 난수를 다 쓴 뒤에 거르므로 다른 풀은 자리, 크기, 종류가 그대로다. 나무와 돌은 건드리지 않는다.

const LOW := ["grass", "silver", "reed", "fern", "clubmat", "rockfern", "azalea", "rhodo", "hosta", "daylily", "flower", "yellow", "berry"]
const HALF := Vector2(2.30, 2.05)  # 마루 밑. 주춧돌 바깥으로 0.05 m
const WALK := Vector2(1.05, 3.40)  # 계단의 반폭과 그 앞에서 풀이 발에 차이지 않는 곳까지의 z

var _frame: Transform3D
var _spot: Vector2


func _init(house: Node3D) -> void:
	name = "PavilionClearing"
	_frame = house.global_transform.affine_inverse()
	_spot = Vector2(house.global_position.x, house.global_position.z)


func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	if tile.has_area() and not tile.grow(WALK.y + 1.0).has_point(_spot):
		return
	for key: String in tables.keys():
		var kind := key.get_slice("_", 0)
		if kind not in LOW:
			continue
		var poses: Array = tables[key]
		for i in range(poses.size() - 1, -1, -1):
			var p: Vector3 = _frame * (poses[i] as Transform3D).origin
			var under := absf(p.x) < HALF.x and absf(p.z) < HALF.y
			var ahead := absf(p.x) < WALK.x and p.z > 0.0 and p.z < WALK.y
			if absf(p.y) > 1.5 or not (under or ahead):
				continue
			poses.remove_at(i)
			removed[kind] = removed.get(kind, 0) + 1
			if i < starts.get(key, 0):  # 가까이와 중경이 함께 쓰는 앞부분의 개수도 줄인다
				starts[key] -= 1
		if poses.is_empty():
			tables.erase(key)
			starts.erase(key)
