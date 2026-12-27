extends SceneTree
# Diagnostic only. Compare the projected woody and leafy silhouettes at the
# same scale, fixed camera, no wind. This is separate from the D map views.
const N:=240
const FAMILIES=["pine","cherry","maple","gold","oak"]
const FACE=Vector3(-8.,17.,0.)
const CENTER=Vector3(0.,4.1,0.)
const SPAN=13.0
const KEY=Color("f91efe")
const PEN="res://art/d/looks/light/"
var dest=""
var cam=Camera3D.new()
var samples=[]

func _initialize():
    start.call_deferred()

func start():
    if root.has_node("Veil"):root.get_node("Veil").free()
    dest=OS.get_cmdline_user_args()[0]
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=KEY
    env.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
    var dome=WorldEnvironment.new()
    dome.environment=env
    root.add_child(dome)
    root.add_child(cam)
    cam.current=true
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=SPAN
    cam.rotation_degrees=FACE
    cam.position=CENTER+cam.basis.z*37.
    var light=DirectionalLight3D.new()
    root.add_child(light)
    light.rotation_degrees=Vector3(-49.,-44.,0.)
    for lod in 3:
        var object=MeshInstance3D.new()
        object.position=cam.basis.x*SPAN*(lod-1)
        root.add_child(object)
        samples.append(object)
    var data=[]
    for family in FAMILIES:
        for i in 3:
            for lod in 3:
                var obj=samples[lod]
                obj.mesh=load("res://plants/%s_%d_%d.res"%[family,lod,i])
                for s in 2:
                    var texture=obj.mesh.surface_get_material(s).duplicate()
                    texture.shader=load(PEN+("wood" if s==0 else "leaves")+".gdshader")
                    if s==1:texture.set_shader_parameter("wind",0.)
                    obj.set_surface_override_material(s,texture)
            for k in 2:await process_frame
            RenderingServer.force_draw(false,0.0)
            var img=root.get_texture().get_image()
            if img.get_size()!=Vector2i(N*3,N):
                quit(4)
                return
            img.save_png(dest.path_join("%s_%d.png"%[family,i]))
            var entry=measure(img)
            entry["kind"]=family
            entry["variant"]=i
            data.append(entry)
            print("TREE ",entry)
    var file=FileAccess.open(dest.path_join("lod.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify({"resolution":N,"span_m":SPAN,"camera_deg":str(FACE),"rows":data},"  "))
    file.close()
    quit()

func measure(img):
    var near=0
    var mid=0
    var far=0
    var nm=0
    var mf=0
    var nf=0
    for y in N:
        for x in N:
            var a=inside(img.get_pixel(x,y))
            var b=inside(img.get_pixel(x+N,y))
            var c=inside(img.get_pixel(x+N*2,y))
            near+=int(a)
            mid+=int(b)
            far+=int(c)
            nm+=int(a and b)
            mf+=int(b and c)
            nf+=int(a and c)
    return {
        "pixels":[near,mid,far],
        "iou_01":snappedf(float(nm)/maxi(1,near+mid-nm),.001),
        "iou_12":snappedf(float(mf)/maxi(1,mid+far-mf),.001),
        "iou_02":snappedf(float(nf)/maxi(1,near+far-nf),.001)
    }

func inside(c):
    return not (c.r>.8 and c.g<.30 and c.b>.8)
