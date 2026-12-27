extends SceneTree

func _initialize():
    var count:=0
    var ok:=true
    for name in DirAccess.get_files_at("res://out"):
        if not name.ends_with(".res"):continue
        var root="res://previous/" if name.begins_with("reed_") else "res://art/d/looks/"
        var rebuilt=load("res://out/"+name)
        var shipped=load(root+name)
        if not rebuilt or not shipped or not (rebuilt is ArrayMesh and shipped is ArrayMesh) or rebuilt.get_surface_count()!=shipped.get_surface_count():
            push_error(name+" missing or surface count differs")
            quit(2)
            return
        count+=1
        for i in rebuilt.get_surface_count():
            var a=rebuilt.surface_get_arrays(i)
            var b=shipped.surface_get_arrays(i)
            if a!=b:
                push_error(name+" arrays differ at surface "+str(i))
                ok=false
            if not rebuilt.surface_get_material(i) or not shipped.surface_get_material(i):
                push_error(name+" material not found")
                ok=false
    print("Feature models checked ",count," / 8")
    quit(0 if count==8 and ok else 1)
