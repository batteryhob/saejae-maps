extends Node3D
## 관문 바깥의 석등. 관문과 같은 화강암 안료와 먹을 쓴다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const SCULPT = preload("res://seokdeung/lantern.glb")
const LAMP = preload("res://seokdeung/window.gdshader")

# 관문 가운데에서 좌우로 띄울 거리와, 길 쪽으로 물릴 거리(m).
@export var offset: Vector2


func _ready() -> void:
	var ink := Ink.new()
	var chamber := _chamber()
	var gate := get_parent().get_parent()
	for side in [-1, 1]:
		var lantern := SCULPT.instantiate() as Node3D
		lantern.name = "Left" if side < 0 else "Right"
		var foot := Vector3(side * offset.x, 0.0, offset.y)
		# 기단만 땅속까지 내렸다. 양쪽 지면 높이를 각각 따르되 석등은 수직으로 세운다.
		if gate and "map" in gate and gate.map:
			var p := to_global(foot)
			foot.y = gate.map.ground.height(p.x, p.z) - global_position.y
		lantern.position = foot
		ink.trace(lantern.get_node(^"Stone"), "boulder")
		Pigments.paint(lantern)
		var wick := MeshInstance3D.new()
		wick.name = "Light"
		wick.mesh = chamber
		wick.position.y = 1.77
		wick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lantern.add_child(wick)
		add_child(lantern)


# 화사석 안쪽에만 빛을 둔다. 여섯 창과 돌기둥 사이로 보이고 주변의 햇빛을 바꾸지 않는다.
func _chamber() -> CylinderMesh:
	var chamber := CylinderMesh.new()
	chamber.radial_segments = 12
	chamber.top_radius = 0.073
	chamber.bottom_radius = 0.073
	chamber.height = 0.28
	var mat := ShaderMaterial.new()
	mat.shader = LAMP
	chamber.material = mat
	return chamber
