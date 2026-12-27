extends SceneTree
# No scene loading. Use the same height triangles and field.commit() as the
# playable D map. Only GL Compatibility provides useful custom data readback.
const Field = preload("res://art/d/field.gd")
const Ground = preload("res://src/geo/ground.gd")
const TILES = [Vector2i(-8,-37), Vector2i(-13,-38), Vector2i(10,2)]
const WEIGHTS = [1.,.25,.625]
var surface = Field.new()
var ground = Ground.new()
var profiles := {}
var checked := 0
var mixed := 0
var errors := 0

func sample(tile: Vector2i, lod: int, counts: Array):
    var tables := {}
    surface.plant_rows(tables,tile,lod)
    for key in tables.keys():
        if key.get_slice("_",0) in Field.STONES: tables.erase(key)
    var batch := Node3D.new()
    surface.commit(batch,tables)
    for draw in batch.get_children():
        var mesh: MultiMesh = draw.multimesh
        var model: String = draw.get_meta("catalog")
        var observed := {}
        if mesh.instance_count!=tables[model].size() or not mesh.use_custom_data or not mesh.use_colors:
            push_error("MultiMesh channels or instance count: "+model)
            errors += 1
            continue
        for i in mesh.instance_count:
            var expected: Transform3D = tables[model][i]
            var point := Vector2(expected.origin.x,expected.origin.z)
            var style: int = profiles.get(point,0)
            var data := mesh.get_instance_custom_data(i)
            var pose := mesh.get_instance_transform(i)
            var color := mesh.get_instance_color(i)
            if not pose.is_equal_approx(expected) or not color.is_equal_approx(Color.WHITE) or absf(data.a-WEIGHTS[style])>.002:
                push_error("Readback mismatch %s %s expected %s data %s color %s pose %s" % [model,point,WEIGHTS[style],data,color,pose.origin])
                errors += 1
            observed[data.a]=true
            counts[style]+=1
            checked+=1
        if observed.size()>1:
            mixed+=1
            print("MIXED ",tile," ",model," alpha ",observed.keys())
    batch.free()

func _initialize():
    if RenderingServer.get_current_rendering_method()!="gl_compatibility" or DisplayServer.get_name()=="headless":
        push_error("A real GL Compatibility context is required.")
        quit(1)
        return
    var folder := OS.get_environment("TREE_GRID")
    var cfg = JSON.parse_string(FileAccess.get_file_as_string(folder+"/routes.json"))
    ground.origin=Vector2(cfg.origin[0],cfg.origin[1])
    ground.size=Vector2i(cfg.size[0],cfg.size[1])
    ground.cell=cfg.cell
    ground.heights=FileAccess.get_file_as_bytes(folder+"/terrain.bin").to_float32_array()
    surface.ground=ground
    surface.ledger=JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json"))
    for entry in JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/silhouettes.json")):
        profiles[Vector2(entry[0],entry[1])]=int(entry[4])
    for lod in 3:
        var counts := [0,0,0]
        for tile in TILES: sample(tile,lod,counts)
        if counts.min()==0: errors+=1
        print("LOD ",lod," alpha [1.0,0.25,0.625] counts ",counts)
    print("READBACK ",checked," instances, ",mixed," mixed batches, ",errors," errors")
    surface.scenery.free()
    surface.valley.free()
    surface.highland.free()
    surface.water_fx.free()
    surface.free()
    quit(1 if errors or not mixed else 0)
