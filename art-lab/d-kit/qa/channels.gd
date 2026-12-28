extends SceneTree
# Diagnostic only. Attach probes to loaded material code in memory, never save it.
signal after_idle
var path=OS.get_environment("OUT")
func _initialize():
    root.set_deferred("size",Vector2i(1280,720))
    run.call_deferred()

func idle():
    after_idle.emit()

func capture(cam,tag):
    RenderingServer.force_draw(false,0.0)
    var img=root.get_texture().get_image()
    if img.get_size()!=Vector2i(1280,720) or img.save_png(path.path_join(tag+".png"))!=OK:
        quit(3)
    print("PLATE ",tag," ",cam.global_position," ",cam.global_rotation_degrees," ",Engine.get_physics_frames())

func probed(src: String):
    var include="res://art/d/view/jun.gdshaderinc"
    var brush=FileAccess.get_file_as_string(include)
    var report="""
    // False colour. Sample the live stroke fields immediately before the final mix.
    vec3 neutral = vec3(.956,.936,.874);
    vec3 blue_ink = vec3(.046,.154,.314);
    vec3 green_ink = vec3(.008,.389,.286);
    vec3 plate = neutral;
    float needle = pair.x*stone*(.64+.36*bank);
    float spots = mi.x*clump;
    if (reveal == 1) {
        plate = mix(plate,blue_ink,.92*stone);
        plate = mix(plate,green_ink,clamp(1.42*clump,0.,.94));
    } else {
        plate = mix(plate,blue_ink,clamp(needle*1.72,0.,1.));
        plate = mix(plate,green_ink,clamp(spots*1.92,0.,1.));
    }
    return plate;
"""
    assert(brush.contains("return col;"))
    brush="uniform int reveal = 1;\n"+brush.replace("return col;",report)
    src=src.replace('#include "'+include+'"',brush)
    if src.contains("ALBEDO=tone;"):
        src=src.replace("    float white=smoothstep(.22,.37","    vec3 readout=dye;\n        float white=smoothstep(.22,.37")
        # No fog, highlights or colour correction on the instrumented return.
        src=src.substr(0,src.find("    vec3 readout=dye;"))+"}\n ALBEDO=dye;\n}\n"
    else:
        src=src.substr(0,src.find("col=geology("))+src.substr(src.find("col=geology(")).get_slice(";",0)+";\n }\n ALBEDO=vec3(0.);\n EMISSION=col;\n}\n"
    return src

func run():
    var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SAMPLES")))
    var r
    for row in rows:
        if row[0]==OS.get_environment("PICK"):r=row
    assert(r)
    change_scene_to_file("res://maps/d.tscn")
    await scene_changed
    var m=current_scene
    if not m.snapshot().playable:await m.playable
    var p=m.player
    for i in 235:await process_frame
    var x=float(r[1])
    var z=float(r[2])
    var y=m.ground.height(x,z) if r.size()<6 else float(r[5])
    var direction="look_up" if r[4]>0 else "look_down"
    for tick in range(1,84):
        await physics_frame
        if tick==1:p.place(Transform3D(Basis(Vector3.UP,deg_to_rad(r[3])),Vector3(x,y,z)))
        if tick==6 and r[4]!=0:Input.action_press(direction,0.55)
        if tick==6+abs(r[4]) and r[4]!=0:Input.action_release(direction)
        await process_frame
    idle.call_deferred()
    await after_idle
    var cam=p.camera
    assert(cam==root.get_camera_3d())
    var frame=Engine.get_physics_frames()
    capture(cam,"scene")
    var skin=m.piece("d_pine1").get_node("Skin")
    var mats=[skin.shader_land,skin.shader_rock]
    for mountain in skin.scenery.get_node("DistantSpurs").get_children():
        mats.append(mountain.material_override)
    var used=[]
    for mat in mats:
        if mat.shader not in used:
            used.append(mat.shader)
            var code=mat.shader.code
            assert(code.contains("jun.gdshaderinc"))
            mat.shader.code=probed(code)
        mat.set_shader_parameter("muk",true)
    var blank=Environment.new()
    blank.background_mode=Environment.BG_COLOR
    blank.background_color=Color(.956,.936,.874,1.)
    cam.environment=blank
    for layer in root.find_children("*","CanvasLayer",true,false):layer.visible=false
    for item in root.find_children("*","CanvasItem",true,false):item.visible=false
    cam.cull_mask=1<<19
    var matches=0
    for node in root.find_children("*","GeometryInstance3D",true,false):
        if node.material_override in mats:
            node.layers=1<<19
            matches+=1
    print("PROBE surfaces ",matches)
    for probe in [1,2]:
        for mat in mats:mat.set_shader_parameter("reveal",probe)
        capture(cam,"zones" if probe==1 else "marks")
        assert(Engine.get_physics_frames()==frame)
    quit()
