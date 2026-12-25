extends Node
## Neutral gray view for level inspection, on by default. Only paint and light change: meshes,
## colliders, placement, points and saves stay as main.gd built them. `-- --proxies` skips all of it.
## Light to dark: climbing ledges, road, buildings, levelled floors, reeds, open ground, rock and
## slopes too steep to stand on, trees. Water is flat blue. The player, markers and HUD keep their
## own colour.

const Dressing := preload("res://stage/dressing.gd")

# All grays are sRGB. Compatibility expects ALBEDO in sRGB and linearises it itself, so the shaders
# below convert only where OUTPUT_IS_SRGB is false.
const LEDGE := 0.84
const ROAD := 0.75
const GROUND := 0.56
const TONES := {  # kind in looks.gd -> gray
	house = 0.68, pavilion = 0.68, cairn = 0.68, reed = 0.62, tuft = 0.52, rock = 0.44, chip = 0.44,
	shrub = 0.38, pine = 0.34, leaf = 0.34, belt = 0.34,
}

# UV.x: metres to the path edge, negative on the path. COLOR.a: levelled floor, 0.55 in a fight and
# 0.8 in a yard, half that at the authored rim. UV2.x: baked shade, a linear factor.
const GROUND_CODE := "
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 tone; // rock, open ground, road
uniform float footing; // up-normal of the steepest slope the player stands on
uniform float bare_rock; // 1 on a climbing ledge, which takes only half the baked shade
varying float up;
void vertex() { up = normalize(MODEL_NORMAL_MATRIX * NORMAL).y; }
void fragment() {
	float trail = 1.0 - smoothstep(-0.2, 0.2, UV.x);
	float level = 0.5 * smoothstep(0.24, 0.31, COLOR.a);
	float steep = max(1.0 - smoothstep(footing - 0.03, footing, up), bare_rock);
	float gray = mix(mix(tone.y, tone.z, max(trail, level)), tone.x, steep);
	gray *= sqrt(mix(UV2.x, 1.0, 0.5 * bare_rock));
	ALBEDO = vec3(OUTPUT_IS_SRGB ? gray : pow(gray, 2.2));
}
"
const CLAY_CODE := "
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;
uniform float tone;
void fragment() {
	//FADE
	ALBEDO = vec3(OUTPUT_IS_SRGB ? tone : pow(tone, 2.2));
}
"

var _clays := {}  # [tone, code] -> material


func _ready() -> void:
	# Deferred, so art put on at Main's `ready` (docs/replacement.md) is there first and stays.
	if not OS.get_cmdline_user_args().has("--proxies"):
		get_parent().ready.connect(_apply, CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _apply() -> void:
	var main := get_parent()
	var soil := _clay(Vector3(TONES.rock, GROUND, ROAD), GROUND_CODE)
	soil.set_shader_parameter("footing", cos(main.player.floor_max_angle))
	var shelf := soil.duplicate() as ShaderMaterial
	shelf.set_shader_parameter("tone", Vector3.ONE * LEDGE)
	shelf.set_shader_parameter("bare_rock", 1.0)
	for tile: MeshInstance3D in main.terrain.find_children("*", "MeshInstance3D", false, false):
		var old := tile.mesh.surface_get_material(0) as ShaderMaterial
		tile.material_override = shelf if old.get_shader_parameter("bare_rock") == 1.0 else soil
	for kind: String in TONES:
		main.dressing.looks.repaint(kind, _clay_for.bind(TONES[kind]))
	# Gate, caves, summit crown and yard pieces have no kind. They stand in as stone. Anything not in
	# the build paint stays: art, and the glow in a prayer cave.
	for landmark: MeshInstance3D in main.dressing.find_children("*", "MeshInstance3D", false, false):
		var paint := landmark.material_override as ShaderMaterial
		if paint != null and paint.shader.code == Dressing.SOLID_CODE:
			landmark.material_override = _clay(TONES.rock, CLAY_CODE)
	for sheet: MeshInstance3D in main.dressing.get_node("Water").get_children():
		for part: String in ["shallow", "deep", "foam"]:
			sheet.material_override.set_shader_parameter(part, Color(0.36, 0.55, 0.68))
	_clear_sky(main.dressing.get_node("Backdrop"))


func _clear_sky(backdrop: Node3D) -> void:
	backdrop.get_node("Paper").queue_free()
	backdrop.get_node("Mist").hide()
	backdrop.get_node("Skirt").material_override = _clay(GROUND, CLAY_CODE)
	var flat := CLAY_CODE.replace("diffuse_lambert", "unshaded").replace("cull_back", "cull_disabled")
	backdrop.get_node("Ridges").material_override = _clay(0.36, flat)
	for light: DirectionalLight3D in backdrop.find_children("*", "DirectionalLight3D", false, false):
		light.light_color = Color.WHITE * light.light_color.get_luminance()
	var env: Environment = backdrop.find_children("*", "WorldEnvironment", false, false)[0].environment
	env.background_mode = Environment.BG_COLOR
	env.sky = null  # Compatibility keeps drawing a sky that is set, even under BG_COLOR
	env.background_color = Color(0.88, 0.88, 0.88)
	env.ambient_light_color = Color.WHITE * env.ambient_light_color.get_luminance()
	# Mostly even light: shade never nears black, and a ledge's shaded underside stays lighter than
	# the sunlit wall around it.
	env.ambient_light_energy = 1.0
	backdrop.get_node("Sun").light_energy = 0.19
	# Haze runs past the last ridge band, so each layer of distance is a step lighter.
	env.fog_light_color = Color(0.8, 0.8, 0.8)
	env.fog_depth_end = 2600.0
	env.fog_depth_curve = 0.6
	env.fog_density = 0.85


## Clay for a placeholder built with `old`, null if it had no override.
func _clay_for(old: Material, tone: float) -> ShaderMaterial:
	var was: String = old.shader.code if old is ShaderMaterial else ""
	var code := CLAY_CODE
	if was.contains("discard"):  # near props still dissolve in front of the camera
		code = code.replace("//FADE", Dressing.FADE_CODE)
	if was.contains("cull_disabled"):  # blades still show both sides
		code = code.replace("cull_back", "cull_disabled")
	return _clay(tone, code)


func _clay(tone: Variant, code: String) -> ShaderMaterial:
	if not _clays.has([tone, code]):
		var clay := ShaderMaterial.new()
		clay.shader = Shader.new()
		clay.shader.code = code
		clay.set_shader_parameter("tone", tone)
		_clays[[tone, code]] = clay
	return _clays[[tone, code]]
