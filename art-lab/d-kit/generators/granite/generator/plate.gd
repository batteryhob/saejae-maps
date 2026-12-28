extends SceneTree
# Controlled render of model swatches. No level, HUD or game scripts are loaded.
const STYLE = {
    "talus":[29.,.023,[-11.,16.,-8.]],
    "gravel":[46.,.008,[8.,-13.,4.]],
    "tor":[21.,.048,[19.,-8.,11.]],
    "bedrock":[35.,.028,[9.,-13.,5.]]
}
const OLD = {
    "slab":[31.,.048,[2.,-7.,11.]],
    "stream":[34.,.048,[4.,-7.,6.]],
    "shard":[21.,.048,[6.,-8.,16.]]
}
const GROUND = """
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper: filter_linear_mipmap,repeat_enable;
uniform vec3 widths;
uniform float span;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    vec2 p=world.xz/span;
    float ink=.0;
    for(int i=0;i<3;i++){
        vec2 q=(p-vec2((float(i)-1.)*1.14,0.))/vec2(widths[i],widths[i]*.56);
        float d=dot(q,q);
        ink+=.078*(1.-smoothstep(.21,1.71,d))+.023*(1.-smoothstep(.5,2.38,d));
    }
    float brush=(texture(paper,p*vec2(.36,.86)).r-.57);
    float fibres=(texture(paper,p*vec2(1.63,2.88)).r-.57);
    ALBEDO=vec3(1.);
    EMISSION=vec3(.618,.611,.581)+.022*brush+.025*fibres-vec3(.78,.93,.91)*ink;
}
void light(){
    DIFFUSE_LIGHT+=vec3(.037,.036,.035)*smoothstep(.08,.72,ATTENUATION);
}
"""
var sheet=MeshInstance3D.new()
var paint=ShaderMaterial.new()
var camera=Camera3D.new()
var sun=DirectionalLight3D.new()
var folder=OS.get_environment("OUT")
var settings=OS.get_environment("SEASONS")
var width=1536
var records=[]

func _initialize():
    begin.call_deferred()

func lights():
    var sky=WorldEnvironment.new()
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("f1eee4")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
    sky.environment=env
    root.add_child(sky)
    var sh=Shader.new()
    sh.code=GROUND
    paint.shader=sh
    paint.set_shader_parameter("paper",load("res://art/hanji.png"))
    sheet.mesh=PlaneMesh.new()
    sheet.mesh.size=Vector2(70.,70.)
    sheet.material_override=paint
    sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(sheet)
    root.add_child(camera)
    camera.current=true
    sun.shadow_enabled=true
    sun.shadow_opacity=.86
    sun.shadow_normal_bias=.076
    sun.shadow_bias=.013
    sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.rotation_degrees=Vector3(-57.,-37.,0.)
    sun.light_specular=0.
    root.add_child(sun)
    var fill=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-21.,-212.,0.)
    fill.light_energy=.24
    fill.light_specular=0.
    root.add_child(fill)

func arrange(family:String,season:String):
    var row=Node3D.new()
    root.add_child(row)
    var spec=STYLE[family] if STYLE.has(family) else OLD[family]
    var pitch=deg_to_rad(spec[0])
    var view=Basis(Vector3.RIGHT,-pitch)
    var low=INF
    var high=-INF
    var wings=[]
    for i in 3:
        var name=family+"_"+str(i)
        var object=MeshInstance3D.new()
        object.mesh=load("res://art/d/stone/"+name+".res")
        var stone=object.mesh.surface_get_material(0)
        stone.set_shader_parameter("winter",season=="winter")
        stone.set_shader_parameter("autumn",season=="autumn")
        var turn=Basis(Vector3.UP,deg_to_rad(spec[2][i]))
        var x=(i-1)*1.14
        object.transform=Transform3D(turn,Vector3(x,-spec[1],0.))
        row.add_child(object)
        for v in object.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
            var p=object.transform*v
            if p.y<-.01:continue
            var screen=view.transposed()*p
            low=minf(low,screen.y)
            high=maxf(high,screen.y)
        wings.append(.42 if family!="gravel" else .287)
    var size=maxf(1.17,(high-low)/.81)
    var anchor=Vector3.UP*(low+high)*.5/cos(pitch)
    camera.transform=Transform3D(view,anchor+view.z*4.)
    camera.set_orthogonal(size,.02,12.)
    sun.directional_shadow_max_distance=5.8
    paint.set_shader_parameter("widths",Vector3(wings[0],wings[1],wings[2]))
    paint.set_shader_parameter("span",1.)
    records.append({"group":family,"season":season,"pitch_deg":spec[0],"inset":spec[1],"yaw_deg":spec[2],"view_height":size,"centres":[-1.14,0.,1.14]})
    return row

func begin():
    var target=Vector2i(width,width/3)
    root.size=target
    root.msaa_3d=Viewport.MSAA_4X
    lights()
    if settings=="":settings="summer"
    for season in settings.split(","):
        var groups=STYLE.keys()
        if OS.get_environment("CATALOG")=="yes":groups.append_array(OLD.keys())
        for family in groups:
            var specimen=arrange(family,season)
            await process_frame
            await process_frame
            RenderingServer.force_draw(false,0.)
            var img=root.get_texture().get_image()
            var path=folder.path_join(season+"-"+family+".png")
            if img.get_size()!=target or img.save_png(path)!=OK:
                push_error("Could not save "+path)
                quit(1)
                return
            print("RENDER ",season," ",family)
            specimen.free()
    var f=FileAccess.open(folder.path_join("views.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify(records,"  "))
    f.close()
    quit()
