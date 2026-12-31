extends SceneTree

const Land=preload("res://src/geo/land.gd")

func _initialize():
    check.call_deferred()

func check():
    change_scene_to_file("res://maps/f.tscn")
    await scene_changed
    var stage=current_scene
    if not stage.snapshot().playable:await stage.playable
    for tick in 5:await physics_frame
    var land=Land.of(stage)
    land._look()
    var total=0
    var rules:Dictionary={"tree":{}, "low":{}}
    # Right-hand shelf below the cherries, at the beginning of F2.
    for z in range(-73,-63):
        for x in range(77,86):
            var point=land.at(x,z)
            if point.pos.y < 65.0:continue
            total+=1
            print("point ",x," ",z," height ", snapped(point.pos.y,0.1)," near ",point.path, " edge ",snapped(point.edge,0.1))
            for kind in rules:
                var flags=land.bars(x,z,kind,Vector2(3,10) if kind=="tree" else Vector2.ZERO)
                var key=",".join(flags) if not flags.is_empty() else "permitted"
                rules[kind][key]=rules[kind].get(key,0)+1
    print("LEDGE F ",total," ",rules)
    quit()
