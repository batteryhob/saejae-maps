extends SceneTree
## Pixel check for near silhouettes in the E map. Run with the real renderer
## at 1280x720. The comparison hides just one named object's ink, never its skin.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless" or root.size != Vector2i(1280, 720):
		push_error("Near ink needs a display and --resolution 1280x720")
		quit(2)
		return
	if change_scene_to_file("res://maps/e.tscn") != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	for _n in 224:
		await process_frame
	# E-RIB1. Left of the player the near cliff covers a second bright face.
	var cliff := await visible_ink("e_w3", Vector2(15.6, -126.8), -89., 9., Rect2i(510, 155, 91, 250))
	# E-EDGE1. The mossy crown must still separate from sunlit stone behind it.
	var rock := await visible_ink("e_rock8", Vector2(-27., 177.), 33., -8., Rect2i(416, 79, 212, 85))
	if not (cliff and rock):
		push_error("Missing or excessive foreground ink")
	quit(0 if cliff and rock else 1)

func visible_ink(id: String, xz: Vector2, yaw: float, pitch: float, region: Rect2i) -> bool:
	var stage = current_scene
	var part: Node = stage.piece(id)
	if not part or not part.has_node("Skin"):
		return false
	var marks := part.get_node("Skin").find_children("Meok", "MeshInstance3D", true, false)
	if marks.is_empty():
		return false
	var at := Vector3(xz.x, stage.ground.height(xz.x, xz.y), xz.y)
	stage.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at))
	stage.player.camera.pitch = deg_to_rad(pitch)
	for _n in 100:
		await physics_frame
	if not stage.player.is_on_floor() or root.get_camera_3d() != stage.player.camera:
		return false
	# Draw twice without advancing gameplay, camera or shader time.
	RenderingServer.force_draw(false, 0.)
	var ink := root.get_texture().get_image().get_region(region)
	for mark in marks:
		mark.hide()
	RenderingServer.force_draw(false, 0.)
	var plain := root.get_texture().get_image().get_region(region)
	for mark in marks:
		mark.show()
	var pixels := 0
	for y in region.size.y:
		for x in region.size.x:
			if plain.get_pixel(x, y).get_luminance() - ink.get_pixel(x, y).get_luminance() > .12:
				pixels += 1
	print("NEAR INK ", id, " darkened=", pixels, "/", region.get_area())
	# A handful of specks or a filled-in face cannot pass as a line.
	return pixels >= region.get_area() * .01 and pixels < region.get_area() * .125
