extends Camera3D
## Inspection scene only. F6, use left/right to switch views.
const SHOTS = [
    [[39.65,-11.65,125.45],[30.26,-6.75,124.18],44],
    [[30,10.8,128.5],[26.15,-4.88,122.96],41],
    [[36.45,-15.58,124.97],[30.44,-7.12,124.14],42],
    [[41.23,-12.1,127.6],[29.58,-6.86,123.51],40],
    [[28,-9.5,145],[27.5,-8,122.5],51],
    [[35.4,-12.4,124.37],[30.5,-7.28,124.15],56]]
var index := 0
var active := false
var ink_enabled := true
var brush_enabled := true
func _ready() -> void:
    var level = get_parent()
    await level.playable
    level.player.place(Transform3D(Basis.IDENTITY,point([33.6,-12.4,123.])))
    level.player.visible=false
    level.get_node("Hud").visible=false
    near=.1
    far=2500
    choose(0)
    make_current()
    active=true
func point(p:Array) -> Vector3:
    return Vector3(-44.,p[2],-140.)+Vector3(.94174191,0.,-.336336397)*float(p[0])+Vector3(.336336397,0.,.94174191)*float(p[1])
func choose(i:int) -> void:
    index=posmod(i,SHOTS.size())
    var shot=SHOTS[index]
    fov=shot[2]
    global_position=point(shot[0])
    look_at(point(shot[1]))
    force_update_transform()
func _input(e:InputEvent) -> void:
    if active and e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_LEFT: choose(index-1)
        elif e.keycode==KEY_RIGHT: choose(index+1)
        elif e.keycode==KEY_I: set_ink(not ink_enabled)
        elif e.keycode==KEY_B: set_brush(not brush_enabled)
        else: return
        get_viewport().set_input_as_handled()

# Only the pavilion's silhouette and Fresnel-like edge wash change.
func set_ink(on:bool) -> void:
    var structure = get_parent().get_node("JeongjaD/Structure")
    if not structure.has_meta("fitted"): return
    ink_enabled=on
    for part in structure.find_children("*","MeshInstance3D",true,false):
        if part.name==&"Meok":
            part.visible=on
        else:
            for i in part.mesh.get_surface_count():
                var mat=part.get_active_material(i)
                if mat is ShaderMaterial: mat.set_shader_parameter("edge_ink",float(on))

# Control colour marks independently of outline width, visibility and lighting.
func set_brush(on:bool) -> void:
    var house = get_parent().get_node("JeongjaD")
    if not house.model.has_meta("fitted"): return
    brush_enabled=on
    for part in house.model.find_children("*","MeshInstance3D",true,false):
        if part.name==&"Meok": continue
        for i in part.mesh.get_surface_count():
            var mat=part.get_active_material(i)
            if mat is ShaderMaterial:
                mat.set_shader_parameter("paint_load",house.brush_strength if on else 0.)
