extends SceneTree
## Inspect the real, visible GL batches. The dummy renderer returns identity
## transforms and a survey callback would bypass the streaming code entirely.
const STEPS := [0, 2, 4, 14, 4, 2, 0]
const LEVELS := [0, 1, 2, 2, 2, 1, 0]
var id: String
var failures := 0
var checks := 0
var checked_meshes := {}
var checked_grass := {}
var land: ShaderMaterial
var registry := {}
var coverage := 0

func check_draw(draw: MultiMeshInstance3D):
    expect(draw.visibility_range_begin == 0. and draw.visibility_range_end == 0., "second cutoff on streamed tree")
    var camera := root.get_camera_3d()
    expect(camera != null and (camera.cull_mask & draw.layers) != 0, "tree hidden from game camera")
    expect(draw.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "tree draws only its shadow")

# Check every far cluster, including the ones currently hidden. Each map
# has a single resident batch for every distant tree. The moving window
# can take ownership of any cluster without changing its anchor or shape.
func register_blocks(layer, rows: Array):
    var blocks: Dictionary = layer.distant if id == "d" else layer.tree_blocks
    for row in rows:
        var foot := Vector2(row.x, row.z)
        registry[foot] = row
    var seen := {}
    for block in blocks:
        for draw in blocks[block].get_children():
            check_draw(draw)
            var batch: MultiMesh = draw.multimesh
            var key: String = draw.get_meta("catalog", "")
            for i in batch.instance_count:
                var pos: Vector3 = (draw.global_transform * batch.get_instance_transform(i)).origin
                var foot := Vector2(pos.x, pos.z)
                expect(registry.has(foot) and not seen.has(foot), "unknown or doubled far tree " + str(foot))
                if not registry.has(foot):continue
                seen[foot] = true
                var row: Dictionary = registry[foot]
                var tile := Vector2i((foot / 10.).floor())
                expect(block == Vector2i((Vector2(tile)/5.).floor()), "tree in wrong cluster")
                expect(key == "%s_2_%d" % [row.species,int(row.variant)] and absf(pos.y-row.y)<.001,
                    "far tree identity changed")
    expect(seen.size() == rows.size(), "incomplete far registry")

# This reference calculation deliberately does not call StreamGrid. Check
# every anchor at each stop even when it should be outside the draw range.
func check_window(center: Vector2i, active: Dictionary):
    for foot: Vector2 in registry:
        var tile := Vector2i((foot/10.).floor())
        var block := (Vector2(tile)/5.).floor()
        var distance := (block * 5. + Vector2(2.5,2.5) - Vector2(center)).length()
        var d2 := (tile-center).length_squared()
        var level := 0 if d2 <= 2 else (1 if d2 <= 9 else 2)
        var row: Dictionary = registry[foot]
        if distance >= 39.:
            expect(not active.has(foot), "tree outside draw range")
        else:
            var expected := "%s_%d_%d" % [row.species,level,int(row.variant)]
            expect(active.get(foot, "") == expected, "window hole or wrong LOD " + str(foot))
        coverage += 1

func landscape(stage, layer) -> Dictionary:
    var ridges := layer.find_child("DistantSpurs", true, false) as Node3D
    var bounds: Rect2 = stage.data.bounds
    var stats := {"ridges":0, "falling":0, "settled":0}
    if ridges:
        for ridge: MeshInstance3D in ridges.get_children():
            var vertices = ridge.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            var inner := INF
            var outer := 0.
            for v in vertices:
                var p: Vector3 = ridge.global_transform * v
                var d := bounds.get_center().distance_to(Vector2(p.x,p.z))
                inner = minf(inner, d)
                outer = maxf(outer, d)
            var clearance := 0. if id == "d" else 300.
            expect(inner > bounds.size.length()*.5 + clearance and outer-inner > 100., "flat or intruding ridge")
            if id != "d":
                expect(outer + bounds.size.length()*.5 + 64. < root.get_camera_3d().far, "clipped ridge")
                expect(enabled(ridge.material_override, "snow") == (id in ["a","b"]), "wrong snow line")
            expect(vertices.size() == 896*17 and ridge.get_aabb().size.y > 60.
                and ridge.is_visible_in_tree() and ridge.material_override.shader.resource_path.ends_with("/ranges.gdshader"),
                "missing sculpted mountain layer")
            stats.ridges += 1
    expect(stats.ridges == 3, "missing three mountain ranges")
    var drift := layer.find_child("CherryDrift", true, false) as Node3D
    expect((drift != null) == (id in ["e", "f"]), "unexpected blossom host")
    if not drift:
        if id == "d":
            var original := false
            for draw in layer.find_children("*", "MeshInstance3D", true, false):
                if draw.material_override == layer.drift and draw.mesh.get_surface_count() > 0:
                    original = true
            expect(original, "original D petal batches lost")
        return stats
    var cherries := PackedVector2Array()
    for foot in registry:
        if registry[foot].species == "cherry":
            cherries.append(foot)
    var stray := 0
    for draw: MultiMeshInstance3D in drift.get_children():
        var mm := draw.multimesh
        expect(draw.material_override.shader.resource_path.ends_with("/petals.gdshader"), "wrong petal shader")
        var visible := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
        expect(draw.is_visible_in_tree() and visible == mm.instance_count, "hidden petal batch")
        for i in visible:
            var pos := (draw.global_transform * mm.get_instance_transform(i)).origin
            var seed := Vector2(pos.x,pos.z)
            var near := false
            for cherry in cherries:
                if seed.distance_squared_to(cherry) <= 3.801*3.801:
                    near = true
                    break
            if not near:
                stray += 1
            var key := "falling" if mm.get_instance_custom_data(i).b > .5 else "settled"
            stats[key] += 1
    expect(stray == 0 and stats.falling > 0 and stats.settled > 0, "missing petals or scatter away from cherries")
    return stats

