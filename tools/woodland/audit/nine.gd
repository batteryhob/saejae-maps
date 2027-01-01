extends SceneTree
## Run against the actual game after the first Godot import.
## godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/nine.gd -- abcdefghi
## For a PNG per route, use GL Compatibility with --disable-render-loop and add
## an absolute output directory after the map letters. Use a fresh game profile.
## J~O run here as well; check_j_o.gd is their own entry to the same checks. With a
## renderer they also measure the seasonal colours that reach the screen.

# Interior walkers, not entrance shots. X, Z, yaw (north=0), pitch, camera yaw offset.
const WALK := {
	"a": [-160.0, -145.0, -64, -6, 8],
	"b": [-122.5, -242.0, -147.65, -5, 6],
	"c": [-24.0, -430.0, -54, -3, 10],
	"d": [3.0, -90.0, 7, 9, 0],
	"e": [-45.0, -66.0, -12, -9, 12],
	"f": [-91.0, -355.0, 109, -10, -8],
	"g": [22.0, -95.0, -16, 11, -14],
	"h": [-43.0, 132.0, 5, 14, 10],
	"i": [-63.0, -76.0, -80, -12, -65],
	"j": [-83.0, 254.6, 90, -8, 8],
	"k": [-50.0, 102.0, 24.4, -3, 10],
	"l": [10.0, 111.6, 90, -3, 10],
	"m": [-218.0, 60.5, -90, -6, 15],
	"n": [50.0, 226.0, -60, -3, 0],
	"o": [174.0, 197.0, 75, -2, 20],
}
# Second interior paths cover mixed forest and understory away from the falls.
const FOREST := {
	"g": [-38., 234., 9.09, 2.71, 0],
	"h": [-22., 245., 90., -.49, 0],
	"i": [-51., 12., -28.81, 4.49, 0],
}
# J~O climb several hundred metres. A second path checks the open upper half.
const HIGH := {
	"j": [-28., -142., -20.5, -3, 0],
	"k": [-165., -200., 5, 6, 0],
	"l": [-205., -6., 90, -2, 0],
	"m": [140., 9., -90, -3, 0],
	"n": [22., -146., 90, -3, 0],
	"o": [22., -16., 118.4, -3, 0],
}
const PATHS := {"": WALK, "-forest": FOREST, "-high": HIGH}
const SEASONS := {"thaw": "abc", "spring": "def", "summer": "ghi", "autumn": "jkl", "winter": "mno"}
const RIVERS := "afghij" # Built by summer.gd. D keeps its own Yeoul.
const STONE := ["gravel", "shard", "slab", "talus", "bedrock"]
const STEPS := 120
const STALL := 600 # Seconds for one route, far beyond a software renderer.
const SPARE := 1 << 18 # A render layer the game leaves empty.
const REACH := 370.0 # Every tree this near the player is drawn, in metres.
var title := "NINE"
var usual := "abcdefghi"
var scope := "abcdefghijklmno"
var failures := 0
var completed := 0
var deadline := 0
var faults := Faults.new()

# The game carries on without a broken script or shader, and past art that reports
# it could not draw everything. All of these reach only the log.
class Faults extends Logger:
	var rows := PackedStringArray()
	var gate := Mutex.new()

	func _log_error(_from: String, file: String, line: int, code: String, why: String, _editor: bool, kind: int, trace: Array[ScriptBacktrace]) -> void:
		if kind == ERROR_TYPE_WARNING:
			return
		if kind == ERROR_TYPE_ERROR:
			if trace.is_empty() or trace[0].get_frame_count() == 0 or not trace[0].get_frame_file(0).begins_with("res://art/"):
				return
			file = trace[0].get_frame_file(0)
			line = trace[0].get_frame_line(0)
		gate.lock()
		rows.append("%s:%d %s" % [file if file != "" else "shader", line, why if why != "" else code])
		gate.unlock()

	func take() -> PackedStringArray:
		gate.lock()
		var out := rows.duplicate()
		rows.clear()
		gate.unlock()
		return out

func _initialize() -> void:
	OS.add_logger(faults)
	run.call_deferred()

# A map that never becomes playable must still end with a failing exit code.
func _process(_delta: float) -> bool:
	if deadline > 0 and Time.get_ticks_msec() > deadline:
		deadline = 0
		push_error("Route did not finish in %d s" % STALL)
		done(1)
	return false

func done(code: int) -> void:
	OS.remove_logger(faults)
	quit(code)

func check(ok: bool, tag: String) -> void:
	if not ok:
		failures += 1
		push_error(tag)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var letters := args[0] if not args.is_empty() else usual
	var output := args[1] if args.size() > 1 else ""
	if letters.is_empty() or args.size() > 2 or Engine.physics_ticks_per_second != 60:
		push_error("Expected map letters [%s] and an optional capture folder at 60 ticks/s" % scope)
		done(2)
		return
	if output != "":
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("PNG export needs a renderer and an absolute output path")
			done(2)
			return
		if root.size.x * 9 != root.size.y * 16:
			push_error("PNG export needs a 16:9 window, not %s" % root.size)
			done(2)
			return
	var expected_visits := 0
	for id in letters:
		for kind in PATHS:
			expected_visits += int(PATHS[kind].has(id))
	for id in letters:
		deadline = Time.get_ticks_msec() + STALL * 1000
		if not id in scope or change_scene_to_file("res://maps/%s.tscn" % id) != OK:
			check(false, "Cannot load map " + id)
			break
		await scene_changed
		for kind in PATHS:
			if PATHS[kind].has(id):
				deadline = Time.get_ticks_msec() + STALL * 1000
				await visit(id, output, PATHS[kind][id], id + kind)
				for row in faults.take():
					check(false, id + kind + " error in " + row)
	check(completed == expected_visits, "Incomplete route run")
	print(title, " ", letters, " failures=", failures)
	done(0 if failures == 0 else 1)

