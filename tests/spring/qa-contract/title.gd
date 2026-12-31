extends SceneTree

func _initialize():
	call_deferred("_test")


func _test():
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var j = root.get_node("Journey")
	var numbers := []
	# 1에서 왼쪽, 5에서 오른쪽, 돌아온 1에서 다시 왼쪽을 눌러 양 끝에서 멈추는지도 본다. ui와 move 입력을 번갈아 쓴다.
	for action in ["", "ui_left", "ui_right", "move_right", "ui_right", "move_right", "ui_right",
			"move_left", "ui_left", "move_left", "ui_left", "move_left"]:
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
	quit(int(numbers != [1, 1, 2, 3, 4, 5, 5, 4, 3, 2, 1, 1]))
