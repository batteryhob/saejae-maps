extends SceneTree
func _initialize():
    for key in ["site","habitat","wash","early_habitat","early_wash"]:
        var bytes=FileAccess.get_file_as_bytes(OS.get_environment("FIELD")+"/"+key+".bin")
        if bytes.size()!=948*1452*4:quit(1);return
        var data=Image.create_from_data(948,1452,false,Image.FORMAT_RGBA8,bytes)
        assert(ResourceSaver.save(data,OS.get_environment("TARGET")+"/"+key+".res",ResourceSaver.FLAG_COMPRESS)==OK)
    quit()