func visit(id: String, output: String, route: Array, tag: String) -> void:
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	# Wait for the title to clear and the first streaming pass to settle.
	for _n in 224:
		await process_frame
	var skin = stage.piece("ground").get_node_or_null("Skin")
	var layer = skin.get_node_or_null("Dressing" if id == "d" else "SeasonStudy") if skin else null
	if not layer:
		check(false, id + " missing ground art")
		return
	var season := ""
	for name in SEASONS:
		if id in SEASONS[name]:
			season = name
	check(skin.get_meta("saejae_season", "") == season, id + " wrong season")
	check(layer.active_style == "light" if id == "d" else layer.built, id + " incomplete dressing")
	var at := Vector3(route[0], stage.ground.height(route[0], route[1]), route[1])
	var player = stage.player
	var camera = player.camera
	player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(route[2])), at))
	camera.pitch = deg_to_rad(route[3])
	for _n in 50:
		await physics_frame
	var on_floor := 0
	Input.action_press("move_forward", .60)
	for _n in STEPS:
		await physics_frame
		if player.is_on_floor():
			on_floor += 1
	Input.action_release("move_forward")
	var walked := Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()
	camera.yaw += deg_to_rad(route[4])
	for _n in 24:
		await process_frame
	check(on_floor == STEPS and walked > 2.0 and walked < 6.0 and player.is_on_floor(), id + " blocked or airborne")
	check(current_scene == stage and root.get_camera_3d() == camera and stage.get_node("Hud").visible, id + " camera or HUD")
	var ground = skin.get_node_or_null("Surface")
	var land: ShaderMaterial = layer.shader_land if id == "d" else layer.land
	check(ground and ground.get_child_count() > 0 and land != null, id + " missing painted terrain")
	if ground and land != null:
		for surface in ground.get_children():
			check(surface.material_override == land and surface.has_node("Meok"), id + " missing ground ink")
		for param in ["root_mask", "wash_field"]:
			check(land.get_shader_parameter(param) != null, id + " missing " + param)
	check_rock_ink(stage, layer, id)
	check_outlet(stage, id)
	var counts := plants(layer, player.global_position)
	check(counts.bark > 0 and counts.crown > 0 and counts.grass > 0, id + " missing foliage")
	check(counts.missing == 0, id + " uninked tree materials")
	if season == "summer":
		check(counts.summer > 0 and not layer.has_node("CherryDrift"), id + " missing summer treatment")
	for link in stage.data.links:
		check_bridge(stage.piece(link.id), link)
	check_water(id, layer)
	if season in ["autumn", "winter"]:
		check_mount(stage, skin, layer, id)
		check_season(layer, id, season, counts)
	print(title, " ", tag, " ", stage.data.title, " floor=", on_floor, " distance=", snappedf(walked,.01), " at=", player.global_position, " instances=", counts)
	if output != "":
		RenderingServer.force_draw(false, 1.0 / 60.0)
		var frame := root.get_texture().get_image()
		check(frame and frame.get_size() == root.size and frame.save_png(output.path_join(tag + ".png")) == OK, id + " capture failed")
	if season in ["autumn", "winter"] and DisplayServer.get_name() != "headless":
		check_colour(layer, ground, tag, season)
	completed += 1

# Check the actual copies on scene geometry, not just the shader files.
func check_rock_ink(stage: Node, layer: Node, id: String) -> void:
	# The ice of M~O and the dry fall of K are drawn whole by a brush of their own.
	var own: Array = layer.faces if id in "jklmno" else []
	var total := 0
	for part in stage.get_node("Pieces").get_children():
		if part.get_meta("kind", "") not in ["wall", "boulder"]:
			continue
		var skin := part.get_node_or_null("Skin")
		if not skin:
			continue
		for surface: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
			if surface.name == &"Meok" or surface.get_active_material(0) in own:
				continue
			var line := surface.get_node_or_null("Meok") as MeshInstance3D
			var paint := line.material_override as ShaderMaterial if line else null
			check(line and line.mesh and paint and paint.shader == preload("res://art/shared/season/ink_land.gdshader"), id + " missing cliff or boulder ink")
			if paint:
				check(paint.get_shader_parameter("boulder") == (part.get_meta("kind") == "boulder"), id + " wrong crown pressure on " + str(part.name))
			total += 1
	check(total > 0, id + " no rock faces checked")

# Sample the channel independently of the boundary's transform. A moving actor must
# stop at the drop, but a camera looking back from below must still see upstream.
const OUTLETS := {
	"d": [Vector3(96.5, 5.1, 272.6), Vector3.BACK],
	"f": [Vector3(-222.2, 114.81, -337.76), Vector3.LEFT],
	"g": [Vector3(-33.04, 5.3, 292.7), Vector3.BACK],
	"i": [Vector3(56.8, 6, 237), Vector3.BACK],
	"j": [Vector3(-208.2, 4.9, 299.63), Vector3.LEFT],
}

