extends SceneTree
# Diagnostic orthographic contact sheets: one family per frame,
# variants down and LODs across. Reads an imported, disposable D copy.
const PITCH=-8.
const SPAN=13.
const N=224
const DIST=31.
const KEY=Color("ff00ff")
const PROFILES=[
    ["pine","summer"],["pine","winter"],["cherry","spring"],
    ["oak","summer"],["maple","autumn"],["gold","autumn"],
    ["birch","summer"],["birch","winter"],["birch","spring"]
]
const ANGLES=[17.,112.]
var camera=Camera3D.new()
var panels=[]
var inventory={}
var textures={}
var shots=[]

func _initialize():
    start.call_deferred()

func note(path,mesh):
    if path in inventory:return
    var item={"path":path,"surfaces":mesh.get_surface_count(),"sha256":FileAccess.get_sha256(path)}
    var count=0
    var vertices=0
    for i in mesh.get_surface_count():
        var data=mesh.surface_get_arrays(i)
        var triangles=data[Mesh.ARRAY_INDEX].size()/3
        var mat=mesh.surface_get_material(i)
        item["material"+str(i)]=mat.resource_path
        item["triangles"+str(i)]=triangles
        count+=triangles
        vertices+=data[Mesh.ARRAY_VERTEX].size()
    item.triangles=count
    item.vertices=vertices
    inventory[path]=item

func finish(path,data):
    var f=FileAccess.open(path,FileAccess.WRITE)
    f.store_string(JSON.stringify(data,"  "))
    f.close()

func swatch(original,family,season,layer):
    var key=original.resource_path+":"+season
    if key in textures:return textures[key]
    var material=original.duplicate()
    var params={}
    for entry in original.shader.get_shader_uniform_list():
        var value=original.get_shader_parameter(entry.name)
        if value!=null:params[entry.name]=value
    if family!="birch":
        var dir="snow" if season=="winter" else "looks/light"
        material.shader=load("res://art/d/%s/%s.gdshader"%[dir,"wood" if layer==0 else "leaves"])
    for entry in material.shader.get_shader_uniform_list():
        var arg=entry.name
        if arg in params:material.set_shader_parameter(arg,params[arg])
        match str(arg):
            "autumn","winter","spring":material.set_shader_parameter(arg,season==str(arg))
            "wind":material.set_shader_parameter(arg,0.)
            "actor_base":material.set_shader_parameter(arg,Vector3(0.,-1000.,0.))
    textures[key]=material
    return material

func start():
    if root.has_node("Veil"):root.get_node("Veil").free()
    var dir=OS.get_cmdline_user_args()[0]
    var dome=WorldEnvironment.new()
    var sky=Environment.new()
    sky.background_mode=Environment.BG_COLOR
    sky.background_color=KEY
    sky.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
    dome.environment=sky
    root.add_child(dome)
    root.add_child(camera)
    camera.current=true
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=SPAN*3.
    var light=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-49.,-44.,0.)
    light.shadow_enabled=false
    root.add_child(light)
    for i in 9:
        var object=MeshInstance3D.new()
        root.add_child(object)
        panels.append(object)
    var special="res://art/d/looks/maple_0_1.res"
    note(special,load(special))
    for profile in PROFILES:
        var family=profile[0]
        var season=profile[1]
        var prefix="art/d/birch" if family=="birch" else "plants"
        var modelset=[]
        for variant in 3:
            for lod in 3:
                var obj=panels[variant*3+lod]
                var path="res://%s/%s_%d_%d.res"%[prefix,family,lod,variant]
                var mesh=load(path)
                obj.mesh=mesh
                note(path,mesh)
                modelset.append(path)
                for layer in mesh.get_surface_count():
                    obj.set_surface_override_material(layer,swatch(mesh.surface_get_material(layer),family,season,layer))
        for angle in ANGLES:
            camera.rotation_degrees=Vector3(PITCH,angle,0.)
            camera.position=Vector3(0.,4.1,0.)+camera.basis.z*DIST
            for variant in 3:
                for lod in 3:
                    var obj=panels[variant*3+lod]
                    obj.position=SPAN*(camera.basis.x*(lod-1)+camera.basis.y*(1-variant))
            for tick in 2:await process_frame
            RenderingServer.force_draw(false,0.0)
            var img=root.get_texture().get_image()
            var filename="%s-%s-%d.png"%[family,season,int(angle)]
            if img.get_size()!=Vector2i(N*3,N*3) or img.save_png(dir.path_join(filename))!=OK:
                quit(3)
                return
            shots.append({"image":filename,"family":family,"season":season,"angle":angle,"paths":modelset})
            print("SHEET ",filename)
    finish(dir.path_join("frames.json"),{"shots":shots,"inventory":inventory,"slot_px":N,
        "pitch":PITCH,"span_m":SPAN,"center_distance_m":DIST,"godot":Engine.get_version_info().string})
    quit()
