extends SceneTree
# Store map-space, linear RGBA data directly, independent of editor texture import.
func _initialize():
	var folder := OS.get_cmdline_user_args()[0]
	for name in ["site","habitat","wash"]:
		var pixels := FileAccess.get_file_as_bytes(folder+"/"+name+".bin")
		if pixels.size()!=948*1452*4:
			quit(1)
			return
		var image := Image.create_from_data(948,1452,false,Image.FORMAT_RGBA8,pixels)
		if ResourceSaver.save(image,"res://art/d/site/"+name+".res",ResourceSaver.FLAG_COMPRESS)!=OK:
			quit(1)
			return
	quit()