func check_outlet(stage: Node, id: String) -> void:
	var wall := stage.get_node_or_null("OutletBoundary") as StaticBody3D
	if not OUTLETS.has(id):
		check(wall == null, id + " unexpected outlet boundary")
		return
	if not wall:
		check(false, id + " missing outlet boundary")
		return
	var actor = stage.player
	var layer: int = actor.LAYER_BOUNDARY
	check(wall.collision_layer == layer and wall.collision_mask == 0, id + " wrong outlet layer")
	check((actor.collision_mask & layer) != 0, id + " actor ignores outlet")
	check((actor.camera._ball.collision_mask | actor.camera._line.collision_mask | actor._line.collision_mask) & layer == 0,
			id + " outlet obstructs camera or terrain probes")
	check(wall.find_children("*", "VisualInstance3D", true, false).is_empty(), id + " painted outlet boundary")
	var centre: Vector3 = OUTLETS[id][0]
	var flow: Vector3 = OUTLETS[id][1]
	var space := wall.get_world_3d().direct_space_state
	for offset in [-2.0, 0.0, 2.0]:
		for height in [0.5, 3.0]:
			var p: Vector3 = centre + Vector3.UP.cross(flow) * offset + Vector3.UP * height
			var ask := PhysicsRayQueryParameters3D.create(p - flow * 1.5, p + flow * 1.5, layer)
			var hit := space.intersect_ray(ask)
			check(hit.get("collider") == wall, id + " open outlet at " + str(p))
			if offset == 0.0:
				ask.collision_mask = actor.camera._line.collision_mask
				check(space.intersect_ray(ask).is_empty(), id + " terrain across water at " + str(p))

# Count submitted instances on visible streaming batches, including off-camera trees.
func plants(layer: Node, actor: Vector3) -> Dictionary:
	var seen_bark := {}
	var counts := {"bark": 0, "crown": 0, "grass": 0, "missing": 0, "summer": 0}
	for draw: MultiMeshInstance3D in layer.find_children("*", "MultiMeshInstance3D", true, false):
		if not draw.is_visible_in_tree() or not draw.multimesh:
			continue
		var mesh := draw.multimesh.mesh
		var amount := draw.multimesh.instance_count
		for i in mesh.get_surface_count():
			var paint := mesh.surface_get_material(i) as ShaderMaterial
			if not paint or not paint.shader:
				continue
			var code := paint.shader.code
			if code.contains("sansu_bark.gdshaderinc"):
				counts.bark += amount
				if not seen_bark.has(paint):
					seen_bark[paint] = true
					var wash := paint.next_pass as ShaderMaterial
					# Both sides of the fade must follow the same traveller, including on map changes.
					for mat in [paint, wash]:
						var base = mat.get_shader_parameter("actor_base") if mat else null
						check(base is Vector3 and base.distance_to(actor) < .02, "disconnected trunk fade " + paint.shader.resource_path)
			elif code.contains("sansu_crown.gdshaderinc"):
				counts.crown += amount
				if paint.get_shader_parameter("summer") == true:
					counts.summer += amount
			elif paint.shader.resource_path.ends_with("/herbs.gdshader"):
				counts.grass += amount
				continue
			else:
				continue
			# Snowy needles and birch foliage use a single pass in the approved art of A~C.
			# M~O redraw the needles from a copy with its own path and do ink them.
			if code.contains("SS_BACK") and paint.shader.resource_path != "res://art/d/snow/leaves.gdshader":
				var ink := paint.next_pass as ShaderMaterial
				if not ink or not ink.shader or not ink.shader.code.contains("#define SS_BACK"):
					counts.missing += amount
	return counts

# The pavilion's pigments in the order its shader numbers them. The cave and the gate wear
# the same shader, with seasonal copies under dusk/ and frost/.
const PIGMENTS := ["Pine", "Maru", "Giwa", "Granite", "Celadon"]
# The bank belongs to the terrain. The entrance carved into it is granite.
const CAVE_FINISHES := {
	"Skin/Mountainside": "bank",
	"Skin/Granite/Rock": "Granite",
	"Skin/StoneFloor": "/grotto/floor.gdshader",
	"Skin/Candles/Shelf": "/art/d/stone/stone.gdshader",
	"Skin/Candles/Wax": "wax",
	"Skin/Candles/Flame1": "/grotto/flame.gdshader",
	"Skin/Candles/Flame2": "/grotto/flame.gdshader",
	"Skin/Candles/Flame3": "/grotto/flame.gdshader",
	"Skin/Candles/Spill": "/grotto/spill.gdshader",
}
# The gates of L and O stand on two nodes. Pieces keeps the stonework that stops the body, under
# the name gwan/wall.gd gives it. Props/BOSS draws that stonework and the hall on top of it.
const Wall = preload("res://gwan/wall.gd")
const HALL := "Props/BOSS/Skin/Tower"
const HALL_MODELS := {"l": "res://gwan/gwan.glb", "o": "res://gwan/summit.glb"}
# Both models are built of these parts, one finish for each surface.
const HALL_FINISHES := {
	"Wall": ["Granite"], "Arch": ["Granite"], "Vault": ["Granite"], "Parapet": ["Granite"], "Piers": ["Granite"],
	"Frame": ["Pine", "Maru", "Celadon"], "Gables": ["Pine", "Maru", "Celadon"], "Brackets": ["Pine", "Celadon", "Maru"],
	"Ceiling": ["Pine", "Maru"], "Eaves": ["Celadon", "Maru"],
	"Posts": ["Pine"], "Rails": ["Pine"], "Rafters": ["Pine"], "Soffits": ["Pine"], "HipWood": ["Pine"], "Signboard": ["Pine"],
	"Maru": ["Maru"], "RafterEnds": ["Maru"], "GableEnds": ["Maru"],
	"Giwa": ["Giwa"], "Pantiles": ["Giwa"], "Maksae": ["Giwa"], "TileLaps": ["Giwa"],
	"Ridges": ["Giwa"], "Fascia": ["Giwa"], "HipEnds": ["Giwa"], "RidgeEnds": ["Giwa"],
	"Candles/Wax": ["wax"],
	"Candles/Flame1": ["/grotto/flame.gdshader"],
	"Candles/Flame2": ["/grotto/flame.gdshader"],
	"Candles/Flame3": ["/grotto/flame.gdshader"],
}
# These reach the edge of the building and carry its outline. The rest lie inside.
const HALL_EDGES := ["Wall", "Arch", "Vault", "Parapet", "Piers", "Frame", "Posts", "Rails", "Maru",
	"Eaves", "Gables", "Pantiles", "Fascia", "Ridges", "Signboard"]

