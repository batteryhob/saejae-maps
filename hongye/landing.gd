extends Node
## 물가까지 내려온 자락의 돌을 뚫고 나올 낮은 풀을 비운다. 다리 장면(Skin) 바로 밑에 두면 풀을 심는 쪽이 찾아 묻는다(art/shared/footprint.gd).
## 난수를 다 쓴 뒤에 거르므로 다른 풀은 자리, 크기, 종류가 그대로다.

const Footprint := preload("res://art/shared/footprint.gd")
const HIGH := 1.6  # 풀 위로 돌을 찾는 높이(m). 자락의 가장 높은 돌이 땅에서 1.5 m다

var _stones: Array[TriangleMesh] = []

@onready var _masonry := $"../Masonry" as Node3D


func _ready() -> void:
	for part: MeshInstance3D in _masonry.find_children("*", "MeshInstance3D"):
		_stones.append(part.mesh.generate_triangle_mesh())


func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	if Footprint.near(tile, _masonry.global_position, 9.0):  # 다리 가운데에서 자락 끝까지 8.1 m
		Footprint.thin(tables, starts, removed, _covers, Footprint.FLOOR_PLANTS)


func _covers(root: Vector3) -> bool:
	var at := _masonry.to_local(root)
	return _stones.any(func(stones: TriangleMesh) -> bool:
		return not stones.intersect_segment(at, at + Vector3.UP * HIGH).is_empty())
