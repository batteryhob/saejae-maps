extends SceneTree
## Start the configured title scene under a fresh profile and confirm the default choice.

var arrivals: Array[String] = []


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var journey := root.get_node_or_null("Journey")
	if not journey or journey.has_save():
		push_error("Missing Journey or existing save. Use an empty profile.")
		quit(1)
		return
	journey.map_entered.connect(func(m: String, entry: String): arrivals.append(m + "/" + entry))
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	if path.is_empty() or change_scene_to_file(path) != OK:
		push_error("Cannot launch configured main scene")
		quit(1)
		return
	await scene_changed
	for tick in 5:
		await physics_frame
	if not arrivals.is_empty() or journey.traveling:
		push_error("Title skipped before input")
		quit(1)
		return
	Input.action_press("ui_accept")
	await physics_frame
	Input.action_release("ui_accept")
	for tick in 360:
		await physics_frame
		if not arrivals.is_empty():
			break
	for tick in 30:
		await physics_frame
	var expected := "a/start"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		expected = args[0]
	if arrivals.size() != 1 or arrivals[0] != expected or journey.traveling or paused:
		push_error("Wrong arrival, input still locked or no arrival. Saw %s" % [arrivals])
		quit(1)
		return
	print("FIRST_LAUNCH PASS ", path, " -> ui_accept -> ", arrivals[0])
	quit()
