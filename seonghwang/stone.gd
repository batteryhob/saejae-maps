extends Node3D
## 원래 자리에 있을 때만 선반 높이를 더한다. 판정과 운반 크기는 stone prop이 맡는다.
const SHELF := 0.878
const RIVER := [
	preload("res://art/d/stone/stream_0.res"),
	preload("res://art/d/stone/stream_1.res"),
	preload("res://art/d/stone/stream_2.res"),
]
const WISH = preload("res://seonghwang/wish.gdshader")
const PAPER = preload("res://art/shared/hanji.png")
const Ink = preload("res://art/shared/season/ink.gd")
const Built = preload("res://art/shared/season/built.gd")


func _ready() -> void:
	var stone := pebble(0, 0.53, 0.30)
	stone.name = "Wish"
	add_child(stone)
	var stage := get_parent()
	while stage and not stage.is_in_group(&"map"):
		stage = stage.get_parent()
	if stage:
		Built.settle(stage, self)


func on_state(state: String) -> void:
	var prop := get_parent()
	var home: bool = state == "rest" and prop.journey.stone(prop.id).is_empty()
	position.y = SHELF if home else (-0.15 if state == "carried" else -0.02)


# 성황당과 서낭돌에 같은 물돌과 석영 맥을 쓴다. 원점은 아래 접점이다.
static func pebble(profile: int, width: float, height: float) -> MeshInstance3D:
	var stone := MeshInstance3D.new()
	stone.mesh = RIVER[profile]
	var bounds := stone.mesh.get_aabb()
	stone.scale = Vector3(width, height / bounds.size.y, width)
	stone.position.y = -bounds.position.y * stone.scale.y
	var pigment := ShaderMaterial.new()
	pigment.shader = WISH
	pigment.set_shader_parameter("paper", PAPER)
	stone.material_override = pigment
	Ink.new().trace(stone, "boulder")
	return stone
