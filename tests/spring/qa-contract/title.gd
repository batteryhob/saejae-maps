extends SceneTree

func _initialize():
	call_deferred("_test")


func _test():
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var j = root.get_node("Journey")
	var numbers := []
	for action in ["", "ui_right", "move_right", "ui_right", "move_left", "ui_left"]:
		if action:
			Input.action_press(action)
			await physics_frame
			await physics_frame
			Input.action_release(action)
		for _i in range(10):
			await process_frame
		numbers.append(j.stage)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("HOME") + "/stage%d.png" % j.stage)
	print("TITLE ", numbers)
	quit(int(numbers != [1, 2, 3, 3, 2, 1]))
