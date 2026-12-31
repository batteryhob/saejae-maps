extends SceneTree
## Offline QA. Ground, Wall, Water construction matches tests/hydro/continuity.gd.
## Inputs are compact projections of existing replay data. No player or map scene is instantiated.
const Ground = preload("res://src/geo/ground.gd")
const Wall = preload("res://src/geo/wall.gd")
const Water = preload("res://src/geo/water.gd")
const STRIDE = 11

func _initialize():
    var root_path = OS.get_cmdline_user_args()[0]
    for field in ["g","h","i"]:
        inspect(root_path,field)
    quit()

func inspect(base,field):
    var data = load("res://maps/%s_data.gd" % field).DATA
    var plan = load("res://maps/%s_water.gd" % field).PLAN
    var ground = Ground.new()
    ground.setup(data)
    var walls = {}
    for line in data.walls:
        var wall = Wall.new()
        wall.setup(line)
        walls[line.id]=wall
    var water = Water.new()
    water.setup(data, ground, walls, plan)
    var zones = {}
    var boxes = []
    for z in water.zones("ford"):
        var parts = []
        for part in z.parts:
            parts.append({"reach":part.reach,"from":part.from,"to":part.to})
            var box = Rect2(part.outline[0],Vector2.ZERO)
            for point in part.outline:
                box=box.expand(point)
            # Include approaches on both banks up to the API's nearest-water range.
            boxes.append(box.grow(Water.NEAR))
        var deep = z.center
        var here = water.at(deep.x,deep.z)
        zones[z.id]={"name":z.name,"parts":parts,"path":z.path,"depth_m":z.depth,
            "wade_m":z.wade,"design_across_m":z.across,"width_m":z.width,
            "deepest_section_surface_xyz":[deep.x,deep.y,deep.z],"depth_at_section_low_m":here.get("depth",0.0)}
    var file = FileAccess.open(base.path_join(field+".bin"),FileAccess.READ)
    var rows = file.get_buffer(file.get_length()).to_float32_array()
    var output = FileAccess.open(base.path_join(field+".jsonl"),FileAccess.WRITE)
    var hits=0
    for i in range(0,rows.size(),STRIDE):
        var p=Vector2(rows[i+3],rows[i+5])
        var near=false
        for box in boxes:
            if box.has_point(p):
                near=true
                break
        if not near:
            continue
        var here = water.at(p.x,p.y)
        if here.is_empty():
            continue
        var datum=[int(rows[i]),int(rows[i+1]),int(rows[i+2]),p.x,rows[i+4],p.y,
            bool(rows[i+6]),bool(rows[i+7]),int(rows[i+8]),bool(rows[i+9]),int(rows[i+10]),
            here.reach,here.run,here.wet,here.side,here.shore,here.depth,here.surface,here.ground]
        output.store_line(JSON.stringify(datum,"",true,true))
        hits+=1
    output.close()
    FileAccess.open(base.path_join(field+"-zones.json"),FileAccess.WRITE).store_string(JSON.stringify(zones,"  ",true,true))
    print(field," ",zones.size()," fords, ",hits," samples")
