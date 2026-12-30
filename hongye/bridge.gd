extends Node3D
## 홍예교의 +X는 길, Y=0은 보행면, Z는 폭 방향이다. 충돌과 개통 여부는 맵에서 관리한다.

const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Vale = preload("res://art/shared/season/vale.gd")
const PAVING = preload("res://art/shared/season/stone_link.gdshader")

@export var length_m: float
@export var width_m := 3.4


func _ready() -> void:
	var ink := Ink.new()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		ink.trace(part, "boulder")
	Pigments.paint(self)
	var piece := get_parent()
	if not piece.is_in_group(&"piece"):
		return  # 단독 검수 시에는 원점에 놓는다.
	var stage := piece.get_parent().get_parent()
	for link: Dictionary in stage.data.links:
		if link.id == piece.get_meta(&"id"):
			_fit(link)
			break
	if not stage.snapshot().playable:
		await stage.playable
	var valley := stage.get_node_or_null(^"Pieces/ground/Skin/SeasonStudy")
	if valley:
		Vale.dress_tree(self, valley.vale)


func _fit(link: Dictionary) -> void:
	var span: Vector3 = link.to - link.from
	var across := span.cross(Vector3.UP).normalized()
	# 길의 경사를 따르면서 교대의 수직축은 세운다.
	transform = Transform3D(Basis(span / length_m, Vector3.UP, across * link.w / width_m),
			(link.from + link.to) * 0.5)
	# 홍예교는 판석 줄눈을 생략하고 기존 길의 붓결, 이끼와 잔설을 잇는다.
	var paving := ShaderMaterial.new()
	paving.shader = PAVING
	paving.set_shader_parameter("paper", Pigments.INK_PAPER)
	paving.set_shader_parameter("span", Vector4(link.from.x, link.from.z, link.to.x, link.to.z))
	paving.set_shader_parameter("width", link.w)
	paving.set_shader_parameter("slab_joints", false)
	$Masonry/Deck.set_surface_override_material(0, paving)