func _initialize():
    _run.call_deferred()

func expect(ok: bool, message: String):
    if not ok:
        failures += 1
        if failures <= 12:
            push_error(id + ": " + message)

func enabled(mat: ShaderMaterial, param: String) -> bool:
    var value = mat.get_shader_parameter(param)
    if value == null:
        value = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), param)
    return value == true

func mask_matches(tex: Texture2D, path: String, mip: bool) -> bool:
    if not tex or not ResourceLoader.exists(path):
        return false
    var source: Image = load(path)
    var live := tex.get_image()
    return live and live.get_size() == source.get_size() and (not mip or live.has_mipmaps()) \
        and live.get_format() == source.get_format() and live.get_data() == source.get_data()

func surfaces(stage, layer):
    expect(root.msaa_3d == Viewport.MSAA_4X and root.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED
        and not root.use_taa and is_equal_approx(root.scaling_3d_scale, 1.0), "unexpected viewport AA or scale")
    if id == "d":
        expect(layer.active_style == "light" and layer.ink_layer and layer.eco_layer, "wrong default D style")
        expect(layer.brush_index == 0 and not layer.brush_layer.visible, "screen brush enabled")
    for surface in stage.piece("ground").get_node("Skin").find_children("*", "MeshInstance3D", true, false):
        var mat = surface.material_override
        if mat is ShaderMaterial and mat.shader.resource_path.get_file() in ["hills.gdshader", "pigment.gdshader"]:
            land = mat
            break
    expect(land != null, "no terrain material")
    if land == null:
        return
    var contact := "res://art/%s/contact.res" % id
    var wash := "res://art/d/site/wash.res" if id == "d" else "res://art/%s/wash.res" % id
    expect(mask_matches(land.get_shader_parameter("root_mask"), contact, true), "contact mask missing or foreign")
    expect(mask_matches(land.get_shader_parameter("wash_field"), wash, false), "wash missing or foreign")
    for param in ["chae_exposure_enabled", "chae_verge_enabled"]:
        expect(enabled(land, param), "terrain default missing: " + param)
    var paper: Texture2D = land.get_shader_parameter("paper")
    expect(paper != null and paper.get_image().has_mipmaps(), "terrain paper mip chain missing")

func meadow(mat: ShaderMaterial):
    if checked_grass.has(mat):
        return
    checked_grass[mat] = true
    var shader := mat.shader
    expect(shader.resource_path.ends_with("/herbs.gdshader") and "look_grass = 4" in shader.code,
        "fine grass contrast control missing")
    expect(enabled(mat, "chae_exposure_enabled"), "grass exposure disabled")
    var site: Texture2D = mat.get_shader_parameter("site")
    var resource := "paths" if id == "d" else "wash_field"
    var bounds := "path_bounds" if id == "d" else "bounds"
    expect(site != null and site == land.get_shader_parameter(resource), "foreign grass exposure texture")
    var area = mat.get_shader_parameter("site_bounds")
    if area == null:
        area = RenderingServer.shader_get_parameter_default(shader.get_rid(), "site_bounds")
    expect(area == land.get_shader_parameter(bounds), "wrong grass exposure coordinates")

func check_mesh(mesh: Mesh, key: String, species: String):
    if checked_meshes.has(key):
        expect(checked_meshes[key] == mesh, "mesh changed on return: " + key)
        return
    checked_meshes[key] = mesh
    var source := "res://art/d/birch/" if species == "birch" else "res://art/shared/plants/"
    var expected: Mesh = load(source + key + ".res")
    var bare := species == "birch" and id in ["a", "b", "c"]
    expect(mesh.get_surface_count() == (1 if bare else expected.get_surface_count()), "missing surface: " + key)
    var crown := false
    for i in mesh.get_surface_count():
        var points = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        var reference = expected.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        expect(points == reference, "geometry differs from catalogue: " + key)
        var material: ShaderMaterial = mesh.surface_get_material(i)
        var shader := material.shader
        if shader.resource_path.get_file() in ["leaves.gdshader", "grove.gdshader", "birch.gdshader"]:
            crown = true
            expect("look_crown = 2" in shader.code, "unfiltered crown: " + key)
            if species != "birch":
                expect("look_edge = 2" in shader.code and "fwidth(" in shader.code, "leaf edge filter missing: " + key)
            if shader.resource_path.ends_with("/leaves.gdshader"):
                var atlas: Texture2D = material.get_shader_parameter("sprays")
                expect(atlas != null and atlas.get_image().has_mipmaps(), "leaf mips missing: " + key)
    expect(bare or crown, "no crown material: " + key)

