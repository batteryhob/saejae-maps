extends SceneTree
# Isolated rig. Placement starts each local case. All actions use the game's input map.

var field := OS.get_environment("FIELD")
var mode := OS.get_environment("PASS_NAME")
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
    if mode != "yards":
        checks += 1
        sample([actions, player.snapshot(), player.camera.global_transform, player.is_on_floor()])
        for actor in watched:
            sample([actor.id, actor.state(), actor.global_transform, actor.collision_layer])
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
        if kind in ["fire", "dummy", "stone"]:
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
        var body = world.piece(reps.fire).get_node("Skin/StrayBody")
        expect(body.collision_mask == 0 and body.collision_layer == 0, "stray body")
    out.fire = reps.fire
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


func misses(arena, fire):
    var inside = horizontal(arena.center - fire.global_position).normalized()
    if inside.is_zero_approx():
        inside = Vector3.FORWARD
    var rows = []
    for trial in ["far", "behind"]:
        var reach = player.KICK_REACH + 0.7 if trial == "far" else 1.4
        await start(fire.global_position + inside * reach, -inside if trial == "far" else inside)
        var at = horizontal(fire.global_position - player.global_position)
        var facing = at.normalized().dot(-player.global_basis.z)
        await step({"kick": 1.0})
        await still(10)
        var active = player.snapshot().state == "kick"
        await still(18)
        expect(active and fire.state() == "lit" and air == 0, arena.id + " false kick " + trial)
        for obj in occupants(arena, "dummy"):
            expect(obj.state() == "idle", "unexpected stun " + obj.id)
        rows.append({"test": trial, "reach_m": snappedf(at.length(), 0.01),
                     "facing_dot": snappedf(facing, 0.01), "fire": fire.state()})
        moving = false
    return rows


func visible_at(p):
    var camera = player.camera
    var ray = PhysicsRayQueryParameters3D.create(camera.global_position, p, 1)
    var space = world.get_world_3d().direct_space_state
    return camera.is_position_in_frustum(p) and space.intersect_ray(ray).is_empty()


func kick_case(arena, fire, target, strafe):
    var direction = horizontal(target.global_position - fire.global_position).normalized()
    var start_point = fire.global_position - direction * 1.4
    await start(start_point, direction)
    var target_clear = visible_at(target.global_position + Vector3.UP)
    var fire_clear = visible_at(fire.global_position + Vector3.UP * 0.35)
    expect(target_clear and fire_clear, arena.id + " camera " + target.id)
    var expected = []
    var candidates = occupants(arena, "dummy")
    direction = horizontal(fire.global_position - player.global_position).normalized()
    for other in candidates:
        var gap = horizontal(other.global_position - fire.global_position)
        if gap.length() <= fire.REACH and gap.normalized().dot(direction) >= cos(deg_to_rad(fire.SPREAD_DEG)):
            expected.append(other.id)
    expect(fire.state() == "lit" and target.id in expected, arena.id + " firing line " + target.id)
    await step({"kick": 1.0})
    await still(28)
    var hit = []
    for other in candidates:
        if other.state() == "stunned":
            hit.append(other.id)
    expect(hit == expected and fire.state() == "out", arena.id + " hit " + target.id)
    var before = player.global_position
    await step({"dodge": 1.0, strafe: 1.0})
    var dodge_ticks = 0
    for _i in 28:
        if player.snapshot().state == "dodge":
            dodge_ticks += 1
        await step()
    var travelled = horizontal(player.global_position - before).length()
    expect(air == 0 and dodge_ticks > 0 and travelled >= 0.9 * player.DODGE_LENGTH,
           arena.id + " dodge " + strafe)
    var result = {"fire": fire.id, "aim": target.id, "hit": hit, "expected": expected,
                  "strafe": strafe, "travel_xz_m": snappedf(travelled, 0.001), "air_ticks": air,
                  "dodge_ticks": dodge_ticks, "target_clear": target_clear, "fire_clear": fire_clear}
    moving = false
    return result


func exercise(arena):
    var fire = occupants(arena, "fire")[0]
    var targets = occupants(arena, "dummy")
    var rows = []
    for i in 3:
        var target = targets[floori(i * targets.size() / 3.0)]
        var report = await kick_case(arena, fire, target, ["move_left", "move_right", "move_forward"][i])
        var n = 0
        while fire.state() != "lit" and n < 510:
            n += 1
            await step()
        expect(fire.state() == "lit", "relight " + arena.id)
        for obj in targets:
            expect(obj.state() == "idle", "recover " + obj.id)
        rows.append(report)
    return rows


func cross(arena):
    var crossings = []
    for exit_id in arena.exits:
        var dir = horizontal(world.anchor(exit_id) - arena.center).normalized()
        if dir.is_zero_approx():
            continue
        var edge = arena.center + dir * (arena.clear - player.RADIUS)
        await start(edge, -dir)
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


func run():
    journey = root.get_node("Journey")
    if change_scene_to_file("res://maps/" + field + ".tscn") != OK:
        quit(2)
        return
    await scene_changed
    world = current_scene
    if not world._open:
        await world.playable
    player = world.player
    checksum.start(HashingContext.HASH_SHA256)
    out = {"field": field, "cases": {}, "issues": issues}
    await still(60)
    if mode == "yards":
        for arena in world.data.arenas:
            var metrics = await survey(arena)
            metrics.controls = await misses(arena, occupants(arena, "fire")[0])
            metrics.kicks = await exercise(arena)
            metrics.radii = await cross(arena)
            out.cases[arena.id] = metrics
    else:
        contract()
        for arena in world.data.arenas:
            var fire = occupants(arena, "fire")[0]
            var target = occupants(arena, "dummy")[0]
            out.cases[arena.id] = await kick_case(arena, fire, target, "move_left")
        await take_stone()
        sample([world.snapshot(), journey.snapshot()])
        out.sha256 = checksum.finish().hex_encode()
        out.ticks = checks
    var file = FileAccess.open(OS.get_environment("REPORT"), FileAccess.WRITE)
    file.store_line(JSON.stringify(out))
    file.close()
    print("HANDOFF ", mode, " ", field, " issues=", issues)
    quit(0 if issues.is_empty() else 1)
