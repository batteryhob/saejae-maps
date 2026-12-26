extends RefCounted
## transit owns the scene and all Input calls. This observer emits the next requested actions.

const LIMBS := ["hand_l", "hand_r", "foot_l", "foot_r"]
const ACTIONS := ["move_left", "move_right", "move_forward", "move_back",
    "look_left", "look_right", "look_up", "look_down", "jump", "dodge", "run"]

var player: CharacterBody3D
var target: Node3D
var wall: String
var out: String
var log_file: FileAccess
var steps: Array
var index := 0
var count := 0
var tick := 0
var previous: Vector3
var last_frame := -1
var last_draw := -1
var problem := ""
var events: Array = []


func begin(world: Node3D, spec: Dictionary) -> void:
    wall = str(spec.get("wall", ""))
    out = str(spec.get("log_dir", ""))
    steps = spec.get("steps", [])
    player = world.get("player") as CharacterBody3D
    target = world.call("piece", wall) as Node3D
    if not player or not player.has_method("snapshot") or not target or target.get_meta("kind", "") != "wall":
        problem = "player or wall unavailable: " + wall
        return
    if steps.is_empty() or not out.is_absolute_path() or Engine.physics_ticks_per_second != 60:
        problem = "requires steps, absolute log_dir and 60 physics Hz"
        return
    for cmd: Dictionary in steps:
        if int(cmd.get("ticks", 0)) <= 0 or not (cmd.get("hold", {}) is Dictionary):
            problem = "requires positive ticks and a hold dictionary"
            return
        for key in cmd.get("hold", {}):
            if key not in ACTIONS or not InputMap.has_action(key) or not (0 < float(cmd.hold[key]) and float(cmd.hold[key]) <= 1):
                problem = "invalid input action or strength: " + str(key)
                return
    for sig in ["climb_started", "topped", "slipped", "landed"]:
        if not player.has_signal(sig):
            problem = "missing player signal: " + sig
            return
    var path := out.path_join("climb.jsonl")
    if DirAccess.make_dir_recursive_absolute(out) != OK or FileAccess.file_exists(path):
        problem = "log directory unavailable or already used: " + out
        return
    log_file = FileAccess.open(path, FileAccess.WRITE)
    if not log_file:
        problem = "cannot create " + path
        return
    player.connect("climb_started", _started)
    player.connect("topped", _topped)
    player.connect("slipped", _slipped)
    player.connect("landed", _landed)
    previous = player.global_position
    var start := {"wall": wall, "map": world.get("data")["map"], "scene": world.scene_file_path,
        "engine": Engine.get_version_info().string, "steps": steps}
    var file := FileAccess.open(out.path_join("command.json"), FileAccess.WRITE)
    file.store_string(JSON.stringify(start, "  ", false, true))
    file.close()


func _started(id: String) -> void:
    events.append({"signal": "climb_started", "wall": id})

func _topped(id: String, gain: float) -> void:
    events.append({"signal": "topped", "wall": id, "gain": gain})

func _slipped(reason: String) -> void:
    events.append({"signal": "slipped", "reason": reason})

func _landed(drop: float) -> void:
    events.append({"signal": "landed", "drop": drop})


func _finish(reason := "") -> Dictionary:
    if log_file:
        log_file.close()
        if is_instance_valid(player):
            player.disconnect("climb_started", _started)
            player.disconnect("topped", _topped)
            player.disconnect("slipped", _slipped)
            player.disconnect("landed", _landed)
    return {"done": true} if reason.is_empty() else {"error": reason}


# Encode vectors as numbers without discarding raw snapshot fields or changing their source.
func _json(value: Variant) -> Variant:
    if value is Vector3:
        return [value.x, value.y, value.z]
    if value is Vector2:
        return [value.x, value.y]
    if value is Transform3D:
        return _json([value.origin, value.basis.x, value.basis.y, value.basis.z])
    if value is Dictionary:
        var record := {}
        for key in value:
            record[str(key)] = _json(value[key])
        return record
    if value is Array:
        var items := []
        for v in value:
            items.append(_json(v))
        return items
    return value


