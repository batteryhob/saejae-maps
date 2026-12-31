extends "res://seokdeung/avenue.gd"
## 홍예다리 양 끝에 한 쌍씩 세운 석등. A·B·F와 K 서쪽이 함께 쓴다. 조각, 화강암 안료와 먹은 관문 앞 석등과 같다.

# 다리 한가운데에서 잰 자리. x는 다리를 따라(m), z는 가로질러(m), y는 불집의 창이 도는 각(°)이다. 높이는 땅에서 얻는다.
# 기존 End1·End2의 들목을 유지한다. 맞은편 짝은 각각 End3·End4다.
@export var spots: PackedVector3Array


func _ready() -> void:
	var bridge := get_parent() as Node3D
	var piece := bridge.get_parent()
	if not piece.is_in_group(&"piece"):
		return  # 다리만 따로 검수할 때는 디딜 땅이 없다.
	await bridge.ready  # 다리가 제 돌을 앉히고 칠한 뒤에 세워 다리의 재질과 섞이지 않게 한다.
	# 다리는 길의 경사만큼 기울어 있다. 석등은 그 기울기를 벗고 곧게 선다.
	var across := bridge.global_basis.z.normalized()
	global_basis = Basis(Vector3.UP.cross(across), Vector3.UP, across)
	var level := piece.get_parent().get_parent()
	for i in spots.size():
		var spot := spots[i]
		_stand("End%d" % (i + 1), Vector2(spot.x, spot.z), level, deg_to_rad(spot.y), false)
