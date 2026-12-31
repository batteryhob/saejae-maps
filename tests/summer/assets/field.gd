extends SceneTree
# Isolated rig. Placement starts each local case. All actions use the game's input map.

var field := OS.get_environment("FIELD")
var mode := OS.get_environment("PASS_NAME")
var feature := "splash"
var camera_trace := {}
var sample_id := ""
var events := {}
var crowns := {}
var arm_probe := SphereShape3D.new()
var query := PhysicsShapeQueryParameters3D.new()
var world
var player
var journey
var held := {}
var issues := []
var out := {}
var checksum := HashingContext.new()
var checks := 0
var watched := []
var moving := false
var air := 0


func _initialize():
    RenderingServer.render_loop_enabled = false
    root.set_deferred("size", Vector2i(960, 540))
    call_deferred("run")


func expect(yes, what):
    if not yes and what not in issues:
        issues.append(what)
        print("FAIL ", what)


func sample(v):
    checksum.update(var_to_bytes(v))


func step(actions = {}):
    for k in held:
        if k not in actions:
            Input.action_release(k)
    for k in actions:
        Input.action_press(k, actions[k])
    held = actions
    await process_frame
    expect(root.get_camera_3d() == player.camera, "camera")
    expect(current_scene == world, "unexpected scene change")
    if moving and not player.is_on_floor():
        air += 1
    if mode != "space":
        checks += 1
        sample([actions, player.snapshot(), player.camera.global_transform, player.is_on_floor()])
        for actor in watched:
            sample([actor.id, actor.state(), actor.global_transform, actor.collision_layer])
            if not events.has(actor.id):
                events[actor.id]=[]
            if events[actor.id].is_empty() or events[actor.id][-1] != actor.state():
                events[actor.id].append(actor.state())
            if mode == "swap":
                expect(actor.get_node("Skin").observed == actor.state(), "state callback " + actor.id)


func still(n):
    for _i in n:
        await step()


func horizontal(v):
    return Vector3(v.x, 0, v.z)


func floor_point(p):
    return Vector3(p.x, world.ground.height(p.x, p.z), p.z)


func start(p, heading):
    moving = false
    await step()
    player.place(Transform3D(Basis.looking_at(horizontal(heading).normalized()), floor_point(p)))
    await still(8)
    expect(player.is_on_floor(), "start at " + str(p))
    moving = true
    air = 0


func occupants(arena, kind):
    var results = []
    for actor in world.props_of(kind):
        if actor.row.arena == arena.id:
            results.append(actor)
    return results


func contract():
    var reps = {"ground": "ground", "player": "player", "Sky": "Sky"}
    for node in get_nodes_in_group("piece"):
        if not world.is_ancestor_of(node):
            continue
        var id = node.get_meta("id")
        var kind = node.get_meta("kind")
        expect(world.piece(id) == node, "lookup " + id)
        if kind not in reps:
            reps[kind] = id
        if kind in [feature, "dummy", "stone"] or (kind=="loot" and node.id==field+"_trace"):
            watched.append(node)
    var selected = reps.values()
    for actor in watched:
        if actor.id not in selected:
            selected.append(actor.id)
    selected.sort()
    out.selected = selected
    for id in selected:
        var skin = world.get_node("Sky") if id == "Sky" else world.piece(id).get_node("Skin")
        var expected = "res://art/%s/%s.tscn" % [field, id] if mode == "swap" or (mode in ["ground","both"] and id == "ground") else ""
        expect(skin.scene_file_path == expected, "visual path " + id)
        if mode == "swap":
            expect(skin.has_node("UnitMesh"), "missing visual " + id)
            expect(skin.find_children("*", "Camera3D", true, false).is_empty(), "stray camera " + id)
    if mode == "swap":
        var body = world.piece(reps[feature]).get_node("Skin/StrayBody")
        expect(body.collision_mask == 0 and body.collision_layer == 0, "stray body")
    out.feature = reps[feature]
    var census = []
    for node in get_nodes_in_group("piece"):
        if not world.is_ancestor_of(node):
            continue
        var ids = [node.get_meta("id"), node.get_meta("kind"), node.global_transform]
        if node is CollisionObject3D:
            ids.append([node.collision_layer, node.collision_mask])
        for obj in node.find_children("*", "CollisionObject3D", true, false):
            if not node.get_node("Skin").is_ancestor_of(obj):
                ids.append([obj.get_class(), obj.global_transform, obj.collision_layer, obj.collision_mask])
        census.append(ids)
    out.pieces = census.size()
    sample(census)
    sample([world.snapshot(), journey.snapshot()])