func finish_matches(material: Material, finish: String, rock: Array) -> bool:
	if finish == "bank":
		return material in rock and material != null
	if finish == "wax":
		return material is StandardMaterial3D and material.vertex_color_use_as_albedo and material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	var paint := material as ShaderMaterial
	if not paint or not paint.shader or finish.is_empty():
		return false
	if finish in PIGMENTS:
		return (paint.shader.resource_path.ends_with("/jeongja/pavilion.gdshader")
			and paint.get_shader_parameter("pigment") == PIGMENTS.find(finish) and paint.get_shader_parameter("grain") is Texture2D)
	return paint.shader.resource_path.ends_with(finish)

# In the tree is not yet on the screen. A face can be hidden, empty, faded out, kept for its
# shadow alone or put on a layer the camera skips.
func drawn(face: MeshInstance3D) -> bool:
	return (face != null and face.is_visible_in_tree() and face.mesh != null and face.get_aabb().has_surface()
		and (face.layers & root.get_camera_3d().cull_mask) != 0 and face.transparency < 1.0
		and face.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)

func check_gate(stage: Node, stone: Node, id: String) -> void:
	check(stone != null, id + " missing gate stone")
	if stone:
		var body := stone.get_node_or_null("solid") as StaticBody3D
		var shapes := 0
		if body and body.get_collision_layer_value(1):
			for owner in body.get_shape_owners():
				if not body.is_shape_owner_disabled(owner):
					shapes += body.shape_owner_get_shape_count(owner)
		check(shapes > 0, id + " missing gate collision")
		check(stone.find_children("*", "MeshInstance3D", true, false).is_empty(), id + " gate stone drawn twice")
	var hall := stage.get_node_or_null(HALL)
	if not hall:
		check(false, "%s missing %s" % [id, HALL])
		return
	check(hall.scene_file_path == HALL_MODELS[id], "%s wrong gate model %s" % [id, hall.scene_file_path])
	var seen := {}
	for part: MeshInstance3D in hall.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Meok":
			continue
		var path := str(hall.get_path_to(part))
		var tag := "%s/%s" % [HALL, path]
		var finishes: Array = HALL_FINISHES.get(path, [])
		var faces := part.mesh.get_surface_count() if part.mesh else 0
		seen[path] = true
		check(drawn(part), "%s undrawn %s" % [id, tag])
		check(faces > 0 and faces == finishes.size(), "%s %s has %d surfaces, not %d" % [id, tag, faces, finishes.size()])
		for i in mini(faces, finishes.size()):
			check(finish_matches(part.get_active_material(i), finishes[i], []), "%s wrong finish on %s:%s" % [id, tag, i])
		if path in HALL_EDGES:
			var line := part.get_node_or_null("Meok") as MeshInstance3D
			var ink := line.material_override as ShaderMaterial if line else null
			check(drawn(line) and ink and ink.shader == preload("res://art/shared/season/ink_land.gdshader"), "%s uninked %s" % [id, tag])
	for path in HALL_FINISHES:
		check(seen.has(path), "%s missing %s/%s" % [id, HALL, path])

