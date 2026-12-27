extends SceneTree
# Original orthographic contact sheets driven by the latest D-map models.
const KEYS=["zelkova","hornbeam","willow","talus","gravel","bedrock","tor","rockfern","clubmat","hosta","rhodo","daylily","maple","slab","reed","pine","birch","bamboo","berry","cherry","oak","gold","azalea","fern","grass","silver","flower","yellow","stream","shard"]
const TREES=["zelkova","hornbeam","willow","birch","pine","cherry","oak","maple","gold","bamboo"]
const ROCKS=["talus","gravel","bedrock","tor","slab","stream","shard"]
const TURNS=[-19.,13.,39.,-82.]
const MAT_DIR="res://art/d/looks/light/"
const FLOOR="""
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform vec4 anchors;
uniform vec4 sizes;
varying vec3 wpos;
varying float shade_weight;
void vertex(){ wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
    float soak=0.;
    for(int i=0;i<4;i++){
        if(sizes[i]>0.){
            vec2 d=(wpos.xz-vec2(anchors[i],0.))/sizes[i];
            float r=dot(d,d);
            soak+=.17*exp(-r*1.87)+.12*exp(-r*.423);
        }
    }
    vec2 uv=2.*abs(SCREEN_UV-.5);
    float edge=1.-smoothstep(.72,.975,max(uv.x,uv.y));
    shade_weight=edge;
    ALBEDO=vec3(1.);
    EMISSION=vec3(.973,.957,.911)-vec3(.228,.216,.190)-vec3(1.,.98,.83)*soak*edge;
}
void light(){DIFFUSE_LIGHT+=mix(1.,ATTENUATION,shade_weight)*vec3(.0363,.03438,.03024);}
"""
var camera=Camera3D.new()
var sun=DirectionalLight3D.new()
var ground=MeshInstance3D.new()
var floor_mat=ShaderMaterial.new()
var prepared={}
var records=[]
var out=OS.get_environment("OUT")

func _initialize():
    begin.call_deferred()

func attach_lamps():
    var sky=WorldEnvironment.new()
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("faf7ee")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
    sky.environment=env
    root.add_child(sky)
    root.add_child(sun)
    sun.light_specular=0.
    sun.shadow_enabled=true
    sun.shadow_opacity=.85
    sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.rotation_degrees=Vector3(-66.,-36.,0.)
    var fill=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-24.,-211.,0.)
    fill.light_energy=.3
    fill.light_specular=0.
    root.add_child(fill)
    var s=Shader.new()
    s.code=FLOOR
    floor_mat.shader=s
    var plane=PlaneMesh.new()
    plane.size=Vector2(1.,1.)
    ground.mesh=plane
    ground.material_override=floor_mat
    ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(ground)
    root.add_child(camera)
    camera.current=true

func dress(mat,fall):
    if not mat is ShaderMaterial:return
    var filename=mat.shader.resource_path.get_file()
    if not prepared.has(mat) and mat.shader.resource_path.begins_with("res://src/"):
        var dictionary={}
        for uniform in mat.shader.get_shader_uniform_list():
            var arg=mat.get_shader_parameter(uniform.name)
            if arg!=null:dictionary[uniform.name]=arg
        mat.shader=load(MAT_DIR+filename)
        for arg in dictionary:mat.set_shader_parameter(arg,dictionary[arg])
    prepared[mat]=true
    for field in mat.shader.get_shader_uniform_list():
        match str(field.name):
            "autumn":mat.set_shader_parameter(field.name,fall)
            "winter","spring":mat.set_shader_parameter(field.name,false)
            "wind":mat.set_shader_parameter(field.name,0.)

func paths(k):
    if k in ["bamboo","berry"]:return ["res://art/d/looks/"+k+".res"]
    var src="res://plants/"+k+"_0_"
    if k in ROCKS:src="res://art/d/stone/"+k+"_"
    if k in ["birch","reed"]:src="res://art/d/"+k+"/"+k+"_0_"
    var all=[]
    for i in 3:all.append(src+str(i)+".res")
    if k=="maple":all.append("res://art/d/looks/maple_0_1.res")
    return all