func take_stone():
    var stone = world.props_of("stone")[0]
    var pos = stone.global_position
    moving = false
    await step()
    player.place(Transform3D(Basis.IDENTITY, pos))
    await still(10)
    await step({"interact": 1.0})
    await still(6)
    expect(journey.carried() == stone.id and stone.state() == "carried", "lift " + stone.id)
    sample([world.snapshot(), journey.snapshot()])
    await step({"attack": 1.0})
    await still(30)
    expect(journey.carried().is_empty() and stone.state() == "rest", "drop " + stone.id)
    out.stone = stone.id


func conditions(p):
    var space = world.get_world_3d().direct_space_state
    var block = PhysicsRayQueryParameters3D.create(p + Vector3.UP*0.05, p+Vector3.UP*player.HEIGHT, 1)
    return space.intersect_ray(block).is_empty()


func wall_approach(row, index):
    var wall=world.walls[row.id]
    var first=row.ways[index][0]
    var target=float(first.x) if first is Vector2 else 0.0
    for part in row.relief:
        if first is String and part.id==first:
            target=part.u
    var record={"requested":target,"tries":[],"caught":false}
    for step_u in [0,-1,1,-2,2,-3,3,-4,4,-6,6]:
        var u = target+step_u
        if u<0.7 or u>wall._reach[-2]-0.7:
            continue
        var y=wall._level(wall._foot,u)
        var v=wall._outward(u)
        var outward=Vector3(v.x,0,v.y)
        var pos=floor_point(wall.point(u,y+1.15)+outward*2.15)
        var label=row.id+"/"+str(index+1)+"@"+str(u)
        var trial={"u":u,"at":str(pos),"above":conditions(pos),"offset_y":pos.y-y}
        record.tries.append(trial)
        if abs(pos.y-y)>1.5 or not trial.above:
            continue
        await start(pos,-outward)
        for _k in 168:
            if player.snapshot().stamina>=99.95:
                break
            await step()
        sample_id=label+" foot"
        for _k in 42:
            await step({"look_up":1.0})
        trial.foot_pitch=player.snapshot().cam_pitch
        for _k in 31:
            await step({"look_down":1.0})
        sample_id=label+" latch"
        for _k in 165:
            await step({"move_forward":1.0})
            var snap=player.snapshot()
            if snap.wall==row.id and snap.pos.y-pos.y>=3.0:
                record.caught=true
                trial.rise=snap.pos.y-pos.y
                break
        if record.caught:
            sample_id=label+" hanging"
            for _k in 44:
                await step({"look_up":1.0})
            var state=player.snapshot()
            trial.wall_pitch=state.cam_pitch
            trial.state=state.state
            trial.held=0
            for contact in state.contacts:
                if contact.held:
                    trial.held+=1
            expect(state.wall==row.id and trial.held>=3, label+" lost contact while looking")
            sample_id=""
            await step({"dodge":1.0})
            await still(55)
            break
        sample_id=""
    expect(record.caught,row.id+" approach "+str(index+1))
    moving=false
    return record


func swap_cases():
    contract()
    check_water()
    await photo()
    var arena=world.data.arenas[0]
    var origin=arena.center
    await start(origin,Vector3.FORWARD)
    for k in 25:
        await step({"run":1.0,"move_forward":1.0,"look_left":0.55})
    await still(6)
    for k in 26:
        await step({"move_back":1.0,"look_right":0.55})
    out.cases[arena.id]={"air":air,"end":str(player.global_position)}
    expect(air==0, "lost ground across yard")
    var wall=world.data.walls[0]
    var approach=await wall_approach(wall,0)
    out.cases[wall.id]=approach
    await kick_and_trace(arena)
    await take_stone()
    sample([world.snapshot(), journey.snapshot()])
    out.events=events
    out.sha256=checksum.finish().hex_encode()
    out.ticks=checks