# J~O had only the grey shell. Follow every piece back to the scene, the paint and the
# tree that should have replaced it.
func check_mount(stage: Node, skin: Node, layer: Node, id: String) -> void:
	check(stage.data.map == id and root.get_node("Journey").stage == (4 if id in "jkl" else 5), id + " wrong stage")
	check(skin.scene_file_path == "res://art/%s/ground.tscn" % id and layer.index == id, id + " ground art of another map")
	var rock: Array = [layer.cliff] + layer.faces
	check(stage.piece(id + "_cave") != null, id + " missing cave")
	var gate: Node = null
	if HALL_MODELS.has(id):
		gate = stage.piece(Wall.ROW.get(id, ""))
		check_gate(stage, gate, id)
	for part in stage.get_node("Pieces").get_children():
		# The gate has its skin in Props/BOSS, and check_gate has just been over it.
		if part == gate or part.get_meta("kind", "") not in ["wall", "boulder", "cave"]:
			continue
		var cave: bool = part.get_meta("kind") == "cave"
		var seen := {}
		var faces := 0
		for surface: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			if surface.name == &"Meok":
				continue
			var path := str(part.get_path_to(surface))
			var finish: String = CAVE_FINISHES.get(path, "") if cave else "bank"
			for i in surface.mesh.get_surface_count() if surface.mesh else 0:
				check(finish_matches(surface.get_active_material(i), finish, rock), "%s wrong finish on %s/%s:%s" % [id, part.name, path, i])
				seen[path] = true
				faces += 1
		if cave:
			for path in CAVE_FINISHES:
				check(seen.has(path), "%s missing %s/%s" % [id, part.name, path])
		check(faces > 0, id + " no skin on " + str(part.name))
	var ridges := 0
	for node in stage.get_node("Sky").get_children():
		if node is MeshInstance3D:
			# The ridge beyond the map is background. It wears its own copy of the cliff paint and no line.
			var paint := node.material_override as ShaderMaterial
			check(paint and paint == layer.backdrop and paint != layer.cliff and paint.get_shader_parameter("backdrop") == true, id + " background ridge without its own paint " + str(node.name))
			check(not node.has_node("Meok"), id + " inked background ridge " + str(node.name))
			ridges += 1
	check(ridges > 0, id + " no distant ridges")
	# The grey pine is hidden, its collision is not. A real pine must stand there.
	var roots: Array[Vector2] = []
	for cell: Dictionary in layer.tree_rows.values():
		for key: String in cell:
			if key.begins_with("pine_"):
				for pose: Transform3D in cell[key]:
					roots.append(Vector2(pose.origin.x, pose.origin.z))
	for row: Dictionary in stage.data.solids:
		if row.kind != "pine":
			continue
		for spot: Array in row.at:
			var foot := Vector2(spot[0], spot[2])
			check(roots.any(func(p: Vector2) -> bool: return p.distance_to(foot) < .25), "%s no tree on the solid %s %s" % [id, row.id, foot])

# J~O. Every paint that knows the seasons must be told this one and no other, and the
# loose stones must carry the same ink as the trees.
func check_season(layer: Node, id: String, season: String, counts: Dictionary) -> void:
	var snow = layer.land.get_shader_parameter("thaw")
	check(snow is float and (snow > .55 if season == "winter" else snow == 0.), id + " wrong snow cover")
	counts.merge({"stone": 0, "silver": 0, "snow": 0})
	var seen := {}
	for draw: MultiMeshInstance3D in layer.find_children("*", "MultiMeshInstance3D", true, false):
		if not draw.is_visible_in_tree() or not draw.multimesh:
			continue
		var role := str(draw.get_meta(&"catalog", "")).get_slice("_", 0)
		var amount := draw.multimesh.instance_count
		if role in STONE:
			counts.stone += amount
		elif role == "silver":
			counts.silver += amount
		for i in draw.multimesh.mesh.get_surface_count():
			var paint := draw.multimesh.mesh.surface_get_material(i) as ShaderMaterial
			check(paint != null and paint.shader != null, "%s bare %s" % [id, role])
			if not paint or not paint.shader:
				continue
			if paint.shader.resource_path.contains("/art/d/snow/"):
				counts.snow += amount
			if seen.has(paint):
				continue
			seen[paint] = true
			if role in STONE and paint.shader.code.contains("SS_BACK"):
				var ink := paint.next_pass as ShaderMaterial
				check(ink and ink.shader and ink.shader.code.contains("#define SS_BACK"), "%s uninked %s" % [id, role])
			for uniform in paint.shader.get_shader_uniform_list():
				if uniform.name in SEASONS:
					check((paint.get_shader_parameter(uniform.name) == true) == (uniform.name == season),
						"%s %s=%s on %s" % [id, uniform.name, paint.get_shader_parameter(uniform.name), role])
	check(counts.stone > 0, id + " no loose stones")
	check(counts.snow > 0 if season == "winter" else counts.snow == 0, id + " wrong snow brushes")
	if id == "j":
		check(counts.silver > 0, "j has no silver grass")

# J~O. Average the pixels that one kind of paint puts on screen from the current camera.
# Everything else leaves the frame, so no hill can hide a mistake. The sun leaves with it
# unless it is put on the spare layer too; without it only the shade of the paint is read.
func tint(faces: Array) -> Color:
	var camera := root.get_camera_3d()
	var hud: CanvasLayer = current_scene.get_node("Hud")
	var lens := camera.cull_mask
	var air := camera.environment
	var dark: Environment = root.find_world_3d().environment.duplicate()
	dark.background_mode = Environment.BG_COLOR
	dark.background_color = Color.BLACK
	dark.fog_enabled = false
	var layers := faces.map(func(face: VisualInstance3D) -> int: return face.layers)
	for face: VisualInstance3D in faces:
		face.layers = SPARE
	camera.cull_mask = SPARE
	camera.environment = dark
	hud.hide()
	RenderingServer.force_draw(false, 0.)
	var frame := root.get_texture().get_image()
	hud.show()
	camera.environment = air
	camera.cull_mask = lens
	for i in faces.size():
		faces[i].layers = layers[i]
	var sum := Vector3.ZERO
	var count := 0
	for y in range(0, frame.get_height(), 3):
		for x in range(0, frame.get_width(), 3):
			var c := frame.get_pixel(x, y)
			if c.r + c.g + c.b > .06:
				sum += Vector3(c.r, c.g, c.b)
				count += 1
	sum /= maxi(count, 1)
	return Color(sum.x, sum.y, sum.z, float(count) * 9. / (frame.get_width() * frame.get_height()))

