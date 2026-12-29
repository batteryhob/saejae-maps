extends SceneTree
## Run against the actual game after the first Godot import.
## godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/nine.gd -- abcdefghi
## For a PNG per route, use GL Compatibility with --disable-render-loop and add
## an absolute output directory after the map letters. Use a fresh game profile.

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
	"i": [-63.0, -76.0, -80, -12, -65]
}
# Second interior paths cover mixed forest and understory away from the falls.
const FOREST := {
	"g": [-38., 234., 9.09, 2.71, 0],
	"h": [-22., 245., 90., -.49, 0],
	"i": [-51., 12., -28.81, 4.49, 0],
}
const STEPS := 120
var failures := 0
var completed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, tag: String) -> void:
	if not ok:
		failures += 1
		push_error(tag)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var letters := args[0] if not args.is_empty() else "abcdefghi"
	var output := args[1] if args.size() > 1 else ""
	if letters.is_empty() or args.size() > 2 or Engine.physics_ticks_per_second != 60:
		push_error("Expected map letters [a-i] and an optional capture folder at 60 ticks/s")
		quit(2)
		return
	if output != "":
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("PNG export needs a renderer and an absolute output path")
			quit(2)
			return
	var expected_visits := letters.length()
	for id in letters:
		if FOREST.has(id):
			expected_visits += 1
	for id in letters:
		if not WALK.has(id) or change_scene_to_file("res://maps/%s.tscn" % id) != OK:
			check(false, "Cannot load map " + id)
			break
		await scene_changed
		await visit(id, output, WALK[id], id)
		if FOREST.has(id):
			await visit(id, output, FOREST[id], id + "-forest")
	check(completed == expected_visits, "Incomplete route run")
	print("NINE ", letters, " failures=", failures)
	quit(0 if failures == 0 else 1)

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
	var season := "thaw" if id in "abc" else ("spring" if id in "def" else "summer")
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
	check_rock_ink(stage, id)
	var counts := plants(layer, player.global_position)
	check(counts.bark > 0 and counts.crown > 0 and counts.grass > 0, id + " missing foliage")
	check(counts.missing == 0, id + " uninked tree materials")
	if id in "ghi":
		check(counts.summer > 0 and not layer.has_node("CherryDrift"), id + " missing summer treatment")
	for link in stage.data.links:
		check_bridge(stage.piece(link.id), link)
	check_water(id, layer)
	print("NINE ", tag, " ", stage.data.title, " floor=", on_floor, " distance=", snappedf(walked,.01), " at=", player.global_position, " instances=", counts)
	if output != "":
		RenderingServer.force_draw(false, 1.0 / 60.0)
		var frame := root.get_texture().get_image()
		check(frame and frame.get_size() == root.size and frame.save_png(output.path_join(tag + ".png")) == OK, id + " capture failed")
	completed += 1

# Check the actual copies on scene geometry, not just the shader files.
func check_rock_ink(stage: Node, id: String) -> void:
	var total := 0
	for part in stage.get_node("Pieces").get_children():
		if part.get_meta("kind", "") not in ["wall", "boulder"]:
			continue
		var skin := part.get_node_or_null("Skin")
		if not skin:
			continue
		for surface: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
			if surface.name == &"Meok":
				continue
			var line := surface.get_node_or_null("Meok") as MeshInstance3D
			var paint := line.material_override as ShaderMaterial if line else null
			check(line and line.mesh and paint and paint.shader == preload("res://art/shared/season/ink_land.gdshader"), id + " missing cliff or boulder ink")
			if paint:
				check(paint.get_shader_parameter("boulder") == (part.get_meta("kind") == "boulder"), id + " wrong crown pressure on " + str(part.name))
			total += 1
	check(total > 0, id + " no rock faces checked")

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
			elif code.contains("sansu_crown.gdshaderinc") and not paint.get_shader_parameter("species") in [3,6,7]:
				counts.crown += amount
				if paint.get_shader_parameter("summer") == true:
					counts.summer += amount
			elif paint.shader.resource_path.ends_with("/herbs.gdshader"):
				counts.grass += amount
				continue
			else:
				continue
			# Snowy needles and birch foliage use a single pass in the approved art.
			if code.contains("SS_BACK"):
				var ink := paint.next_pass as ShaderMaterial
				if not ink or not ink.shader or not ink.shader.code.contains("#define SS_BACK"):
					counts.missing += amount
	return counts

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
	if id in "bce":
		return
	var kind := "SummerWater" if id in "ghi" else ("Yeoul" if id == "d" else "MountainStream")
	var water := layer.find_child(kind, true, false) as MeshInstance3D
	if not water or not water.mesh or not water.is_visible_in_tree():
		check(false, id + " missing " + kind)
		return
	check(water.mesh.get_surface_count() >= (3 if id in "af" else 4), id + " incomplete water surface")
	for surface in water.mesh.get_surface_count():
		check(water.get_active_material(surface) is ShaderMaterial, id + " placeholder water")
	if id in "ghi":
		var mesh := water.mesh as ArrayMesh
		for kind_name in ["channel", "fall"]:
			var slot := mesh.surface_find_by_name(kind_name)
			var mat := water.get_active_material(slot) as ShaderMaterial if slot >= 0 else null
			check(mat and mat.shader and mat.shader.resource_path.ends_with("/summer_" + kind_name + ".gdshader"), id + " wrong " + kind_name + " material")
		var plan: Dictionary = load("res://maps/%s_water.gd" % id).PLAN
		for river in plan.rivers:
			for reach in river.reaches:
				check(reach in water.mesh.get_meta("reaches", []), id + " missing " + reach)
		for fall in plan.falls:
			check(fall.id in water.mesh.get_meta("falls", []), id + " missing " + fall.id)
		# A complete waterfall needs every vertex on its crest to be shared
		# by the upstream apron. Check actual positions on the rendered mesh.
		var channel := mesh.surface_find_by_name("channel")
		var sheet := mesh.surface_find_by_name("fall")
		if channel < 0 or sheet < 0:
			return
		var river := mesh.surface_get_arrays(channel)
		var rim := {}
		for i in river[Mesh.ARRAY_VERTEX].size():
			if river[Mesh.ARRAY_TEX_UV2][i].y < -2.99:
				rim[river[Mesh.ARRAY_VERTEX][i]] = true
		var joined := {}
		for p: Vector3 in mesh.surface_get_arrays(sheet)[Mesh.ARRAY_VERTEX]:
			if rim.has(p):
				joined[p] = true
		for drop: Dictionary in water.get("survey").falls():
			if drop.wall.is_empty():
				continue
			var shared := 0
			for p in joined:
				if p.distance_to(drop.line[1].pos) < drop.width + 2.:
					shared += 1
			check(shared == maxi(12, ceili(drop.width * 2.5)) + 1, drop.id + " broken spillway edge")
