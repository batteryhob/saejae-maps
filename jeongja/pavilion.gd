extends Node3D
## Add this scene once the map's cliff collisions are ready. The model stays upright.
const Mount = preload("jeongja_fit.gd")
const Pigments = preload("paint.gd")
const Ink = preload("res://art/shared/season/ink.gd")
@export var cel_shading := true
@export var use_ink := true
@export_range(0.,2.,.05) var brush_strength := 1.
@export var fit_ledge := false
@export_flags_3d_physics var cap_layer := 1
@onready var model: Node3D = $Structure
func _ready() -> void:
    if fit_ledge:
        var level := get_parent()
        if level.has_signal("playable") and level.has_method("snapshot"):
            if not level.has_node("Pieces") or not level.has_node("Props") or not level.call("snapshot").get("playable",false):
                await Signal(level, "playable")
        await get_tree().physics_frame
        await get_tree().physics_frame
    var measure := _cap if fit_ledge else _flat
    if fit_ledge:
        for xz in Mount.CENTERS + [Vector2(-.84,2.60), Vector2(0,2.60), Vector2(.84,2.60)]:
            var w := model.to_global(Vector3(xz.x,0,xz.y))
            var h := _cap(w.x,w.z)
            if not is_finite(h) or h > w.y+.26 or h < w.y-.6:
                push_warning("Jeongja needs the cliff collision beneath all six plinths and both steps. Keeping level feet.")
                measure=_flat
                break
    Mount.apply(model,measure,Ink.new() if use_ink else null)
    if cel_shading: Pigments.paint(model,use_ink,brush_strength)
func _flat(_x:float,_z:float) -> float:
    return model.global_position.y
func _cap(x:float,z:float) -> float:
    var origin:=Vector3(x,model.global_position.y,z)
    var ray:=PhysicsRayQueryParameters3D.create(origin+Vector3.UP*2.5,origin-Vector3.UP*2.8,cap_layer)
    var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
    return hit.position.y if hit else INF
