extends SceneTree
# Inspect the actual placement tables before rendering. Headless MultiMesh
# readback is a stub, so the profile is read from the same per-root sidecar
# used in Field.commit(), not from a dummy renderer.
const Field = preload("res://art/d/field.gd")
const Ground = preload("res://src/geo/ground.gd")
const MapD = preload("res://maps/d_data.gd")
var surface = Field.new()
var ground = Ground.new()
var loaded := {}

func emit(out: FileAccess, stage: int) -> bool:
    var lod := mini(stage,2)
    var distant := stage==3
    var tables := {}
    for tile in surface.ledger:
        var id := Vector2i(int(tile.get_slice(",",0)),int(tile.get_slice(",",1)))
        surface.plant_rows(tables,id,lod,distant)
    for model: String in tables:
        var family := model.get_slice("_",0)
        if family in Field.STONES: continue
        if model.get_slice_count("_")!=3 or model.get_slice("_",1)!=str(lod):
            push_error("Unexpected tree key "+model)
            return false
        if not loaded.has(model):
            var folder := "res://art/d/birch/" if family=="birch" else "res://plants/"
            if not ResourceLoader.exists(folder+model+".res"):
                push_error("Missing mesh "+model)
                return false
            loaded[model]=true
        for pose: Transform3D in tables[model]:
            var p := pose.origin
            var point := Vector2(p.x,p.z)
            var slot: Array = surface.silhouettes.get(point,[])
            var profile := 0 if slot.is_empty() else int(slot[4])
            var scale_y := pose.basis.y.length()
            var yaw := atan2(pose.basis.z.x,pose.basis.z.z)
            var expected := Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_y)
            if not expected.is_equal_approx(pose.basis):
                push_error("Non-upright or non-uniform transform at "+str(point))
                return false
            out.store_csv_line(PackedStringArray([surface.season,str(stage),model,
                str(p.x),str(p.z),str(p.y),str(scale_y),str(yaw),str(profile)]))
    return true

func _initialize():
    var target := OS.get_environment("TREE_AUDIT_OUTPUT")
    if target.is_empty() or FileAccess.file_exists(target) or not surface.eco_layer:
        push_error("Use run.sh with a new temporary file and D_ECO enabled.")
        quit(1)
        return
    var out := FileAccess.open(target,FileAccess.WRITE)
    out.store_line("season,stage,model,x,z,y,scale,yaw,profile")
    ground.setup(MapD.DATA)
    surface.ground=ground
    surface.ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json"))
    for season in ["spring","summer","autumn","winter"]:
        surface.season=season
        surface.autumn=season=="autumn"
        surface.winter=season=="winter"
        for stage in 4:
            if not emit(out,stage):
                quit(1)
                return
    print("Placement tables sampled for 4 seasons, 3 LODs and distant ownership. Mesh keys ",loaded.size())
    out.close()
    surface.scenery.free()
    surface.valley.free()
    surface.highland.free()
    surface.water_fx.free()
    surface.free()
    quit()
