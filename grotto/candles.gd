extends Node3D
## 기도굴 뒷벽 밑의 촛불. 낮은 돌 위에 세 자루가 서며 판정은 없다. 원점은 굴의 원점이고 뒷벽은 +z 1.5 m에 있다.
##
## 1스테이지에서는 firstlight.gd가 여기 달린 등을 찾아 굴 안과 입구 앞에 불빛을 칠한다. 등에 적은 den(굴의 자리와
## 방위)으로 입구만큼만 새게 한다. 한낮의 붓은 등불을 볕으로 받아들이므로 나머지 맵에는 등을 달지 않는다.

const Ink = preload("res://art/shared/season/ink.gd")
const SHELF = preload("res://art/d/stone/slab_1.res")
const STONE = preload("res://art/d/stone/stone.tres")
const DEEP := 1.34  # 굴 안에서 돌이 놓인 깊이(m). 걸어 들어가는 자리는 1.1 m에서 끝난다
const STICKS := [Vector3(-0.21, 0.15, 0.02), Vector3(0.02, 0.23, 0.07), Vector3(0.20, 0.10, -0.03)]  # x, 키, z

# 심지 위의 불꽃과 그 둘레의 옅은 빛. 늘 보는 쪽을 향하고, 저마다 다르게 흔들린다. 글로 만든 셰이더라 계절이 돌리지 않는다.
const FLAME := """shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
varying float own;
void vertex(){
	vec3 at=MODEL_MATRIX[3].xyz;
	own=fract(at.x*3.7+at.z*5.1)*6.283;
	vec3 to=CAMERA_POSITION_WORLD-at;
	vec3 right=normalize(vec3(to.z,0.,-to.x)+vec3(.00001,0.,0.));
	vec3 up=mix(vec3(0.,1.,0.),normalize(cross(normalize(to),right)),.35);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(at+right*VERTEX.x+up*VERTEX.y,1.);
}
void fragment(){
	vec2 p=(UV-.5)*vec2(1.,-1.)*SPAN;
	float gust=.6*sin(TIME*2.1+own)+.4*sin(TIME*5.7+2.3*own);
	float up=clamp(p.y/.105,0.,1.);
	p.x+=.012*gust*up*up;
	float wide=.0175*sin(3.1416*pow(up,.62))*(1.-.25*up)+.0006;
	float body=(1.-smoothstep(.55,1.,abs(p.x)/wide))*step(0.,p.y)*step(p.y,.105);
	float heart=body*(1.-smoothstep(.10,.75,up))*(1.-smoothstep(.0,.8,abs(p.x)/wide));
	float r=length(p-vec2(0.,.045))/(.5*SPAN);
	float halo=pow(max(1.-r,0.),3.)*(.30+.035*gust);
	ALBEDO=vec3(1.,.56,.20)*body+vec3(.35,.42,.38)*heart+vec3(1.,.50,.19)*halo;
}
"""
const SPAN := 0.92  # 불꽃 한 장의 폭(m). 거의 다 옅은 빛이다

static var _flame: Shader


## night: firstlight가 불빛을 칠하는 맵. den: 굴의 자리와 방위(라디안)
static func light(den: Vector4, floor_y: float, night: bool) -> Node3D:
	var group := new()
	group.name = "Candles"
	group.position = Vector3(0.0, floor_y, DEEP)
	group._stand()
	if night:
		var lamp := OmniLight3D.new()
		lamp.omni_range = 6.0
		lamp.light_energy = 0.7
		lamp.light_specular = 0.0
		lamp.position = Vector3(0.0, 0.75, -0.42)
		lamp.set_meta(&"den", den)
		group.add_child(lamp)
	return group


func _stand() -> void:
	var shelf := MeshInstance3D.new()
	shelf.mesh = SHELF
	var box := SHELF.get_aabb()
	shelf.scale = Vector3(0.86, 0.30, 0.38) / box.size
	shelf.position = -box.get_center() * shelf.scale + Vector3(0.0, 0.03, 0.0)
	var stone := STONE.duplicate() as ShaderMaterial
	Ink.new().back(stone)
	shelf.material_override = stone
	shelf.set_meta(&"indoors", true)
	add_child(shelf)
	if not _flame:
		_flame = Shader.new()
		_flame.code = FLAME.replace("SPAN", str(SPAN))
	var glow := ShaderMaterial.new()
	glow.shader = _flame
	var card := QuadMesh.new()
	card.size = Vector2(SPAN, SPAN)
	var wax := MeshInstance3D.new()
	wax.name = "Wax"
	wax.mesh = _sticks()
	var tallow := StandardMaterial3D.new()
	tallow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tallow.vertex_color_use_as_albedo = true
	tallow.vertex_color_is_srgb = true
	tallow.disable_fog = true
	wax.material_override = tallow
	add_child(wax)
	for stick: Vector3 in STICKS:
		var fire := MeshInstance3D.new()
		fire.name = "Flame%d" % (get_child_count() - 1)
		fire.mesh = card
		fire.material_override = glow
		fire.extra_cull_margin = SPAN * 0.5
		fire.position = Vector3(stick.x, 0.18 + stick.y + 0.012, stick.z)
		add_child(fire)
	for part: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 70.0


# 세 자루를 한 그물로 짓는다. 불에 가까운 윗동이 환하고 밑동은 굳은 촛농으로 퍼진다.
static func _sticks() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 9
	var n := 0
	for stick: Vector3 in STICKS:
		var rings := [
			Vector2(0.050, 0.0), Vector2(0.034, 0.018), Vector2(0.027, 0.05),
			Vector2(0.026, stick.y - 0.006), Vector2(0.021, stick.y), Vector2(0.0, stick.y - 0.004),
		]
		for ring: Vector2 in rings:
			var warm := smoothstep(0.0, 1.0, ring.y / stick.y)
			for i in SIDES:
				var way := Vector2.from_angle(TAU * i / SIDES)
				st.set_color(Color(0.55, 0.43, 0.36).lerp(Color(1.0, 0.87, 0.62), warm))
				st.add_vertex(Vector3(stick.x + way.x * ring.x, 0.18 + ring.y, stick.z + way.y * ring.x))
		for r in rings.size() - 1:
			for i in SIDES:
				var a := n + r * SIDES + i
				var b := n + r * SIDES + (i + 1) % SIDES
				for k: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					st.add_index(k)
		n += rings.size() * SIDES
	return st.commit()
