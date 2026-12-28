extends SceneTree
## godot --headless --path <copy> --script <absolute>/check_maps.gd -- d painted
## 한 프로세스에서 한 맵만 연다. 같은 원본으로 만든 사본끼리 digest를 비교한다.

var errors := PackedStringArray()
var report := {"digest": "", "bodies": 0, "shapes": 0, "cameras": 0, "exits": []}
var bodies: Array[CollisionObject3D] = []
var fields: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _finish(problem := "") -> void:
	if not problem.is_empty():
		errors.append(problem)
	report.errors = errors
	report.ok = errors.is_empty()
	print("ART_CHECK ", JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["a", "b", "c", "d", "e", "f"] \
			or args[1] not in ["raw", "foundation", "painted", "study"]:
		_finish("Expected -- <a-f> <raw|foundation|painted|study>")
		return
	report.map = args[0]
	report.mode = args[1]
	create_timer(90.0, true, false, true).timeout.connect(_finish.bind("Map check timed out"))
	if change_scene_to_file("res://maps/%s.tscn" % report.map) != OK:
		_finish("Cannot open map")
		return
	await scene_changed
	var stage = current_scene
	if not stage.has_method("snapshot") or not stage.has_signal("playable"):
		_finish("Missing map interface")
		return
	if not stage.snapshot().playable:
		await stage.playable
	# Dressing은 playable을 받은 뒤 다음 물리 틱까지 초기화한다.
	for tick in 4:
		await physics_frame
	if current_scene != stage or not stage.snapshot().playable or stage.data.map != report.map:
		_finish("Expected playable map")
		return
	_collect(root, false)
	var camera := stage.get_node_or_null("Player/Camera") as Camera3D
	if not camera or report.cameras != 1 or root.get_camera_3d() != camera or stage.player.camera != camera:
		errors.append("Expected only the active player camera")
	var hud := stage.get_node_or_null("Hud") as CanvasLayer
	report.hud = hud != null and hud.visible and hud.get_child_count() > 0
	if not report.hud:
		errors.append("Missing or hidden HUD")
	report.msaa_4x = root.msaa_3d == Viewport.MSAA_4X
	if not report.msaa_4x:
		errors.append("Expected 4x MSAA")
	_check_art(stage)
	_digest(camera)
	_finish()


func _collect(node: Node, visual: bool) -> void:
	visual = visual or node.name == &"Skin" or node.name == &"Sky"
	if visual and ("collision_layer" in node or node is CollisionShape3D or node is CollisionPolygon3D
			or node is Camera3D or node is Camera2D):
		errors.append("Physics or camera under art at %s" % node.get_path())
	if node is Camera3D:
		report.cameras += 1
	if node is CollisionObject3D:
		bodies.append(node)
	if node.has_method("plant_rows"):
		fields.append(node)
	for child in node.get_children(true):
		_collect(child, visual)


func _check_art(stage: Node) -> void:
	var skin := stage.get_node_or_null("Pieces/ground/Skin") as Node3D
	if not skin or not skin.is_visible_in_tree():
		errors.append("Missing or hidden ground Skin")
		return
	var raw: bool = report.mode == "raw"
	var path := "" if raw else "res://art/%s/ground.tscn" % report.map
	var season := "" if raw else ("thaw" if report.map in ["a", "b", "c"] else "spring")
	report.ground = skin.scene_file_path
	report.season = skin.get_meta("saejae_season", "")
	if report.ground != path or report.season != season:
		errors.append("Unexpected ground scene or season")
	var dressing := skin.get_node_or_null("Dressing")
	report.dressing = dressing != null
	var study := skin.get_node_or_null("SeasonStudy")
	if report.mode == "study" and report.map != "d":
		if not study or not study.get("built"):
			errors.append("Season study missing")
		else:
			report.stands = study.get("counts")
			_check_meadow(study)
			_check_stream(study)
			if report.stands.get("pine", 0) <= 0 or report.stands.get("grass", 0) <= 0:
				errors.append("No vegetation in study")
	elif study:
		errors.append("Unexpected study layer")
	if report.mode in ["painted", "study"] and report.map == "d":
		# d_pine1 등 다른 조각에 붙은 이전 field도 중복으로 센다.
		if not dressing or fields.size() != 1 or fields[0] != dressing:
			errors.append("Only ground/Skin/Dressing may own plant_rows")
			return
		var brush := dressing.get("brush_layer") as CanvasLayer
		report.brush_off = brush != null and brush.is_inside_tree() and not brush.visible and dressing.get("brush_index") == 0
		if not report.brush_off:
			errors.append("Expected the screen brush to be off")
	elif dressing or not fields.is_empty():
		errors.append("Unexpected D dressing")


func _check_meadow(study: Node) -> void:
	# The six starting points are fixed by the study hashes. Fail if a
	# cached D exposure texture was kept or an entire plant group vanishes.
	for mat in study.get("paints").values():
		if mat.shader.resource_path.ends_with("/herbs.gdshader") and (
				not study.get("site_wash") or mat.get_shader_parameter("site") != study.get("site_wash")):
			errors.append("Foreign exposure map in local grass")
	for key in {"e": ["fern","clubmat","flower"], "f": ["azalea","yellow","flower"]}.get(report.map, []):
		if report.stands.get(key, 0) <= 0:
			errors.append("Missing spring group " + key)
	if report.map != "c":
		return
	var mask: Image = study.get("mask")
	var bounds: Rect2 = study.get("bounds")
	var here: Vector3 = current_scene.player.global_position
	if mask.get_pixelv(Vector2i(Vector2(here.x, here.z) - bounds.position)).a <= .60:
		errors.append("Missing gully axis at BC entrance")


func _digest(camera: Camera3D) -> void:
	# 실행마다 달라지는 RID와 자동 생성된 모양 노드 이름은 제외한다.
	# 소유자별 변환과 물리 서버가 쓰는 실제 면·치수는 한 모양씩 해시에 넣는다.
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	bodies.sort_custom(func(a, b): return str(a.get_path()) < str(b.get_path()))
	report.bodies = bodies.size()
	for body in bodies:
		hash.update(var_to_bytes([str(body.get_path()), body.get_class(), body.global_transform,
				body.collision_layer, body.collision_mask, body.disable_mode, body.can_process()]))
		for owner in body.get_shape_owners():
			hash.update(var_to_bytes([body.shape_owner_get_transform(owner), body.is_shape_owner_disabled(owner)]))
			for index in body.shape_owner_get_shape_count(owner):
				var shape := body.shape_owner_get_shape(owner, index)
				hash.update(var_to_bytes([shape.get_class(), shape.margin, PhysicsServer3D.shape_get_data(shape.get_rid())]))
				report.shapes += 1
		if body.get_meta("kind", "") in ["portal", "gate"]:
			var row: Dictionary = body.get("row")
			report.exits.append([row.id, row.kind, row.get("to", ""), row.get("requires", [])])
	if report.shapes == 0 or report.exits.is_empty():
		errors.append("Missing collision shapes or exits")
	hash.update(var_to_bytes([report.map, report.exits, report.cameras]))
	if camera:
		hash.update(var_to_bytes([camera.global_transform, camera.fov, camera.near, camera.far]))
	report.digest = hash.finish().hex_encode()


# A and F join two handoff reaches with one visual waterfall. Test the
# submitted strip, not just the presence of the source file or floor data.
func _check_stream(layer: Node) -> void:
	var water := layer.get_node_or_null("MountainStream") as MeshInstance3D
	if not report.map in ["a", "f"]:
		if water:errors.append("Unexpected water in a dry valley")
		return
	if not water or not water.is_visible_in_tree() or not water.mesh or water.mesh.get_surface_count()!=3:
		errors.append("Missing stream, waterfall or mist")
		return
	var surface := water.get_active_material(0) as ShaderMaterial
	var mist := water.get_active_material(1) as ShaderMaterial
	if not surface or not mist or not surface.shader or not mist.shader:
		errors.append("Water material detached")
		return
	if not surface.shader.resource_path.ends_with("/hydro/af_water.gdshader") or not mist.shader.resource_path.ends_with("/fall/spray.gdshader"):
		errors.append("Unexpected water shader")
	var drop := water.get_active_material(2) as ShaderMaterial
	if not drop or drop.shader != mist.shader or drop.get_shader_parameter("kind") != 1:
		errors.append("Missing ballistic spray")
	if not surface.shader.code.contains("foot_wash(") or not surface.shader.code.contains("receiving_pool("):
		errors.append("Missing shared wake or eddy")
	var pool = surface.get_shader_parameter("eddy_pool")
	if not pool is Vector4 or pool.w<=0.:
		errors.append("Missing receiving pool")
	var sheet := water.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = sheet[Mesh.ARRAY_VERTEX]
	var marks: PackedColorArray = sheet[Mesh.ARRAY_COLOR]
	const COLUMNS := 9
	var rows := positions.size()/COLUMNS
	var falling := 0
	var foam := 0
	if rows < 3 or rows*COLUMNS!=positions.size() or sheet[Mesh.ARRAY_INDEX].size()!=(rows-1)*6*(COLUMNS-1) or marks.size()!=positions.size():
		errors.append("Incomplete nine-column water strip")
		return
	for i in range(1,rows-1):
		var mid := i*COLUMNS+4
		var point := positions[mid]
		if not point.is_finite() or (i>1 and point.y>positions[mid-COLUMNS].y+.002):
			errors.append("Water axis rises upstream-to-downstream")
			return
		if marks[mid].b>.65:falling+=1
		if marks[mid].a>.65:foam+=1
	var spray: int = water.mesh.surface_get_array_len(1)
	var pearls: int = water.mesh.surface_get_array_len(2)
	if falling==0 or foam==0 or spray!=48*4 or pearls!=392*4:
		errors.append("Missing waterfall, pool foam or spray")
	var foot := positions[COLUMNS * 2 + 4]
	var edge := positions[(rows-3) * COLUMNS + 4]
	if not _wake_at(water, surface, foot) or not _wake_at(water, surface, edge):
		errors.append("Wake lost, detached, above water or did not expire")
	report.water = {"rows":rows,"falling":falling,"foam":foam,"spray":spray,"pearls":pearls}

# Feed a synthetic foot phase at each real reach. Do not move the game actor.
func _wake_at(channel, paint: ShaderMaterial, point: Vector3) -> bool:
	var pace := Vector3.RIGHT
	var at := point - Vector3(.084,0,.104)
	channel.track(1., at, pace, -1)
	channel.track(0., at, pace, 0)
	var wet: PackedVector4Array = paint.get_shader_parameter("footprints")
	if wet.size()!=4:return false
	var seen := 0
	for mark in wet:
		if mark.w > 0.:
			if Vector3(mark.x,mark.y,mark.z).distance_to(point) > .001:return false
			seen+=1
	channel.track(.8,at,pace,-1)
	channel.track(0.,at+Vector3.UP*2.,pace,0)
	for mark in paint.get_shader_parameter("footprints"):
		if mark.w>0.:return false
	return seen==1
