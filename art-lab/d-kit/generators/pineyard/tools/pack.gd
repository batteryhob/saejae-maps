extends SceneTree
# Bake ArrayMesh files with external shared ShaderMaterial dependencies.
func _initialize():
    var args=OS.get_cmdline_user_args()
    var source=args[0]
    var folder=args[1]
    var count:=0
    var names={}
    for file in DirAccess.get_files_at(source):
        if not file.ends_with(".bin"):continue
        var f:=FileAccess.open(source.path_join(file),FileAccess.READ)
        var mesh:=ArrayMesh.new()
        for surface in f.get_32():
            var length=f.get_32()
            var n=f.get_32()
            var total=f.get_32()
            var key=f.get_buffer(length).get_string_from_ascii()
            if key not in names:
                names[key]=load("res://plants/"+key+".tres")
            if not names[key]:
                quit(3)
                return
            var data=f.get_buffer(n*12*4).to_float32_array()
            var indices=f.get_buffer(total*4).to_int32_array()
            var p:=PackedVector3Array()
            var normals:=PackedVector3Array()
            var uv:=PackedVector2Array()
            var colors:=PackedColorArray()
            for i in n:
                var j=i*12
                p.append(Vector3(data[j],data[j+1],data[j+2]))
                normals.append(Vector3(data[j+3],data[j+4],data[j+5]))
                uv.append(Vector2(data[j+6],data[j+7]))
                colors.append(Color(data[j+8],data[j+9],data[j+10],data[j+11]))
            var arrays=[]
            arrays.resize(Mesh.ARRAY_MAX)
            arrays[Mesh.ARRAY_VERTEX]=p
            arrays[Mesh.ARRAY_NORMAL]=normals
            arrays[Mesh.ARRAY_TEX_UV]=uv
            arrays[Mesh.ARRAY_COLOR]=colors
            arrays[Mesh.ARRAY_INDEX]=indices
            mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
            mesh.surface_set_name(surface,key)
            mesh.surface_set_material(surface,names[key])
        var target="art/d/looks/maple_0_1.res" if file=="hero.bin" else "plants/"+file.get_basename()+".res"
        if ResourceSaver.save(mesh,folder.path_join(target),ResourceSaver.FLAG_COMPRESS)!=OK:
            quit(2)
            return
        count+=1
    print("Baked ",count," tree meshes")
    quit(0 if count>0 else 1)
