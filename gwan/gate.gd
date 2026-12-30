extends Node3D
## 정자와 같은 재질·필압·외곽선을 쓴다. 위치와 균등 배율만 맵별로 다르다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Mount = preload("res://jeongja/jeongja_fit.gd")
const MODEL = preload("res://gwan/gwan.glb")
const STONE := [&"Wall", &"Arch", &"Vault", &"Parapet"]
const FIT := {
	"f": Vector3(13.5, -1.0, 0.0),
	"i": Vector3(17.8, -0.96, 0.0),
	"l": Vector3(22.5, -7.25, 3.5),
}
@export var key := ""


func _ready() -> void:
	var fit: Vector3 = FIT[key]
	var tower := MODEL.instantiate() as Node3D
	tower.name = "Tower"
	tower.scale = Vector3.ONE * (fit.x / 18.0)
	tower.position = Vector3(0, fit.y, fit.z)
	add_child(tower)
	# 정자의 비탈용 주춧돌 보정은 생략한다. 관문 마루는 수평 석축 위에 있다.
	var ink := Ink.new()
	for part: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if part.name in Mount.OUTLINED or part.name in STONE:
			ink.trace(part, "boulder")
	Pigments.paint(tower)


# 회전·배율을 적용한 석축 안과 홍예 통로에는 나무가 자라지 않게 한다.
func reserves_tree_root(world: Vector3) -> bool:
	var wall := $Tower/Wall as MeshInstance3D
	return wall.get_aabb().grow(0.35).has_point(wall.to_local(world))
