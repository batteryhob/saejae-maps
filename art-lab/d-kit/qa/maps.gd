extends SceneTree
# Compare decoded map pixels. Godot can assign a different resource UID at save time.
func _initialize():
    var args=OS.get_cmdline_user_args()
    for name in ["site.res","habitat.res","wash.res","early_wash.res","early_habitat.res"]:
        var a=ResourceLoader.load(args[0].path_join(name),"Image",ResourceLoader.CACHE_MODE_IGNORE)
        var b=ResourceLoader.load(args[1].path_join(name),"Image",ResourceLoader.CACHE_MODE_IGNORE)
        if not (a is Image and b is Image) or a.get_size()!=b.get_size() or a.get_format()!=b.get_format() or a.get_data()!=b.get_data():
            printerr(name," mismatch")
            quit(1)
            return
        print(name," pixels equal ",a.get_size()," ",a.get_data().size()," bytes")
    quit()
