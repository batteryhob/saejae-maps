extends RefCounted
## 한 부재의 안료는 GLB 재질명과 색소 텍스처로 정한다. 순서는 pavilion.gdshader의 pigment 값이다.
const INK_PAPER = preload("res://art/shared/hanji.png")
const BRISTLE = preload("stroke.png")
const LOOK = preload("pavilion.gdshader")
const PALETTE = [&"Pine", &"Maru", &"Giwa", &"Granite", &"Celadon"]


static func pigment(source: Material) -> int:
	if not source is BaseMaterial3D or source.albedo_texture == null:
		return -1
	return PALETTE.find(source.resource_name)


static func paint(house: Node3D, outlines: bool = true, dry: float = 1.0) -> void:
	for draw: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		if draw.name == &"Meok":
			draw.visible = outlines
			draw.material_override.set_shader_parameter("more", Vector2(0.025, -0.55))
			continue
		for surface in draw.mesh.get_surface_count():
			var source := draw.mesh.surface_get_material(surface) as BaseMaterial3D
			var key := pigment(source)
			if key < 0:
				push_error("%s/%s 표면 %d의 안료명이나 텍스처 누락 (%s)" % [
						house.name, draw.name, surface, source.resource_name if source else "재질 없음"])
				draw.hide()
				break
			var mat := ShaderMaterial.new()
			mat.shader = LOOK
			mat.set_shader_parameter("paper", INK_PAPER)
			mat.set_shader_parameter("bristle", BRISTLE)
			mat.set_shader_parameter("paint_load", dry)
			mat.set_shader_parameter("grain", source.albedo_texture)
			mat.set_shader_parameter("pigment", key)
			mat.set_shader_parameter("dry", dry)
			mat.set_shader_parameter("post", draw.name == &"Posts")
			mat.set_shader_parameter("edge_ink", 1.0 if outlines else 0.0)
			if draw.name in [&"Pantiles", &"Fascia"]:
				mat.set_shader_parameter("relief", -0.19)
			elif draw.name in [&"RafterEnds", &"GableEnds"]:
				mat.set_shader_parameter("relief", 0.21)
			draw.set_surface_override_material(surface, mat)
