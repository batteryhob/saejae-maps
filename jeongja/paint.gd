extends RefCounted
const INK_PAPER = preload("res://art/shared/hanji.png")
const BRISTLE = preload("stroke.png")
const LOOK = preload("pavilion.gdshader")
const PALETTE = [&"Pine",&"Maru",&"Giwa",&"Granite",&"Celadon"]
static func paint(house:Node3D, outlines:bool=true, dry:float=1.) -> void:
    for draw in house.find_children("*","MeshInstance3D",true,false):
        if draw.name==&"Meok":
            draw.visible=outlines
            draw.material_override.set_shader_parameter("more",Vector2(.025,-.55))
            continue
        for surface in draw.mesh.get_surface_count():
            var previous=draw.mesh.surface_get_material(surface)
            if not previous is BaseMaterial3D or previous.albedo_texture==null:continue
            var mat=ShaderMaterial.new()
            mat.shader=LOOK
            mat.set_shader_parameter("paper",INK_PAPER)
            mat.set_shader_parameter("bristle",BRISTLE)
            mat.set_shader_parameter("paint_load",dry)
            mat.set_shader_parameter("grain",previous.albedo_texture)
            var key=PALETTE.find(previous.resource_name)
            mat.set_shader_parameter("pigment",maxi(key,0))
            mat.set_shader_parameter("dry",dry)
            mat.set_shader_parameter("post",draw.name==&"Posts")
            mat.set_shader_parameter("edge_ink",1. if outlines else 0.)
            if draw.name in [&"Pantiles",&"Fascia"]:mat.set_shader_parameter("relief",-.19)
            if draw.name in [&"RafterEnds",&"GableEnds"]:mat.set_shader_parameter("relief",.21)
            draw.set_surface_override_material(surface,mat)