func arrange(key):
    var row=Node3D.new()
    root.add_child(row)
    var pitch=deg_to_rad(8. if key in TREES else (24. if key in ROCKS else 17.))
    if key in ["fern","rockfern","clubmat"]:pitch=deg_to_rad(49.)
    if key in ["flower","yellow","hosta","daylily"]:pitch=deg_to_rad(25.)
    if key in ["gravel","talus","bedrock"]:pitch=deg_to_rad(38.)
    if key=="silver":pitch=deg_to_rad(11.)
    var view=Basis(Vector3.RIGHT,-pitch)
    var low=0.
    var high=.01
    var total=0.
    var layouts=[]
    var files=paths(key)
    var i=0
    var max_span=0.
    for path in files:
        var mesh: ArrayMesh=load(path)
        var object=MeshInstance3D.new()
        object.mesh=mesh
        var angle=TURNS[i] if files.size()>1 else 12.
        var basis=Basis(Vector3.UP,deg_to_rad(angle))
        var to_camera=view.transposed()*basis
        var left=INF
        var right=-INF
        for index in mesh.get_surface_count():
            dress(mesh.surface_get_material(index),key in ["maple","gold","silver","reed"])
            var pts=mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
            for pt in pts:
                if pt.y<-.01:continue
                var q=to_camera*pt
                left=minf(q.x,left)
                right=maxf(q.x,right)
                low=minf(low,q.y)
                high=maxf(high,q.y)
        var span=right-left
        max_span=maxf(max_span,span)
        layouts.append([object,basis,left,span,angle])
        row.add_child(object)
        total+=span
        i+=1
    var gap=.08*max_span
    total+=gap*(i-1)
    var height=maxf((high-low)/.835,total/2.4/.91)
    if i>1:
        var slack=height*2.4*.88-total
        if slack>0.:
            var used=minf(slack,(i-1)*max_span*.41)
            total+=used
            gap+=used/(i-1)
    var cursor=-total/2.
    var anchors=Vector4.ZERO
    var sizes=Vector4.ZERO
    var turns=[]
    i=0
    for layout in layouts:
        var pos=cursor-layout[2]
        layout[0].transform=Transform3D(layout[1],Vector3(pos,0,0))
        anchors[i]=pos
        sizes[i]=layout[3]*(.146 if key in TREES else (.35 if key in ROCKS else .226))
        turns.append(layout[4])
        cursor+=layout[3]+gap
        i+=1
    floor_mat.set_shader_parameter("anchors",anchors)
    floor_mat.set_shader_parameter("sizes",sizes)
    ground.scale=Vector3.ONE*height*22.
    var depth=maxf(maxf(height*.87,max_span*1.07), ((height-high)*.54+.15*height)/sin(pitch))
    var center=Vector3.UP*((low+high)*.5/cos(pitch))
    camera.transform=Transform3D(view,center+depth*view.z)
    camera.set_orthogonal(height,.01,depth+height*7.)
    sun.directional_shadow_max_distance=depth+height*.81
    var record={"key":key,"paths":files,"turns_deg":turns,"view_height_m":height,"pitch_deg":rad_to_deg(pitch)}
    records.append(record)
    return row

func begin():
    if root.has_node("Veil"):root.get_node("Veil").hide()
    root.size=Vector2i(1920,800)
    attach_lamps()
    var requested=OS.get_cmdline_user_args()
    for key in KEYS:
        if requested.size()>0 and key not in requested:continue
        var row=arrange(key)
        await process_frame
        await process_frame
        RenderingServer.force_draw(false,0.0)
        var photo=root.get_texture().get_image()
        if photo.get_size()!=Vector2i(1920,800) or photo.save_png(out.path_join(key+".png"))!=OK:
            quit(2)
            return
        print("saved ",key)
        row.free()
    var f=FileAccess.open(out.path_join("views.json"), FileAccess.WRITE)
    f.store_string(JSON.stringify(records,"  "))
    f.close()
    quit(0)