# What the walk itself shows, in the shade of the paint. Spring and summer crowns average
# red/green .55-.70 on these screens and their ground .49-.63; the autumn ones 1.15-1.80
# and .83-.97. Snow lifts the ground from blue .54 at most to .83 at least. Each limit
# sits between the two sides. A walk without a crown in view leaves them to check_crowns.
func check_colour(layer: Node, ground: Node, tag: String, season: String) -> void:
	var crowns := {} # Every kind of tree that turns with the year, and its batches.
	for draw: MultiMeshInstance3D in layer.find_children("*", "MultiMeshInstance3D", true, false):
		if not draw.is_visible_in_tree() or not draw.multimesh:
			continue
		# Pines stay green. The asset name tells them apart, for their snow paint has no species.
		var kind := str(draw.get_meta(&"catalog", "")).get_slice("_", 0)
		for i in draw.multimesh.mesh.get_surface_count():
			var paint := draw.multimesh.mesh.surface_get_material(i) as ShaderMaterial
			if paint and paint.shader and paint.shader.code.contains("sansu_crown.gdshaderinc"):
				check(kind != "", tag + " crown without an asset name")
				if kind != "pine":
					crowns.get_or_add(kind, []).append(draw)
				break
	var broadleaf := []
	for draws: Array in crowns.values():
		broadleaf.append_array(draws)
	var leaf := tint(broadleaf)
	var land := tint(ground.get_children())
	print(title, " ", tag, " colour leaf=", leaf, " land=", land, " crowns in view=", percent(leaf.a))
	if season == "autumn":
		check(leaf.a == 0. or (leaf.r > leaf.g and leaf.r > leaf.b), tag + " crowns have not turned")
		check(land.r > land.g * .74, tag + " spring ground")
	else:
		check(leaf.g <= maxf(leaf.r, leaf.b), tag + " green leaves in the snow")
		check(land.r > .4 and land.b > .68, tag + " bare ground")
	check_crowns(layer, crowns, tag, season)

func percent(share: float) -> String:
	return "%.2f%%" % (share * 100.) if share > 0. else "none"

# A walk may end before a cliff or an open slope with no broadleaf tree in view, and one
# average can hide a kind that stayed green. So every kind is read once more on its own,
# in full sun, by a spare camera 14 m from its tree nearest to the walk. The game keeps
# its camera and clock. Read this way spring and summer crowns have red/green .50-.93 and
# autumn ones 1.13-2.74; only blossom comes near them, with red/blue 1.1 against 1.9.
func check_crowns(layer: Node, crowns: Dictionary, tag: String, season: String) -> void:
	var here: Vector3 = current_scene.player.global_position
	var nearest := {}
	for cell: Dictionary in layer.tree_rows.values():
		for key: String in cell:
			var kind := key.get_slice("_", 0)
			if kind in ["pine", "birch"]:
				continue
			for pose: Transform3D in cell[key]:
				if not nearest.has(kind) or here.distance_to(pose.origin) < here.distance_to(nearest[kind].origin):
					nearest[kind] = pose
	var lens := root.get_camera_3d()
	var eye := Camera3D.new()
	eye.fov = lens.fov
	eye.far = lens.far
	root.add_child(eye)
	eye.make_current()
	var suns := current_scene.find_children("*", "DirectionalLight3D", true, false)
	for sun: DirectionalLight3D in suns:
		sun.layers |= SPARE
	var kinds := 0
	for kind: String in nearest:
		var away := here.distance_to(nearest[kind].origin)
		var line := "%s %s crown %s %d m away " % [title, tag, kind, roundi(away)]
		if away > REACH:
			print(line, "not read, too far to be drawn")
			continue
		kinds += 1
		if not crowns.has(kind):
			check(false, "%s %s is planted but not drawn" % [tag, kind])
			continue
		var heart: Vector3 = nearest[kind] * crowns[kind][0].multimesh.mesh.get_aabb().get_center()
		var side := (here - heart) * Vector3(1, 0, 1)
		eye.look_at_from_position(heart + side.normalized() * 14., heart)
		eye.force_update_transform()
		var leaf := tint(crowns[kind])
		print(line, "sample=", percent(leaf.a), " colour=", Vector3(leaf.r, leaf.g, leaf.b).snappedf(.001), " red/green=", snappedf(leaf.r / maxf(leaf.g, .001), .01))
		check(leaf.a > .005, "%s %s shows no crown" % [tag, kind])
		if season == "autumn":
			check(leaf.r > leaf.g * 1.03 and leaf.r > leaf.b * 1.4, "%s %s has not turned" % [tag, kind])
		else:
			check(leaf.g <= maxf(leaf.r, leaf.b), "%s %s is green in the snow" % [tag, kind])
	if kinds == 0:
		print(title, " ", tag, " crown none to read")
		check(season == "winter", tag + " has no broadleaf tree to turn")
	for sun: DirectionalLight3D in suns:
		sun.layers &= ~SPARE
	lens.make_current()
	eye.free()

# The first bridge starts hidden. Check its actual render material, not visibility.
func check_bridge(piece: Node, link: Dictionary) -> void:
	var skin := piece.get_node_or_null("Skin") if piece else null
	if not skin or skin.get_child_count() == 0:
		check(false, link.id + " missing bridge skin")
		return
	if not skin.scene_file_path.is_empty():
		return # The default stone wash only applies to generated bridge shells.
	for draw in skin.get_children():
		var mat := draw.material_override as ShaderMaterial if draw is MeshInstance3D else null
		if not mat or not mat.shader or not mat.shader.resource_path.ends_with("/stone_link.gdshader"):
			check(false, link.id + " placeholder bridge")
			continue
		var span := Vector4(link.from.x, link.from.z, link.to.x, link.to.z)
		check(mat.get_shader_parameter("span") == span and is_equal_approx(mat.get_shader_parameter("width"), link.w), link.id + " mismatched bridge dimensions")
		check(mat.get_shader_parameter("paper") and mat.get_shader_parameter("vale") and draw.has_node("Meok"), link.id + " missing bridge wash or ink")

