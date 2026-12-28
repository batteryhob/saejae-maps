extends SceneTree
# Linear data, no alpha premultiplication or colour import. Mips for terrain,
# level zero sampled at the original unbent root for both meadow wrappers.
func _initialize():
	var args := OS.get_cmdline_user_args()
	var bytes := FileAccess.get_file_as_bytes(args[0])
	var w := int(args[1])
	var h := int(args[2])
	if bytes.size()!=w*h*4:
		quit(1)
		return
	var image := Image.create_from_data(w,h,false,Image.FORMAT_RGBA8,bytes)
	image.resource_scene_unique_id = "Wash"
	if args.size()==4 and image.generate_mipmaps()!=OK:
		quit(1)
		return
	if ResourceSaver.save(image,args[3],ResourceSaver.FLAG_COMPRESS)!=OK:
		quit(1)
		return
	quit()
