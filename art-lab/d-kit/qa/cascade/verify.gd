extends SceneTree
func _initialize():
    var scene=Node3D.new()
    root.add_child(scene)
    for ice in [false,true]:
        var mount=Node3D.new()
        scene.add_child(mount)
        var cascade=load("res://art/d/fall/cascade.gd").new()
        cascade.build(mount,ice)
        var total=0
        var tris=0
        for child in mount.get_children():
            var shader=child.material_override.shader
            var uniforms=[]
            for u in shader.get_shader_uniform_list():uniforms.append(u.name)
            print("  ",child.name," ",uniforms," ",child.mesh.get_aabb())
            assert(child.material_override.get_shader_parameter("winter")==ice)
            assert(child.material_override.get_shader_parameter("paper"))
            assert("paper" in uniforms and "kind" in uniforms and "winter" in uniforms)
            total+=child.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
            tris+=child.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
        print(total," verts, ",tris," tris")
    scene.free()
    quit()