# First visible world hit along each reported outward normal. Never bypass a blocking surface.
func _probe(contact: Dictionary) -> Dictionary:
    var p: Vector3 = contact.pos
    var n: Vector3 = contact.normal
    var row := {"limb": str(contact.limb), "held": bool(contact.held), "verified": false}
    if not p.is_finite() or not n.is_finite() or n.is_zero_approx():
        row["error"] = "invalid normal or position"
        return row
    var d := n.normalized() * 0.15
    var query := PhysicsRayQueryParameters3D.create(p + d, p - d, 1)
    query.hit_back_faces = false
    var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        row["error"] = "no front face"
        return row
    var body := hit.collider as CollisionObject3D
    var distance := p.distance_to(hit.position)
    var grip := (body.collision_layer & 2) != 0
    var ours := target == body or target.is_ancestor_of(body)
    row.merge({"hit": hit.position, "surface_normal": hit.normal, "distance_m": distance,
        "collider": str(body.get_path()), "target": ours, "grip": grip})
    row.verified = ours and grip and distance <= 0.05
    return row


func _capture(label: String, draws: int) -> String:
    if DisplayServer.get_name() == "headless":
        return "skipped: headless"
    if draws != 1:
        return "skipped: render count " + str(draws)
    var filename := "%06d_%s.png" % [tick, label.validate_filename()]
    var image := player.get_viewport().get_texture().get_image()
    if not image or image.is_empty() or image.save_png(out.path_join(filename)) != OK:
        return "failed: viewport PNG"
    return filename


# Called before physics. Observe the previous action, then return the next one.
func step() -> Dictionary:
    if not problem.is_empty():
        return _finish(problem)
    if not is_instance_valid(player) or not is_instance_valid(target):
        return _finish("map changed during wall inspection")
    var frame := Engine.get_physics_frames()
    if tick > 0 and frame != last_frame + 1:
        return _finish("physics frame skipped or repeated")
    var snap: Dictionary = player.call("snapshot")
    for key in ["state", "pos", "contacts", "wall", "stamina", "cam_pitch"]:
        if not snap.has(key):
            return _finish("missing snapshot field: " + key)
    var pos := player.global_position
    var cmd: Dictionary = steps[index]
    var until := str(cmd.get("until", ""))
    var end := tick > 0 and (count >= int(cmd.ticks) or (not until.is_empty() and str(snap.state) == until))
    var row := {"tick": tick, "frame": frame, "step": index if tick else -1, "step_tick": count,
        "hold": cmd.get("hold", {}) if tick else {}, "snapshot": snap, "events": events,
        "body_pos": pos, "delta": pos - previous, "step_m": pos.distance_to(previous),
        "rays": [], "held": [], "verified_held": []}
    for c: Dictionary in snap.contacts:
        var ray := _probe(c)
        row.rays.append(ray)
        if ray.held and ray.limb in LIMBS and ray.limb not in row.held:
            row.held.append(ray.limb)
            if ray.verified:
                row.verified_held.append(ray.limb)
    row["held_count"] = row.held.size()
    row["verified_count"] = row.verified_held.size()
    var camera := player.get_viewport().get_camera_3d()
    if camera:
        row["camera"] = {"transform": camera.global_transform, "fov": camera.fov}
    var draws := Engine.get_frames_drawn()
    row["draws"] = draws - last_draw if tick > 0 else 0
    if end and cmd.has("shot"):
        row["shot"] = _capture(str(cmd.shot), int(row.draws))
    log_file.store_line(JSON.stringify(_json(row), "", false, true))
    events.clear()
    previous = pos
    last_frame = frame
    last_draw = draws
    if end:
        log_file.flush()
        var expect := str(cmd.get("expect", until))
        if not expect.is_empty() and str(snap.state) != expect:
            return _finish("step %d expected %s, got %s" % [index, expect, snap.state])
        if str(snap.state) == "climb" and str(snap.wall) != wall:
            return _finish("unexpected wall: " + str(snap.wall))
        index += 1
        count = 0
        if index == steps.size():
            return _finish()
        cmd = steps[index]
    tick += 1
    count += 1
    return {"hold": cmd.get("hold", {}), "info": {"wall": wall, "step": index,
        "name": cmd.get("name", ""), "step_tick": count}}
