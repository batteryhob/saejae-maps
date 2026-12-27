extends SceneTree
# Standalone resource checks. Nothing in this script instantiates a level.
const KINDS = ["rockfern", "clubmat", "hosta", "rhodo", "daylily"]
const MEADOW = ["grass", "silver", "flower", "yellow", "fern", "azalea"]

func inspect_one(path: String) -> Dictionary:
    var mesh=load(path)
    if not mesh is ArrayMesh or mesh.get_surface_count()!=1:
        return {}
    if mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return {}
    var mat=mesh.surface_get_material(0)
    if not mat is ShaderMaterial or mat.resource_path!="res://plants/blade.tres":
        return {}
    var arrays=mesh.surface_get_arrays(0)
    var points=arrays[Mesh.ARRAY_VERTEX]
    var normals=arrays[Mesh.ARRAY_NORMAL]
    var coords=arrays[Mesh.ARRAY_TEX_UV]
    var indices=arrays[Mesh.ARRAY_INDEX]
    var roles=[]
    if indices.size()%3 or not points.size() or normals.size()!=points.size() or coords.size()!=points.size():
        return {}
    for i in points.size():
        if not points[i].is_finite() or not normals[i].is_finite() or normals[i].length_squared()<.994:
            return {}
        var uv:Vector2=coords[i]
        if not uv.is_finite() or uv.x<0. or uv.x>1.:
            return {}
        var code=floori(uv.y)
        if uv.y-code<.051 or uv.y-code>.949:
            return {}
        if code not in roles:
            roles.append(code)
    for i in range(0,indices.size(),3):
        var a=indices[i]
        var b=indices[i+1]
        var c=indices[i+2]
        if mini(mini(a,b),c)<0 or maxi(maxi(a,b),c)>=points.size():
            return {}
        if floori(coords[a].y)!=floori(coords[b].y) or floori(coords[a].y)!=floori(coords[c].y):
            return {}
        var twice_area=(points[b]-points[a]).cross(points[c]-points[a]).length()
        if twice_area<1e-10:
            return {}
    var bounds=mesh.get_aabb()
    if bounds.position.y>=0. or bounds.end.y<=.03:
        return {}
    roles.sort()
    return {
        "path":path,"surfaces":mesh.get_surface_count(),"material":mat.resource_path,
        "triangles":indices.size()/3,"vertices":points.size(),"roles":roles,
        "width_height_depth_m":[bounds.size.x,bounds.size.y,bounds.size.z],"top_m":bounds.end.y,
        "sha256":FileAccess.get_sha256(path)
    }

func _initialize():
    var result={}
    # The stand-alone verify.sh checks 30 files. check_kit.py also checks the 54 meadow files.
    var args=OS.get_cmdline_user_args()
    var kinds=KINDS+MEADOW if "--all" in args else KINDS
    for kind in kinds:
        for lod in (3 if kind in MEADOW else 2):
            for v in 3:
                var key="%s_%s_%s" % [kind,lod,v]
                var item=inspect_one("res://plants/"+key+".res")
                if item.is_empty():
                    push_error("Resource contract failed for "+key)
                    quit(2)
                    return
                result[key]=item
    var path=args[0]
    var f=FileAccess.open(path,FileAccess.WRITE)
    if not f:
        quit(3)
        return
    f.store_string(JSON.stringify(result,"  ")+"\n")
    f.close()
    print("Inspected ",result.size()," ground-cover meshes")
    quit()
