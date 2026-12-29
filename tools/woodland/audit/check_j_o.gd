extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var ids := OS.get_cmdline_user_args()[0]
    for id in ids:
        if ResourceLoader.exists("res://art/%s/ground.tscn" % id) or change_scene_to_file("res://maps/%s.tscn" % id) != OK:
            quit(2)
            return
        await scene_changed
        var stage = current_scene
        if not stage.snapshot().playable:
            await stage.playable
        for tick in 10:
            await physics_frame
        var ground = stage.piece("ground").get_node_or_null("Skin")
        if not stage.snapshot().playable or not ground or stage.data.map != id or not stage.player or stage.get_node("/root/Journey").stage != (4 if id in "jkl" else 5):
            push_error("failed map "+id)
            quit(1)
            return
        print("LOADED ",id," ",stage.data.title," stage=",stage.get_node("/root/Journey").stage," playable=",stage.snapshot().playable, " default_ground=",ground.scene_file_path.is_empty())
    quit(0)
