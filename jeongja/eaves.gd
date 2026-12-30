extends Node
## 처마 밑에는 비가 들지 않게 한다. 장마의 빗줄기(art/shared/season/monsoon/)는 마른 칸을 맵에 하나만 두고 기도굴에 쓴다.
## 카메라가 정자 가까이 있는 동안만 그 칸을 정자로 옮기고, 멀어지면 굴로 돌려준다.

const REACH := 60.0  # 가장 먼 빗줄기가 46 m다. G~I의 굴은 정자에서 200 m 넘게 떨어져 있다
const HALF := Vector3(2.75, 2.6, 2.35)  # 처마 끝보다 조금 안쪽

var _heart: Vector3
var _half: Vector3
var _lent := false
var _cave := {}  # 빗줄기의 재질 → 굴의 [가운데, 반 크기]


func _init(house: Node3D) -> void:
	name = "Eaves"
	var size := house.global_basis.get_scale().y
	var turn := house.global_basis.orthonormalized()
	_heart = house.global_position + Vector3.UP * 2.0 * size
	_half = (turn.x.abs() * HALF.x + turn.y.abs() * HALF.y + turn.z.abs() * HALF.z) * size


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	var rain := get_node_or_null(^"../Monsoon/Rain")
	if eye == null or rain == null:
		return
	var near := eye.global_position.distance_to(_heart) < REACH
	if near == _lent:
		return
	_lent = near
	for view: GeometryInstance3D in rain.get_children():
		var paint: ShaderMaterial = view.material_override
		if near:
			_cave[paint] = [paint.get_shader_parameter(&"cave"), paint.get_shader_parameter(&"cave_half")]
		paint.set_shader_parameter(&"cave", _heart if near else _cave[paint][0])
		paint.set_shader_parameter(&"cave_half", _half if near else _cave[paint][1])
