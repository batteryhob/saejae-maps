extends SceneTree
# Read existing D height, transforms, PackedVector3Array meshes and the shipped
# per-instance fit. Only a new CSV is written. No map scene or camera required.
const Field = preload("res://art/d/field.gd")
const Ground = preload("res://src/geo/ground.gd")
const MapD = preload("res://maps/d_data.gd")
var g = Ground.new()
var field = Field.new()
var cache := {}
var failures := 0
var completed := {}

func ends(shape, model):
    if cache.has(model): return cache[model]
    var mesh: ArrayMesh = load("res://plants/"+model+".res")
    var wood: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = wood[Mesh.ARRAY_VERTEX]
    var colors: PackedColorArray = wood[Mesh.ARRAY_COLOR]
    var tips: Array[Vector3] = []
    # The last ring is 5-9 mm from its centre. No other ring is this close.
    for p in Field.ROOT_ENDS[shape]:
        var count = 0
        for i in vertices.size():
            var v := vertices[i]
            if v.distance_squared_to(p)>.012*.012: continue
            assert(v.y<-.19 and colors[i].g<.86)
            tips.append(v)
            count+=1
        assert(count>=3)
    cache[model] = tips
    print(model," ring vertices ",tips.size())
    return tips

func gap(pose, tip):
    var p: Vector3 = pose * tip
    return p.y-g.height(p.x,p.z)

func audit(out, family, pose: Transform3D, shape):
    var x := pose.origin.x
    var z := pose.origin.z
    var key = [shape,x,z]
    if completed.has(key):
        out.store_csv_line(PackedStringArray([field.season]+completed[key]))
        return
    var fit := field.root_fit(shape,pose)
    var scale_xz := 1.-fit.r
    var old := -INF
    var new := -INF
    for v in Field.ROOT_ENDS[shape]:
        old = maxf(old, gap(pose,v))
        new = maxf(new, gap(pose,Vector3(v.x*scale_xz,v.y-fit.g,v.z*scale_xz)))
    var ring := [-INF,-INF]
    var count := 0
    for lod in 2:
        var model: String = shape.get_slice("_",0)+"_"+str(lod)+"_"+shape.get_slice("_",1)
        for v in ends(shape,model):
            # All terminal vertices are below -0.19 so both shader weights are 1.
            var p := Vector3(v.x*scale_xz,v.y-fit.g,v.z*scale_xz)
            ring[lod] = maxf(ring[lod],gap(pose,p))
            count += 1
    if new>0. or ring.max()>0.: failures+=1
    completed[key] = [family,str(x),str(z),shape,str(old),str(scale_xz),str(fit.g*pose.basis.y.length()),str(new),str(ring[0]),str(ring[1]),str(count)]
    out.store_csv_line(PackedStringArray([field.season]+completed[key]))

func _initialize():
    var target := OS.get_environment("ROOTS_CSV")
    if target.is_empty() or FileAccess.file_exists(target):
        push_error("Provide a new ROOTS_CSV file")
        quit(1)
        return
    var out := FileAccess.open(target,FileAccess.WRITE)
    out.store_line("season,ledger,x,z,shape,before_m,reach,drop_m,after_m,near_ring_m,mid_ring_m,ring_vertices")
    g.setup(MapD.DATA)
    field.ground = g
    field.ledger = JSON.parse_string(FileAccess.get_file_as_string("res://art/d/site/ledger.json"))
    for season in ["summer","spring","autumn","winter"]:
        field.season = season
        field.autumn = season=="autumn"
        field.winter = season=="winter"
        field.root_fit_cache.clear()
        var families := {}
        for tile in field.ledger:
            var id = Vector2i(int(tile.get_slice(",",0)),int(tile.get_slice(",",1)))
            var table := {}
            for row in field.ledger[tile]:
                families[Vector2(row[1],row[2])] = row[0]
            field.plant_rows(table,id,0)
            for model in table:
                var shape: String = model.get_slice("_",0)+"_"+model.get_slice("_",2)
                if not Field.ROOT_ENDS.has(shape): continue
                for pose in table[model]:
                    audit(out,families[Vector2(pose.origin.x,pose.origin.z)],pose,shape)
    out.close()
    print("Unique tree/model pairs ",completed.size()," failed ",failures)
    field.scenery.free()
    field.valley.free()
    field.highland.free()
    field.water_fx.free()
    field.free()
    quit(1 if failures else 0)
