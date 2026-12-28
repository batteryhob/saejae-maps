extends SceneTree
# Confirm the *loaded* Godot resources, their surface dependencies and counts.
var fails=[]
var inventory=[]
var bark_keys:={}
var regenerated:=""
var compared:=0
# Keep the six shared materials alive while decoding all LODs.
var shared_materials:={}
func _initialize():
    var args=OS.get_cmdline_user_args()
    if args.size()>1:
        regenerated=args[1]
    for name in ["pine","maple","oak","cherry","gold"]:
        for variant in 3:
            for lod in 3:
                inspect("res://plants/%s_%d_%d.res"%[name,lod,variant],name,lod)
    inspect("res://art/d/looks/maple_0_1.res","maple",0)
    if bark_keys.size()!=16:
        fails.append("The bark position sets must differ at the 16 close-detail silhouettes.")
    if regenerated!="" and compared!=46:
        fails.append("The comparison must cover all 46 meshes.")
    var result={"compared":compared,"loaded":inventory.size(),"close_bark_sets":bark_keys.size(),"problems":fails,"files":inventory}
    if args.size():
        var file=FileAccess.open(args[0],FileAccess.WRITE)
        if not file:
            printerr("Could not write ",args[0])
            quit(2)
            return
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    print("tree mesh census ",inventory.size()," close bark position sets ",bark_keys.size()," decoded comparisons ",compared," problems ",fails)
    quit(0 if fails.is_empty() else 1)

func inspect(path,name,lod):
    var m=load(path)
    if not m is ArrayMesh or m.get_surface_count()!=2:
        fails.append(path+" wrong type or surface count")
        return
    var other=null
    if regenerated!="":
        var target=regenerated.path_join(path.trim_prefix("res://"))
        other=ResourceLoader.load(target,"ArrayMesh",ResourceLoader.CACHE_MODE_IGNORE)
        if not other is ArrayMesh or other.get_surface_count()!=2:
            fails.append(path+" missing or invalid rebuild")
            return
        compared+=1
    var counts=[]
    var vertices=[]
    for i in 2:
        var binding="res://plants/"+("bark" if i==0 else name)+".tres"
        var material=m.surface_get_material(i)
        if not material or material.resource_path!=binding:
            fails.append(path+" wrong shader material")
            return
        shared_materials[binding]=material
        var data=m.surface_get_arrays(i)
        if other:
            var other_mat=other.surface_get_material(i)
            if not other_mat or other_mat.resource_path!=binding:
                fails.append(path+" regenerated material mismatch")
                return
            if other.surface_get_name(i)!=m.surface_get_name(i) or other.surface_get_primitive_type(i)!=m.surface_get_primitive_type(i):
                fails.append(path+" regenerated surface mismatch")
                return
            var rebuilt=other.surface_get_arrays(i)
            for channel in Mesh.ARRAY_MAX:
                if data[channel]!=rebuilt[channel]:
                    fails.append(path+" decoded array mismatch "+str(i)+"/"+str(channel))
                    return
        var v=data[Mesh.ARRAY_VERTEX] as PackedVector3Array
        if data[Mesh.ARRAY_NORMAL].size()!=v.size() or data[Mesh.ARRAY_COLOR].size()!=v.size() or data[Mesh.ARRAY_TEX_UV].size()!=v.size():
            fails.append(path+" incomplete attributes")
        var indices=data[Mesh.ARRAY_INDEX]
        if indices.size()%3:
            fails.append(path+" triangle list truncated")
            return
        for idx in indices:
            if idx<0 or idx>=v.size():
                fails.append(path+" invalid triangle")
                return
        for p in v:
            if not p.is_finite():
                fails.append(path+" non-finite position")
                break
        for idx in range(0,indices.size(),3):
            var p=v[indices[idx]]
            var q=v[indices[idx+1]]
            var r=v[indices[idx+2]]
            if (r-p).cross(q-p).length_squared()<=1.e-19:
                fails.append(path+" zero-area triangle "+str(idx/3))
                break
        if i==0 and lod==0:
            var h=HashingContext.new()
            h.start(HashingContext.HASH_SHA256)
            h.update(v.to_byte_array())
            bark_keys[h.finish().hex_encode()]=path
        counts.append(indices.size()/3)
        vertices.append(v.size())
    var box=m.get_aabb()
    inventory.append({"path":path,"lod":lod,"mesh_sha256":FileAccess.get_sha256(path),"wood_triangles":counts[0],"leaf_triangles":counts[1],"triangles":counts[0]+counts[1],"vertices":vertices[0]+vertices[1],"size":str(box.size)})