func check_water(id: String, layer: Node) -> void:
	if id != "d" and not id in RIVERS:
		return # B, C, E, K~O have no water plan. K falls dry and M walks on ice.
	var kind := "Yeoul" if id == "d" else "SummerWater"
	var water := layer.find_child(kind, true, false) as MeshInstance3D
	if not water or not water.mesh or not water.is_visible_in_tree():
		check(false, id + " missing " + kind)
		return
	var mesh := water.mesh as ArrayMesh
	check(mesh.get_surface_count() >= 4, id + " incomplete water surface")
	for surface in mesh.get_surface_count():
		check(water.get_active_material(surface) is ShaderMaterial, id + " placeholder water")
	var channel := mesh.surface_find_by_name("channel")
	var sheet := mesh.surface_find_by_name("fall")
	if channel < 0 or sheet < 0:
		check(false, id + " missing channel or falling sheet")
		return
	var river := mesh.surface_get_arrays(channel)
	var fall_mesh := mesh.surface_get_arrays(sheet)
	if id == "d":
		check_yeoul(river, fall_mesh)
		return
	for slot in [channel, sheet]:
		var kind_name := mesh.surface_get_name(slot)
		var mat := water.get_active_material(slot) as ShaderMaterial
		check(mat and mat.shader and mat.shader.resource_path.ends_with("/summer_" + kind_name + ".gdshader"), id + " wrong " + kind_name + " material")
	var plan: Dictionary = load("res://maps/%s_water.gd" % id).PLAN
	for branch in plan.rivers:
		for reach in branch.reaches:
			check(reach in mesh.get_meta("reaches", []), id + " missing " + reach)
	for fall in plan.falls:
		check(fall.id in mesh.get_meta("falls", []), id + " missing " + fall.id)
	check_spillways(id, river, fall_mesh, water.get("survey"))
	check_landings(id, fall_mesh, water.get_active_material(channel), water.get("survey").falls())

