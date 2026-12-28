extends SceneTree
# Regression test for screen pass visibility and the optional B comparison modes.
signal settled
func _initialize():
    root.set_deferred('size',Vector2i(1280,720))
    run.call_deferred()

func settle():
    settled.emit()

func press(skin, code):
    var event = InputEventKey.new()
    event.keycode = code
    event.pressed = true
    skin._unhandled_key_input(event)

func check_state(skin, idx):
    assert(skin.brush_index == idx)
    assert(skin.brush_layer.visible == (idx != 0))
    assert(skin.brush_layer.get_child(0).material == skin.brush)
    assert(is_equal_approx(float(skin.brush.get_shader_parameter("strength")), [0.0,0.76,1.0][idx]))

func run():
    assert(not OS.has_environment("D_BRUSH"))
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    var p=m.player
    for i in 235:await process_frame
    var skin=m.piece("d_pine1").get_node("Skin")
    check_state(skin,0)
    assert(skin.active_style=="light")
    assert(skin.ink_layer and skin.eco_layer)
    assert(skin.shader_land.get_shader_parameter("muk"))
    var hud=m.get_node("Hud")
    assert(hud.visible)
    # Use the first crest camera pose from the paired footage.
    var cam=p.camera
    for tick in range(1,84):
        await physics_frame
        if tick==1:p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(146.)),Vector3(4.,122.,-150.7)))
        Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
        if tick>=3:aim(cam)
        await process_frame
    for i in 3:
        await physics_frame
        aim(cam)
        await process_frame
    settle.call_deferred()
    await settled
    check_state(skin,0)
    hud.visible=false
    RenderingServer.force_draw(false,0.05)
    var path=OS.get_environment("OUT")
    var unfiltered=root.get_texture().get_image()
    assert(unfiltered.save_png(path.path_join("default.png"))==OK)
    for code in [KEY_1,KEY_3,KEY_4,KEY_2]:
        press(skin,code)
        check_state(skin,0)
    assert(skin.active_style=="light")
    press(skin,KEY_B)
    check_state(skin,1)
    # Godot schedules a redraw when the hidden canvas is made visible.
    settle.call_deferred()
    await settled
    RenderingServer.force_draw(false,0.)
    var painted=root.get_texture().get_image()
    assert(painted.save_png(path.path_join("medium.png"))==OK)
    assert(painted.get_data()!=unfiltered.get_data())
    press(skin,KEY_B)
    check_state(skin,2)
    press(skin,KEY_B)
    check_state(skin,0)
    settle.call_deferred()
    await settled
    RenderingServer.force_draw(false,0.)
    assert(root.get_texture().get_image().save_png(path.path_join("return.png"))==OK)
    print("BRUSH_OK ",skin.season," initial=off styles=off B=medium,bold,off surface=on")
    quit()

func aim(cam):
    var turn=Vector2(rad_to_deg(angle_difference(deg_to_rad(146.),cam.yaw)),rad_to_deg(cam.pitch)+17.)
    var event=InputEventMouseMotion.new()
    event.screen_relative=turn/.12
    event.relative=event.screen_relative
    cam._input(event)
