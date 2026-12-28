extends SceneTree
# Compare decoded mesh arrays. Compressed Godot files can contain variable metadata.
const FAMILIES=["zelkova","hornbeam","willow"]

# Keep the four shared materials alive across successive file comparisons.
var shared_materials:={}

func check(left:String,right:String,name:String)->bool:
    var a=ResourceLoader.load(left.path_join(name),"ArrayMesh",ResourceLoader.CACHE_MODE_IGNORE)
    var b=ResourceLoader.load(right.path_join(name),"ArrayMesh",ResourceLoader.CACHE_MODE_IGNORE)
    if not (a is ArrayMesh and b is ArrayMesh):
        printerr("Could not read: ",name)
        return false
    if a.get_surface_count()!=2 or b.get_surface_count()!=2:
        printerr("Surface count: ",name)
        return false
    for layer in 2:
        if a.surface_get_name(layer)!=b.surface_get_name(layer):
            printerr("Surface name: ",name," ",layer)
            return false
        var mat_a=a.surface_get_material(layer)
        var mat_b=b.surface_get_material(layer)
        if not mat_a or not mat_b or mat_a.resource_path!=mat_b.resource_path:
            printerr("Surface material: ",name," ",layer)
            return false
        shared_materials[mat_a.resource_path]=mat_a
        if a.surface_get_primitive_type(layer)!=b.surface_get_primitive_type(layer):
            printerr("Primitive type: ",name," ",layer)
            return false
        var source=a.surface_get_arrays(layer)
        var rebuilt=b.surface_get_arrays(layer)
        for channel in Mesh.ARRAY_MAX:
            if source[channel]!=rebuilt[channel]:
                printerr("Vertex array: ",name," ",layer," ",channel)
                return false
    return true

func _initialize():
    var args=OS.get_cmdline_user_args()
    if args.size()!=2:
        printerr("Expected absolute paths to two directories containing plants/")
        quit(2)
        return
    var count=0
    var errors=0
    for family in FAMILIES:
        for lod in 3:
            for variant in 3:
                var path="plants/%s_%d_%d.res"%[family,lod,variant]
                if not check(args[0],args[1],path):errors+=1
                count+=1
    print("Decoded ArrayMesh comparison: ",count," models, ",errors," differences")
    quit(1 if errors else 0)
