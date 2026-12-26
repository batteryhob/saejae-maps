extends SceneTree

func _initialize():
    call_deferred("run")

func run():
    var field = OS.get_environment("FIELD")
    var data = load("res://maps/" + field + "_data.gd").get_script_constant_map()["DATA"]
    var errs = load("res://src/schema.gd").check(data)
    if not errs.is_empty() or data.map != field:
        print("META_REJECT ",field," ",errs)
        quit(2)
        return
    var graph = {"field":field,"solids":[],"props":[],"walls":[],"links":[],"arenas":[],"beats":[]}
    for key in ["solids","props","links","walls","arenas","beats"]:
        for row in data[key]:
            graph[key].append({"id":row.id,"open":row.get("open",true),"kind":row.get("kind",key),"wet":not row.get("slick",[]).is_empty()})
    var f=FileAccess.open(OS.get_environment("REPORT"),FileAccess.WRITE)
    f.store_line(JSON.stringify(graph))
    f.close()
    print("META_OK ", field)
    quit()