# Reconstruct the visible curtain's waterline from the emitted mesh. Its centre
# and edges must lie in the white core sent to the actual channel material.
func check_landings(id: String, sheet: Array, mat: ShaderMaterial, falls: Array) -> void:
	var feet: PackedVector4Array = mat.get_shader_parameter("feet")
	var jets: PackedVector4Array = mat.get_shader_parameter("jets")
	var pos: PackedVector3Array = sheet[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = sheet[Mesh.ARRAY_TEX_UV]
	var ink: PackedFloat32Array = sheet[Mesh.ARRAY_CUSTOM0]
	var starts := PackedInt32Array()
	for i in pos.size():
		if uv[i].x == -1.0 and ink[i * 4 + 3] == 0.0:
			starts.append(i)
	if starts.size() != falls.size() or feet.size() < falls.size() or jets.size() < falls.size():
		check(false, id + " incomplete waterfall contacts")
		return
	starts.append(pos.size())
	for i in falls.size():
		var jet := jets[i]
		var foot := feet[i]
		var along := Vector2(jet.x, jet.y)
		var width := 2 * maxi(12, ceili(falls[i].width * 2.5)) + 1
		if falls[i].wall.is_empty():
			var ceiling: float = falls[i].foot.y + falls[i].drop
			var high := -INF
			for n in range(starts[i], starts[i + 1]):
				high = maxf(high, pos[n].y)
			check(high <= ceiling + 0.001, "%s water runs %.3f m up the bank" % [falls[i].id, high - ceiling])
		var missed := 0
		for j in range(starts[i], starts[i] + width):
			if absf(uv[j].x) > 0.86:
				continue
			var covered := false
			for n in range(j, starts[i + 1] - width, width):
				var a := pos[n]
				var b := pos[n + width]
				if a.y > foot.y and b.y <= foot.y:
					var hit := a.lerp(b, inverse_lerp(a.y, b.y, foot.y))
					var offset := Vector2(hit.x - foot.x, hit.z - foot.z)
					var gap := Vector2(absf(along.dot(offset)) - foot.w, absf(along.cross(offset)) - jet.w)
					covered = gap.max(Vector2.ZERO).length() <= 0.20 * jet.z + 0.001
					break
			if not covered:
				missed += 1
		check(missed == 0, "%s misses foam on %d strands" % [falls[i].id, missed])

func check_spillways(id: String, river: Array, sheet: Array, survey: RefCounted) -> void:
	# The river and the taper leading into each fall must share a whole row of
	# indices. Coincident copies can still disagree on depth, speed, UV or foam.
	var points: PackedVector3Array = river[Mesh.ARRAY_VERTEX]
	var ink: PackedFloat32Array = river[Mesh.ARRAY_CUSTOM0]
	var order: PackedInt32Array = river[Mesh.ARRAY_INDEX]
	var used := PackedByteArray()
	used.resize(points.size())
	var foam_loss := 0.0
	for i in range(0, order.size(), 3):
		var a := order[i]
		var b := order[i + 1]
		var c := order[i + 2]
		# CUSTOM0.z grows from 0 in the channel to 1 on the lip.
		var side := 1 if ink[4 * a + 2] == 0.0 and ink[4 * b + 2] == 0.0 and ink[4 * c + 2] == 0.0 else 2
		used[a] |= side
		used[b] |= side
		used[c] |= side
		if side == 2:
			# White water from upstream must carry through the taper.
			for j in range(i, i + 3):
				var u := 4 * order[j]
				var v := 4 * order[i if j == i + 2 else j + 1]
				if ink[u + 2] < ink[v + 2]:
					foam_loss = maxf(foam_loss, ink[u + 1] - ink[v + 1])
	var falls: Array = survey.falls()
	var row := preload("res://art/shared/hydro/course.gd").BANDS + 1
	var shared_count := used.count(3)
	check(shared_count == row * falls.size(), "%s river to spillway: %d of %d shared vertices" % [id, shared_count, row * falls.size()])
	check(is_zero_approx(foam_loss), "%s foam loss before lip: %.3f" % [id, foam_loss])
	# A complete waterfall needs every vertex on its crest to be shared by the
	# upstream apron, with or without a wall behind it, and has to end in its pool.
	var curtain: PackedVector3Array = sheet[Mesh.ARRAY_VERTEX]
	var strokes: PackedFloat32Array = sheet[Mesh.ARRAY_CUSTOM0]
	var rim := {}
	for i in points.size():
		if ink[4 * i + 2] == 1.0:
			rim[points[i]] = river[Mesh.ARRAY_TEX_UV][i].x
	var joined := {}
	for i in curtain.size():
		var p := curtain[i]
		if rim.has(p) and strokes[4 * i + 3] == 0.0 and is_equal_approx(rim[p], sheet[Mesh.ARRAY_TEX_UV][i].x):
			joined[p] = true
	for drop: Dictionary in falls:
		# Bare ground has no edge to measure from. The water may turn over anywhere on it.
		var lip: Array = drop.line if drop.wall.is_empty() else [drop.line[1]]
		var shared := 0
		for p: Vector3 in joined:
			if lip.any(func(spot: Dictionary) -> bool: return p.distance_to(spot.pos) < drop.width + 2.):
				shared += 1
		check(shared == maxi(12, ceili(drop.width * 2.5)) + 1, drop.id + " broken spillway edge")
		var low := INF
		for p in curtain:
			if Vector2(p.x - drop.foot.x, p.z - drop.foot.z).length() < drop.width + 2.:
				low = minf(low, p.y)
		check(low <= survey.sections(drop.to)[0].surface, drop.id + " hangs above its pool")

func check_yeoul(river: Array, sheet: Array) -> void:
	# D's centreline has three starts: the headwater, the pool below the
	# waterfall and the western tributary. The southern slide is continuous.
	var points: PackedVector3Array = river[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = river[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = river[Mesh.ARRAY_INDEX]
	var starts := {}
	var rim := {}
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	var crest = river[Mesh.ARRAY_CUSTOM0]
	for i in points.size():
		if uv[i].x == 0.0:
			starts[i] = true
		if crest != null and crest[i] == 1.0:
			rim[points[i]] = 0.5 * (uv[i].x + 1.0)
			if uv[i].x == -1.0:
				left = points[i]
			if uv[i].x == 1.0:
				right = points[i]
	var folds := 0
	var longest := 0.0
	for i in order.size():
		var a := order[i]
		if i % 3 == 0:
			var ab := points[order[i + 1]] - points[a]
			var ac := points[order[i + 2]] - points[a]
			if ab.cross(ac).y <= 0.0:
				folds += 1
		if uv[a].x != 0.0:
			continue
		# Interior edges occur in both directions. Count only downstream.
		var b := order[i - 2 if i % 3 == 2 else i + 1]
		if uv[b].x == 0.0 and uv[b].y > uv[a].y:
			starts.erase(b)
			longest = maxf(longest, uv[b].y - uv[a].y)
	check(folds == 0, "D folded or collapsed water triangles: %d" % folds)
	check(starts.size() == 3, "D disconnected channel: %d starts" % starts.size())
	# Longitudinal UV is in metres. The widest station gap is half a metre.
	check(longest <= 0.501, "D longitudinal UV jumped %.3f m" % longest)
	var curtain: PackedVector3Array = sheet[Mesh.ARRAY_VERTEX]
	var across: PackedVector2Array = sheet[Mesh.ARRAY_TEX_UV]
	var shared := {}
	var overhang := 0.0
	var out := left.direction_to(right).cross(Vector3.UP)
	var turned := false
	var folded := 0
	for i in curtain.size():
		var p := curtain[i]
		# A matching crest alone missed ribbons that immediately bent
		# backwards into the rock or jumped sideways on the next row.
		var drop := left.y - p.y
		if drop > 0.0 and drop <= 0.90:
			var advance := (p - left).dot(out)
			var spread := p - out * advance + Vector3.UP * drop
			turned = turned or drop > 0.25
			if advance < -0.001 or spread.distance_to(Geometry3D.get_closest_point_to_segment(spread, left, right)) > 0.08:
				folded += 1
		if across[i].y != 0.0:
			continue
		# Narrow ribbons may start between main vertices, never beyond the lip.
		if left != right:
			var foot := Geometry3D.get_closest_point_to_segment(p, left, right)
			overhang = maxf(overhang, p.distance_to(foot))
		if rim.has(p) and is_equal_approx(across[i].x, rim[p]):
			shared[p] = true
	var width := preload("res://art/shared/hydro/d_water.gd").BANDS + 1
	check(turned and folded == 0, "D folded waterfall lip: %d vertices" % folded)
	check(overhang < 0.001, "D ribbon outside crest by %.3f m" % overhang)
	check(shared.size() == width, "D river to waterfall: %d of %d shared vertices" % [shared.size(), width])
