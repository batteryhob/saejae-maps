extends SceneTree
# Imported project supplies a single shared seasonal material for all of the clumps.
func _initialize():
    var directory=OS.get_cmdline_user_args()[0]
    var material=load("res://plants/blade.tres")
    if material == null:
        quit(2)
        return
    var read=0
    for name in DirAccess.get_files_at(directory):
        if not name.ends_with(".bin"):continue
        var f=FileAccess.open(directory.path_join(name), FileAccess.READ)
        var a=f.get_buffer(f.get_32()*12*4).to_float32_array()
        var idx=f.get_buffer(f.get_32()*4).to_int32_array()
        f.close()
        var p=PackedVector3Array()
        var nor=PackedVector3Array()
        var uv=PackedVector2Array()
        var col=PackedColorArray()
        for i in range(0,a.size(),12):
            p.append(Vector3(a[i],a[i+1],a[i+2]))
            nor.append(Vector3(a[i+3],a[i+4],a[i+5]))
            uv.append(Vector2(a[i+6],a[i+7]))
            col.append(Color(a[i+8],a[i+9],a[i+10],a[i+11]))
        var s=[]
        s.resize(Mesh.ARRAY_MAX)
        s[Mesh.ARRAY_VERTEX]=p
        s[Mesh.ARRAY_NORMAL]=nor
        s[Mesh.ARRAY_COLOR]=col
        s[Mesh.ARRAY_TEX_UV]=uv
        s[Mesh.ARRAY_INDEX]=idx
        var mesh=ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,s)
        mesh.surface_set_name(0,"blade")
        mesh.surface_set_material(0,material)
        var dst="res://plants/"+name.get_basename()+".res"
        if ResourceSaver.save(mesh,dst,ResourceSaver.FLAG_COMPRESS)!=OK:
            quit(3)
            return
        read+=1
    print("Baked ",read," meshes.")
    quit(0 if read>0 else 4)
