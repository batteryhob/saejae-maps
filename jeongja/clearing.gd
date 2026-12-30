extends Node
## 정자가 앉은 자리의 낮은 풀을 비운다. 조각의 그림(Skin) 바로 밑에 두면 풀을 심는 쪽이 찾아 묻는다(art/shared/footprint.gd).
## 난수를 다 쓴 뒤에 거르므로 다른 풀은 자리, 크기, 종류가 그대로다. 나무와 돌은 건드리지 않는다.

const Footprint = preload("res://art/shared/footprint.gd")
const HALF := Vector2(2.30, 2.05)  # 마루 밑. 주춧돌 바깥으로 0.05 m
const WALK := Vector2(1.05, 3.40)  # 계단의 반폭과 그 앞에서 풀이 발에 차이지 않는 곳까지의 z

var _frame: Transform3D
var _spot: Vector3


func _init(house: Node3D) -> void:
	name = "PavilionClearing"
	_frame = house.global_transform.affine_inverse()
	_spot = house.global_position


func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	if Footprint.near(tile, _spot, WALK.y + 1.0):
		Footprint.thin(tables, starts, removed, _covers, Footprint.FLOOR_PLANTS)


func _covers(root: Vector3) -> bool:
	var p := _frame * root
	var under := absf(p.x) < HALF.x and absf(p.z) < HALF.y
	var ahead := absf(p.x) < WALK.x and p.z > 0.0 and p.z < WALK.y
	return absf(p.y) <= 1.5 and (under or ahead)
