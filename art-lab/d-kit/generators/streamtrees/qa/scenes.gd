extends SceneTree
# Contact sheet only. Variants down the rows. LODs across the columns.
const WIDTH=810
const KEY=Color("f7f4ec")
const FAMILIES=["zelkova","hornbeam","willow"]
const SEASONS=["summer","autumn","winter","spring"]
var camera=Camera3D.new()
var panels=[]
var inventory={}
var materials={}
var shots=[]
var errors=[]

func _initialize():
    start.call_deferred()

func note(path,mesh,family,variant,lod):
    if path in inventory:return
    var item={"path":path,"surfaces":mesh.get_surface_count(),"sha256":FileAccess.get_sha256(path),
              "species":family,"shape":variant,"lod":lod}
    if item.surfaces!=2:errors.append(path+" needs two surfaces")
    var count=0
    var vertices=0
    for i in mesh.get_surface_count():
        var data=mesh.surface_get_arrays(i)
        var triangles=data[Mesh.ARRAY_INDEX].size()/3
        var mat=mesh.surface_get_material(i)
        var pos=data[Mesh.ARRAY_VERTEX] as PackedVector3Array
        if mat.resource_path!=("res://plants/%s.tres"%["gorge_bark" if i==0 else family]):
            errors.append(path+" wrong material binding")
        if data[Mesh.ARRAY_NORMAL].size()!=pos.size() or data[Mesh.ARRAY_COLOR].size()!=pos.size() or data[Mesh.ARRAY_TEX_UV].size()!=pos.size():
            errors.append(path+" incomplete vertex attributes")
        item["material"+str(i)]=mat.resource_path
        item["triangles"+str(i)]=triangles
        count+=triangles
        vertices+=pos.size()
    item.triangles=count
    item.vertices=vertices
    item["aabb"]=str(mesh.get_aabb())
    inventory[path]=item

func swatch(original,season):
    var key=original.resource_path+":"+season
    if key in materials:return materials[key]
    var material=original.duplicate()
    for entry in material.shader.get_shader_uniform_list():
        match str(entry.name):
            "autumn","winter","spring":material.set_shader_parameter(entry.name,season==str(entry.name))
            "wind":material.set_shader_parameter(entry.name,0.)
    materials[key]=material
    return material

func start():
    if root.has_node("Veil"):root.get_node("Veil").free()
    var args=OS.get_cmdline_user_args()
    var dir=args[0]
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
    var light=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-49.,-44.,0.)
    light.shadow_enabled=false
    root.add_child(light)
    for i in 9:
        var object=MeshInstance3D.new()
        root.add_child(object)
        panels.append(object)
    for season in SEASONS:
        if args.size()>1 and season not in args:continue
        for family in FAMILIES:
            var modelset=[]
            var span=14.85 if family=="zelkova" else 11.74
            camera.size=span*3.
            for variant in 3:
                for lod in 3:
                    var obj=panels[variant*3+lod]
                    var path="res://plants/%s_%d_%d.res"%[family,lod,variant]
                    var mesh=load(path)
                    obj.mesh=mesh
                    note(path,mesh,family,variant,lod)
                    modelset.append(path)
                    for layer in mesh.get_surface_count():
                        obj.set_surface_override_material(layer,swatch(mesh.surface_get_material(layer),season))
            var angle=17.
            camera.rotation_degrees=Vector3(-7.,angle,0.)
            camera.position=Vector3(0.,3.63 if family=="willow" else 4.65,0.)+camera.basis.z*31.
            for variant in 3:
                for lod in 3:
                    var obj=panels[variant*3+lod]
                    obj.position=span*(camera.basis.x*(lod-1)+camera.basis.y*(1-variant))
            for tick in 2:await process_frame
            RenderingServer.force_draw(false,0.0)
            var img=root.get_texture().get_image()
            var filename="%s-%s.png"%[family,season]
            if img.get_size()!=Vector2i(WIDTH,WIDTH) or img.save_png(dir.path_join(filename))!=OK:
                quit(3)
                return
            shots.append({"image":filename,"family":family,"season":season,"angle":angle,"paths":modelset})
            print("SHEET ",filename)
    var f=FileAccess.open(dir.path_join("frames.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify({"shots":shots,"inventory":inventory,"slot_px":WIDTH/3,
        "errors":errors,"godot":Engine.get_version_info().string},"  "))
    f.close()
    quit(0 if errors.is_empty() else 1)
