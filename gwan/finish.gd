extends RefCounted
## 다섯 문에 같은 정자 안료와 부재별 먹선을 적용한다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Mount = preload("res://jeongja/jeongja_fit.gd")
const STONE := [&"Wall", &"Arch", &"Vault", &"Parapet"]


static func paint(tower: Node3D) -> Ink:
	var ink := Ink.new()
	for part: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Signboard" or part.name in Mount.OUTLINED or part.name in STONE:
			ink.trace(part, "boulder")
	Pigments.paint(tower)
	return ink