func run():
    journey = root.get_node("Journey")
    if change_scene_to_file("res://maps/" + field + ".tscn") != OK:
        quit(2)
        return
    await scene_changed
    world = current_scene
    if not world._open:
        await world.playable
    player=world.player
    expect(world.data.map==field and journey.stage==int(OS.get_environment("STAGE")),"wrong stage")
    checksum.start(HashingContext.HASH_SHA256)
    out={"field":field,"cases":{},"issues":issues,"stage":journey.stage}
    await still(240)
    await swap_cases()
    var file=FileAccess.open(OS.get_environment("REPORT"),FileAccess.WRITE)
    file.store_line(JSON.stringify(out))
    file.close()
    print("HANDOFF ", mode, " ", field, " issues=", issues)
    quit(0 if issues.is_empty() else 1)
func check_water():
    var skin = world.piece("ground").get_node("Skin")
    var children = skin.find_children("Water*", "Node3D", true, false)
    var water = skin.get_node_or_null("Water")
    var expected = 0 if mode in ["ground", "both"] else 1
    expect(children.size() == expected, "water count")
    var before = skin.get_child_count()
    load("res://src/view/blockout.gd").dress(world)
    expect(skin.get_child_count() == before and skin.find_children("Water*", "Node3D", true, false) == children, "dress duplicated water")
    var report = {"class":"absent", "count":children.size(), "after_dress":skin.find_children("Water*", "Node3D", true, false).size(), "ground":skin.scene_file_path}
    if water != null:
        report.path = water.scene_file_path
        report.class_name_ = water.get_class()
        if mode in ["plain","restored"]:
            expect(water is MeshInstance3D and water.mesh is ArrayMesh, "missing default mesh")
            report.vertices = water.mesh.surface_get_array_len(0)
            expect(report.vertices>0, "empty water mesh")
            report["class"]="blockout"
        elif mode == "water":
            expect(report.path=="res://art/%s/Water.tscn" % field and water.has_node("UnitMesh"), "water scene not loaded")
            report["class"]="standalone"
        elif mode == "swap":
            expect(water.has_meta("embedded") and report.path == "", "embedded water not active")
            report["class"]="embedded"
    var probes=[]
    for node in world.find_children("StrayBody", "StaticBody3D", true, false):
        probes.append([str(world.get_path_to(node)),node.collision_layer,node.collision_mask])
        expect(node.collision_layer==0 and node.collision_mask==0,"live spare collision")
    expect(probes.size()=={"plain":0,"restored":0,"water":1,"ground":1,"both":1,"swap":2}[mode],"probe count")
    expect(world.find_children("StrayCamera","Camera3D",true,false).is_empty(),"active camera")
    out.water=report
    out.stray_bodies=probes

func photo():
    var views={"g":[103,126,-62,-6], "h":[-12,150,33,17], "i":[112,-5,-99,18]}
    var v = views[field]
    var pos = floor_point(Vector3(v[0],0,v[1]))
    player.place(Transform3D(Basis(Vector3.UP,deg_to_rad(v[2])),pos))
    player.camera.pitch=deg_to_rad(v[3])
    await still(45)
    out.camera={"at":str(pos),"actual":str(player.camera.global_transform),"field":field}
    if mode in ["plain","water","restored"]:
        RenderingServer.force_draw(false,0.0)
        RenderingServer.force_draw(false,0.0)
        var img=root.get_texture().get_image()
        expect(img.save_png(OS.get_environment("IMAGE"))==OK,"photo save")

func kick_and_trace(arena):
    var splash = occupants(arena,"splash")[0]
    var dummy = occupants(arena,"dummy")[0]
    var dir = horizontal(dummy.global_position-splash.global_position).normalized()
    await start(splash.global_position-dir*1.35,dir)
    await step({"kick":1.0})
    await still(35)
    expect(splash.state()=="out" and dummy.state()=="stunned","splash")
    out.kick=[splash.id,splash.state(),dummy.id,dummy.state()]
    var trace=world.piece(field+"_trace")
    await start(trace.global_position,Vector3.FORWARD)
    expect(trace.state()=="there","trace already taken")
    await step({"interact":1.0})
    await still(8)
    expect(journey.marked("taken",trace.id) and trace.state()=="taken","trace")
    out.trace=[trace.id,trace.state()]
    sample([world.snapshot(), journey.snapshot()])
