extends Node3D
## 굴 앞의 넓적한 서낭돌. 이 스테이지에서 쌓은 수만큼만 올린다.
const Wish = preload("res://seonghwang/stone.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const BASE = preload("res://art/d/stone/slab_0.res")
const STONE = preload("res://art/d/stone/stone.tres")
# 물돌 모양, 폭, 높이, 회전각
const LAYERS := [
	Vector4(1, 0.77, 0.26, 13),
	Vector4(0, 0.61, 0.24, -23),
	Vector4(2, 0.48, 0.21, 32),
	Vector4(0, 0.39, 0.18, 5),
]


func _ready() -> void:
	var base := MeshInstance3D.new()
	base.name = "Seonang"
	base.mesh = BASE
	base.scale = Vector3(1.51, 1.68, 1.68)
	var stone := STONE.duplicate() as ShaderMaterial
	Ink.new().back(stone)
	base.material_override = stone
	add_child(base)
	var stack := Node3D.new()
	stack.name = "Stones"
	add_child(stack)
	var top := 0.41
	for layer: Vector4 in LAYERS:
		var rock := Wish.pebble(int(layer.x), layer.y, layer.z)
		rock.name = "Wish%d" % (stack.get_child_count() + 1)
		rock.position.y += top
		rock.rotation_degrees.y = layer.w
		stack.add_child(rock)
		top += layer.z - 0.038


func on_state(state: String) -> void:
	var count := int(state)
	for rock: Node3D in $Stones.get_children():
		rock.visible = rock.get_index() < count
