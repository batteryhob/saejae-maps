extends SceneTree
# Isolated rig. Placement starts each local case. All actions use the game's input map.

var field := OS.get_environment("FIELD")
var mode := OS.get_environment("PASS_NAME")
var feature := "kickrock" if field in ["d","e","f"] else "fire"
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
    root.set_deferred("size", Vector2i(1280, 720))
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
    if sample_id != "" and mode == "space":
        camera_sample()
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
        if kind in [feature, "dummy", "stone"] or (kind=="loot" and node.id=="f_skirt"):
            watched.append(node)
    var selected = reps.values()
    for actor in watched:
        if actor.id not in selected:
            selected.append(actor.id)
    selected.sort()
    out.selected = selected
    for id in selected:
        var skin = world.get_node("Sky") if id == "Sky" else world.piece(id).get_node("Skin")
        var expected = "res://art/%s/%s.tscn" % [field, id] if mode == "swap" else ""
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


func inspect_miss(arena, p, ring, i):
    # A rotated single-precision vector can drift by one ULP near a triangle edge.
    # Preserve the raw miss. Recheck the intended polar coordinates and four
    # sub-centimetre neighbours, then send the actual character across both axes.
    var angle = i * TAU / 64
    var exact = floor_point(arena.center + Vector3(-sin(angle), 0, -cos(angle)) * ring)
    var record = {"miss_xz": [p.x, p.z], "polar_xz": [exact.x, exact.z],
                  "offset_mm": p.distance_to(exact) * 1000, "walks": []}
    var space = world.get_world_3d().direct_space_state
    var worst = 0.0
    var result = {}
    for shift in [Vector3(1,0,1), Vector3(-1,0,1), Vector3(1,0,-1), Vector3(-1,0,-1), Vector3.ZERO]:
        var at = exact + shift * 0.001
        var ray = PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, 1)
        result = space.intersect_ray(ray)
        if result.is_empty():
            expect(false, arena.id + " unresolved ground miss " + str(p))
            return [record, {}]
        worst = maxf(worst, absf(result.position.y - p.y))
    record.max_height_delta_m = worst
    expect(record.offset_mm < 0.1 and worst < 0.01, arena.id + " discontinuity")
    for axis in [Vector3.FORWARD, Vector3.RIGHT]:
        await start(p - axis, axis)
        var nearest = INF
        for _n in 25:
            await step({"run": 1.0, "move_forward": 1.0})
            nearest = minf(nearest, horizontal(player.global_position - p).length())
        var forward = (player.global_position - p).dot(axis)
        expect(nearest < 0.1 and forward > 0.8 and air == 0, arena.id + " lost ground near " + str(p))
        record.walks.append({"nearest_m": nearest, "beyond_m": forward, "air_ticks": air})
        moving = false
    return [record, result]


func survey(arena):
    var report = {"samples": 0, "miss_checks": [], "steep": 0, "max_slope": 0.0, "blocked_above": 0}
    var space = world.get_world_3d().direct_space_state
    var ray = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
    var slices = ceili(arena.clear)
    for ring in range(slices + 1):
        for i in (64 if ring > 0 else 1):
            var dir = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 64)
            var p = floor_point(arena.center + dir * arena.clear * ring / slices)
            ray.from = p + Vector3.UP
            ray.to = p + Vector3.DOWN
            var hit = space.intersect_ray(ray)
            report.samples += 1
            if hit.is_empty():
                var recheck = await inspect_miss(arena, p, float(arena.clear) * ring / slices, i)
                report.miss_checks.append(recheck[0])
                hit = recheck[1]
                if hit.is_empty():
                    continue
            var slope = rad_to_deg(hit.normal.angle_to(Vector3.UP))
            report.max_slope = maxf(report.max_slope, slope)
            if slope > world.FLOOR_LIMIT_DEG:
                report.steep += 1
            ray.from = hit.position + Vector3.UP * 0.05
            ray.to = hit.position + Vector3.UP * player.HEIGHT
            if not space.intersect_ray(ray).is_empty():
                report.blocked_above += 1
    report.max_slope = snappedf(report.max_slope, 0.01)
    expect(report.steep + report.blocked_above == 0, arena.id + " clearance")
    return report


func cross(arena):
    var crossings = []
    for exit_id in arena.exits:
        var dir = horizontal(world.anchor(exit_id) - arena.center).normalized()
        if dir.is_zero_approx():
            continue
        var edge = arena.center + dir * (arena.clear - player.RADIUS)
        await start(edge, -dir)
        sample_id = arena.id + ">" + exit_id
        var inbound = 0
        while inbound < 240 and horizontal(player.global_position - arena.center).length() > 0.45:
            inbound += 1
            await step({"run": 1.0, "move_forward": 1.0})
        var back = 0
        while back < 240 and horizontal(player.global_position - edge).length() > 0.45:
            back += 1
            await step({"run": 1.0, "move_back": 1.0})
        expect(air == 0 and inbound < 240 and back < 240, arena.id + " radius " + exit_id)
        crossings.append([exit_id, inbound, back, air])
        sample_id = ""
        moving = false
    expect(crossings.size() >= 2, arena.id + " directions")
    return crossings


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


func gather_crowns():
    for obj in world.data.solids:
        if obj.kind != "pine":
            continue
        var body = world.piece(obj.id).get_node_or_null("crown")
        if not body:
            expect(false, obj.id+" missing crown")
            continue
        var pts = PackedVector3Array()
        for node in body.get_children():
            if node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
                for p in node.shape.get_faces():
                    pts.append(node.global_transform*p)
        if pts.size() == 0:
            expect(false, obj.id+" missing triangles")
            continue
        var bounds = AABB(pts[0],Vector3.ZERO)
        for p in pts:
            bounds=bounds.expand(p)
        crowns[obj.id] = {"box":bounds,"pts":pts}


