extends SceneTree
# Teleport to d_w1_p8 exactly once. From then on, use ordinary input.
var m
var actor
var tick=0
var out=OS.get_environment("OUT")
var draws=DisplayServer.get_name()!="headless"
var phase=0
var failures=[]
var held_action=""
var t0=0
var snapped={}
const TAN=Vector3(.94174191,0.,-.336336397)
const ORIGIN=Vector3(-44.,0.,-140.)
func _initialize():
    run.call_deferred()

func note(id:String,s:Dictionary):
    var held=s.contacts.filter(func(limb):return limb.held).size()
    print("SAMPLE ",JSON.stringify({"id":id,"tick":tick,"phase":phase,"actor":str(actor.global_position),"u":(actor.global_position-ORIGIN).dot(TAN),"camera":str(actor.camera.global_position),"yaw":s.cam_yaw,"pitch":s.cam_pitch,"stamina":s.stamina,"state":s.state,"held":held,"wall":s.wall}))

func shot(id:String,s:Dictionary):
    if snapped.has(id):return
    snapped[id]=true
    note(id,s)
    if not draws:return
    if actor.camera!=root.get_camera_3d() or not m.get_node("Hud").visible:
        failures.append("camera or HUD missing")
        return
    RenderingServer.force_draw(false,0.0)
    var img=root.get_texture().get_image()
    if img.save_png(out.path_join(id+".png"))!=OK:
        failures.append("capture failed")

func drive(key):
    if held_action==key:return
    if held_action!="":Input.action_release(held_action)
    held_action=key
    if key!="":Input.action_press(key)

func step(next):
    drive("")
    phase=next
    t0=tick

func run():
    if change_scene_to_file("res://maps/d.tscn")!=OK:
        quit(2)
        return
    await scene_changed
    m=current_scene
    if not m.snapshot().playable:await m.playable
    actor=m.player
    for i in 90:await process_frame
    await physics_frame
    actor.place(Transform3D(Basis(Vector3.UP,deg_to_rad(19.65)),m.anchor("d_w1_p8")))
    for i in 3820:
        await process_frame
        await physics_frame
        tick+=1
        var s=actor.snapshot()
        var y=actor.global_position.y
        var u=(actor.global_position-ORIGIN).dot(TAN)
        if tick%100==0:note("state",s)
        if y<79.:
            failures.append("fell")
            break
        if s.state=="climb" and s.contacts.filter(func(limb):return limb.held).size()<2:
            failures.append("fewer than two limb contacts")
            break
        match phase:
            0:
                if tick>=27:
                    shot("start",s)
                    step(1)
            1:
                drive("move_forward")
                if s.state=="climb" and y>=82.51:
                    step(2)
            2:
                drive("move_left")
                if u<21.3:shot("east",s)
                if u<16.71:shot("middle",s)
                if u<11.31:shot("west",s)
                if u<6.87:step(3)
            3:
                drive("move_forward")
                if s.state=="ground" and y>85.5:step(4)
            4:
                if tick-t0==47:shot("rest9",s)
                if tick-t0>=150:step(5)
            5:
                drive("move_forward")
                if y>=91. and s.state=="climb":step(6)
            6:
                if u<7.36:drive("move_right")
                else:step(7)
            7:
                drive("move_forward")
                if y>97.:shot("climb10",s)
                if s.state=="ground" and y>103.5:step(8)
            8:
                if tick-t0==47:shot("rest10",s)
                if tick-t0>=150:step(9)
            9:
                drive("move_forward")
                if y>=113.:shot("crest",s)
                if s.state=="ground" and y>120.5:step(10)
            10:
                if tick-t0>=48:
                    shot("rim",s)
                    break
        if tick-t0>1180:
            failures.append("no progress")
            break
    drive("")
    if not snapped.has("rim"):failures.append("rim missing")
    print("TRAVERSE ",tick," frames ",snapped.keys()," failures ",failures)
    quit(0 if failures.is_empty() else 1)
