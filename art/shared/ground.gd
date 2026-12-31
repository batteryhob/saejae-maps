extends Node3D
## art/<맵>/ground.tscn의 뿌리. 지면의 충돌 면을 비춘 그물을 자식 Surface로 두고, 채색과 식생은 형제 노드(grove.gd, field.gd)가 맡는다.
const Surface = preload("res://src/view/surface.gd")
const Forks = preload("res://waymark/forks.gd")


func _ready() -> void:
	var piece := get_parent() as Node3D
	var stage: Node = piece.get_parent().get_parent()  # 맵/Pieces/ground/Skin
	var surface := Surface.terrain(piece, stage.ground)
	surface.name = "Surface"
	add_child(surface)
	var signs := Forks.new()
	signs.name = "Waymarks"
	add_child(signs)
	signs.install(stage)