func camera_sample():
    var camera = player.camera
    var eye = camera.global_position
    var aim = player._chest()
    var gap = eye.distance_to(aim)
    var space = world.get_world_3d().direct_space_state
    if not camera_trace.has(sample_id):
        camera_trace[sample_id] = {"frames":0,"near_m":INF,"blocked":0,"near_clip":0,"hidden":0,"crown":0,"off_screen":0,"first":{}}
    var row = camera_trace[sample_id]
    row.frames+=1
    row.near_m=min(row.near_m,gap)
    var flags=[]
    var ray=PhysicsRayQueryParameters3D.create(eye,aim,1)
    var hit=space.intersect_ray(ray)
    if not hit.is_empty():
        row.blocked+=1
        flags.append("blocked "+str(hit.collider.get_path()))
    if gap < camera.HIDDEN:
        row.hidden+=1
        flags.append("hidden")
    if not camera.is_position_in_frustum(aim):
        row.off_screen+=1
        flags.append("off_screen")
    query.transform=Transform3D(Basis.IDENTITY,eye)
    var nearby=space.intersect_shape(query,1)
    if not nearby.is_empty():
        row.near_clip+=1
        flags.append("near plane "+str(nearby[0].collider.get_path()))
    for id in crowns:
        var c = crowns[id]
        if c.box.intersects_segment(eye,aim)==null:
            continue
        for i in range(0,c.pts.size(),3):
            if Geometry3D.segment_intersects_triangle(eye,aim,c.pts[i],c.pts[i+1],c.pts[i+2])!=null:
                flags.append("crown "+id)
                row.crown+=1
                break
    if not flags.is_empty() and row.first.is_empty():
        row.first={"flags":flags,"tick":row.frames,"chest":str(aim),"camera":str(eye),"state":player.snapshot().state}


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


func space_cases():
    gather_crowns()
    # Test the near-plane neighbourhood. The real camera uses a larger 20 cm swept sphere.
    arm_probe.radius = player.camera.near
    query.shape=arm_probe
    query.collision_mask=1
    out.near_sphere_m=arm_probe.radius
    for arena in world.data.arenas:
        var metrics=await survey(arena)
        metrics.radii=await cross(arena)
        out.cases[arena.id]=metrics
        print("SPACE_YARD ",arena.id," ",metrics.samples," samples, ",metrics.radii.size()," in/out")
    out.cliffs={}
    for row in world.data.walls:
        var records=[]
        for i in row.ways.size():
            records.append(await wall_approach(row,i))
        out.cliffs[row.id]=records
        print("SPACE_WALL ",row.id," ",records.size())
    out.camera=camera_trace
    for key in camera_trace:
        var r=camera_trace[key]
        expect(r.blocked==0 and r.near_clip==0 and r.off_screen==0, "camera occlusion "+key)


func swap_cases():
    contract()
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
    await take_stone()
    sample([world.snapshot(), journey.snapshot()])
    out.events=events
    out.sha256=checksum.finish().hex_encode()
    out.ticks=checks



func inspect_link_cycle():
    # Keep these extra physics frames out of the replay checksum.
    var cycles={}
    for row in world.data.links:
        if not out.collision.scenes.has(row.id):
            continue
        var piece=world.piece(row.id)
        var at=row.from.lerp(row.to,0.5)
        var entries=[]
        for phase in ["initial","disabled","enabled","restored"]:
            if phase=="restored":
                world._show_link(row.id)
            elif phase!="initial":
                piece.visible=phase=="enabled"
                piece.process_mode=Node.PROCESS_MODE_INHERIT if piece.visible else Node.PROCESS_MODE_DISABLED
            for tick_index in 4:
                await process_frame
            var ray=world._ray(at+Vector3.UP,at-Vector3.UP)
            var deck=not ray.is_empty() and (piece==ray.collider or piece.is_ancestor_of(ray.collider))
            var expected=row.get("open",true) if phase in ["initial","restored"] else phase=="enabled"
            expect(deck==expected and piece.is_visible_in_tree()==expected, "link state "+row.id+"/"+phase)
            entries.append({"phase":phase,"visible":piece.is_visible_in_tree(),"deck":deck,"mode":piece.process_mode})
        cycles[row.id]=entries
    out.collision.link_cycles=cycles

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
    await still(60)
    if mode=="plain":
        # Keep the actual loaded collision support under perched pickups in the valid fixtures.
        for key in OS.get_environment("SUPPORT").split(",",false):
            var packed=world._made.shells.get(key)
            expect(packed!=null, "missing original collision shell "+key)
            if packed!=null:
                var dest=OS.get_environment("QA_OUT").path_join("base-"+key+".scn")
                expect(ResourceSaver.save(packed,dest,ResourceSaver.FLAG_COMPRESS)==OK, "save original shell "+key)
    if mode in ["controls","invalid"]:
        out.collision=load(OS.get_environment("INSPECTOR")).inspect(world,field)
    if mode=="space":
        await space_cases()
    elif mode!="controls":
        await swap_cases()
    if mode in ["controls","invalid"]:
        await inspect_link_cycle()
    var file=FileAccess.open(OS.get_environment("REPORT"),FileAccess.WRITE)
    file.store_line(JSON.stringify(out))
    file.close()
    print("HANDOFF ", mode, " ", field, " issues=", issues)
    quit(0 if issues.is_empty() else 1)
