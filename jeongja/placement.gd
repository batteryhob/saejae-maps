extends Node3D
## 정자의 그림을 세운다. art/<맵>/annex.tscn의 뿌리라 충돌(body.gd)의 Skin으로 붙고, 자리와 배율은 그 충돌에서 받는다.
## 정자는 맵 뿌리 바로 밑에 선다. 계절, D의 둔덕, 검수 장면이 모두 거기서 찾는다.

const Body = preload("body.gd")
const Clearing = preload("clearing.gd")

@export var scene: PackedScene  # jeongja.tscn. D는 둔덕이 딸린 jeongja_d.tscn이다

var house: Node3D


func _ready() -> void:
	var body := get_parent() as Body
	if body == null:
		return
	house = scene.instantiate()
	house.transform = Transform3D(body.basis.scaled(Vector3.ONE * body.size), body.position)
	house.fit_ledge = true
	house.body = body
	body.get_parent().get_parent().add_child(house)  # 맵 뿌리/Pieces/annex/Skin
	add_child(Clearing.new(house))  # 풀을 심는 쪽은 playable에서 찾는다. 그 전에 둔다