func snapshot(layer, wanted: Dictionary, level: int, step: int, poses: Dictionary, center: Vector2i):
    var found := {}
    var active := {}
    for draw in layer.find_children("*", "MultiMeshInstance3D", true, false):
        if not draw.is_visible_in_tree():
            continue
        var batch: MultiMesh = draw.multimesh
        var key: String = draw.get_meta("catalog", "")
        var species := key.get_slice("_", 0)
        if species == "grass" and land:
            meadow(batch.mesh.surface_get_material(0))
        if species not in ["pine","cherry","birch","zelkova","hornbeam","oak","willow","maple","gold"]:
            continue
        var streamed: bool = draw.get_parent().has_meta("lod")
        if streamed:
            check_draw(draw)
        var n := batch.instance_count if batch.visible_instance_count < 0 else batch.visible_instance_count
        for i in n:
            var pose: Transform3D = draw.global_transform * batch.get_instance_transform(i)
            var foot := Vector2(pose.origin.x, pose.origin.z)
            if streamed:
                expect(registry.has(foot), "unregistered tree in streamed tile " + str(foot))
            if registry.has(foot):
                expect(not active.has(foot), "overlapping window batches at " + str(foot))
                active[foot] = key
            if not wanted.has(foot):
                continue
            expect(not found.has(foot), "two visible tree batches at " + str(foot))
            found[foot] = true
            var row: Dictionary = wanted[foot]
            var model := "%s_%d_%d" % [row.species, level, int(row.variant)]
            expect(key == model, "expected %s at %s, got %s" % [model, foot, key])
            expect(draw.get_parent().has_meta("lod") == (step != 14), "wrong far block ownership: " + key)
            check_mesh(batch.mesh, model, row.species)
            var custom := batch.get_instance_custom_data(i)
            var tag := custom.a
            var fit := level < 2 and species in ["pine", "zelkova", "cherry", "oak", "gold", "maple"]
            expect((custom.b > .5) == fit, "wrong terrain root correction: " + model)
            var expected: Array = [1., .25, .625] if id == "d" else [0., .31, .62]
            expect(absf(tag - expected[int(row.profile)]) < .005, "wrong crown profile: " + model)
            if not poses.has(foot):
                poses[foot] = pose
            expect(poses[foot] == pose and absf(pose.origin.y - row.y) < .001, "tree moved: " + model)
            checks += 1
    expect(layer.last == center, "window missed the target player cell")
    check_window(center, active)
    expect(found.size() == wanted.size(), "LOD %d at %d cells: %d / %d roots" % [level, step, found.size(), wanted.size()])

func _run():
    var args := OS.get_cmdline_user_args()
    id = args[0]
    var recipe = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
    var stands: Array = recipe.plan
    if change_scene_to_file("res://maps/" + id + ".tscn") != OK:
        quit(2)
        return
    await scene_changed
    var stage = current_scene
    if not stage.snapshot().playable:
        await stage.playable
    for tick in 4:
        await physics_frame
    var layer = stage.piece("ground").get_node("Skin/" + ("Dressing" if id == "d" else "SeasonStudy"))
    surfaces(stage, layer)
    register_blocks(layer, recipe.ground)
    var scenery := landscape(stage, layer)
    var total := 0
    var species := {}
    for stand in stands:
        var cell := Vector2(stand.cell[0], stand.cell[1])
        var wanted := {}
        for row in stand.roots:
            wanted[Vector2(row.x, row.z)] = row
            species[row.species] = true
        total += wanted.size()
        var poses := {}
        for i in STEPS.size():
            var center: Vector2 = cell + Vector2.LEFT * STEPS[i] * signf(cell.x if cell.x else 1.)
            var at := (center + Vector2.ONE * .5) * 10.
            stage.player.global_position = Vector3(at.x, stage.ground.height(at.x, at.y), at.y)
            layer._process(0.)
            snapshot(layer, wanted, LEVELS[i], STEPS[i], poses, Vector2i(center))
    expect(not checked_grass.is_empty(), "no live grass material")
    print("PARITY ", JSON.stringify({"map":id, "roots":total, "checks":checks, "species":species.keys(),
        "registered":registry.size(), "coverage":coverage,
        "meshes":checked_meshes.size(), "meadow":checked_grass.size(), "landscape":scenery, "failures":failures}))
    quit(1 if failures else 0)
