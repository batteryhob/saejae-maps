extends "res://art/shared/season/turn.gd"
## 5스테이지(M–O)의 한겨울. 한낮의 땅, 나무, 풀, 돌, 하늘을 그대로 쓰고 눈에 되비친 빛, 쌓인 눈, 얼음을 더한다.
## 눈은 한 줄로 깊어진다. M의 들머리가 가장 얕고, 오를수록 또 관문을 넘을 때마다 깊어져 O의 마루가 가장 깊다(level).
## 얼음은 그림이다. 언 개울은 맵이 정한 걷는 바닥(stream)에, 빙벽은 맵이 정한 붙을 수 없는 면(slick)에만 선다.
## 지형, 충돌, 물 계획은 읽기만 한다. 솟은 눈도 그림이라 발은 늘 원래 땅을 딛는다. M의 언 개울은 수계가 아니다(docs/winter/m.md).

const Ground := preload("res://src/geo/ground.gd")
const RIMS := 32  # light.gdshaderinc의 rim
const BANK := 2.0  # 얼음이 둑의 눈으로 풀리는 거리(m)
const TREAD := 0.78  # 눈길. 한겨울에는 밟힌 눈이 남고 젖은 흙은 가운데 한 줄만 끊어져 비친다
# 맵의 들머리와 마루의 높이(m), 그 두 곳의 적설 단계. 관문을 넘으면 앞 맵의 마루보다 한 걸음 더 깊다.
const RISE := {"m": Vector2(5, 189), "n": Vector2(12, 254), "o": Vector2(5, 288)}
const SNOW := {"m": Vector2(0.12, 0.38), "n": Vector2(0.42, 0.70), "o": Vector2(0.76, 1.0)}
const LEE := 0.10  # 바람을 등진 골에 더 쌓이고 마루에서 깎이는 단계
const BLOW := Vector2(0.904, 0.427)  # 바람이 가는 쪽. heap.gdshaderinc의 STILL_WIND와 같다
const PLOT := 2  # 눈이 솟을 자리를 재는 칸(m). 땅의 그물(1.5 m)보다 잘 필요가 없다
const DEN := Vector2(2.4, 2.4)  # 기도굴의 가운데에서 안벽까지(m)

var _map := ""
var _air: Environment
var _clouds: Array[ShaderMaterial] = []  # 하늘과 먼 산
var _snow_surfaces: Array[ShaderMaterial] = []  # 눈이 쌓이는 땅과 그 먹선


## 그 높이의 적설 단계 0~1. 땅, 나무, 돌, 날리는 눈이 함께 쓴다.
static func level(map: String, y: float) -> float:
	var span: Vector2 = RISE[map]
	return lerpf(SNOW[map].x, SNOW[map].y, smoothstep(span.x, span.y, y))


## 그 단계에 하늘을 덮는 눈구름의 몫. M의 들머리는 맑고, N의 마루에서 닫히기 시작해 O에서는 온통 덮인다.
static func cloud(at: float) -> float:
	return clampf(1.05 * at, 0.10, 0.94)


func _init() -> void:
	super("res://art/shared/season/frost/")


# 셰이더를 가르는 글. 앞의 것부터 찾는다. 없으면 잎 진 나무와 떨기로 본다.
const KINDS := [
	["#define SS_PILE", "STILL_LINK"],  # 이미 빚은 눈 표면에 나뭇가지용 눈꽃을 덧칠하지 않는다.
	["uniform sampler2D root_mask", "STILL_LAND"],
	["meadow.gdshaderinc", "STILL_TURF"],
	["uniform int pigment", "STILL_LINK"],  # 여기부터 셋은 지은 것이다. 지붕의 눈은 built.gd가 얹고 처마 밑과 굴 안에는 날리지 않는다
	["uniform float lip;", "STILL_LINK"],
	["float vein = ", "STILL_LINK"],
	["sansu_bark.gdshaderinc", "STILL_BARK"],
	["lid=mix(lid,shelf", "STILL_PINE"],
	["varying vec3 local_point;", "STILL_STONE"],
	["uniform vec4 span;", "STILL_LINK"],
]


func _kind(code: String) -> String:
	for row: Array in KINDS:
		if code.contains(row[0]):
			return "#define %s\n" % row[1]
	return ""


## 한낮의 셰이더에 눈의 두께를 끼운다. 원래 글은 고치지 않는다. 앞뒤 글이 바뀌어 끼울 자리를 잃으면 소리 내어 알린다.
func _finish(code: String) -> String:
	for row: Array in GRAFTS.get(_kind(code).get_slice(" ", 1).strip_edges(), []):
		if not code.contains(row[0]):
			push_error("frost: 눈을 얹을 자리가 없다: " + row[0])
			continue
		code = code.replace(row[0], row[1])
	return code


const GRAFTS := {
	"STILL_LAND": [
		# 그물을 들어 올린다. 가파른 자리에는 눈이 앉지 못한다
		["    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);\n", """    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    still_up=0.;
    if(!wall){
        still_up=still_heap(world_p.xz,bounds)*smoothstep(.70,.88,world_n.y)*still_part(world_p,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
        VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(0.,still_up,0.);
        world_p.y+=still_up;
    }
"""],
		["    vec3 n=normalize(world_n);\n", """    vec3 n=normalize(world_n);
    float still_deep=still_level(p);
    if(!wall)n=still_tilt(n,p,length(VERTEX));
"""],
		["float deposit=thaw+pool+", "float deposit=thaw+still_more(still_deep)+pool+"],
		["        float left=smoothstep(.455,.585,deposit+.17);\n", """        float left=smoothstep(.455,.585,deposit+.17);
        mud*=1.-smoothstep(.30,.80,still_deep);
"""],
		# 걸을 수 없는 비탈(40도)은 눈이 흘러내려 바위의 결이 드러난다. 디딜 자리와 미끄러질 자리가 갈린다
		["        snow=cold*smoothstep(.24,.60,up)*max(left,fleck)*(1.-.92*mud);\n", """        snow=cold*smoothstep(.24,.60,up)*max(left,fleck)*(1.-.92*mud);
        snow*=still_shed(p,px,py,normalize(world_n),d);
"""],
		["    if(lay>0.)summer_bank(", """    still_drift(p,px,py,n,d,still_deep,snow,path,soil,vec4(wash,stroke,fibre,mass),lit,shade);
    if(lay>0.)summer_bank("""],
	],
	"STILL_PINE": [
		["cover=smoothstep(.290,.345,lid)*", "lid+=still_load(world_p,mass,-.075,.150);\n        cover=smoothstep(.290,.345,lid)*"],
		["col=mix(col,cap*(1.-.13*near_mark*gap),cover);", "col=mix(col,still_lip(cap,smoothstep(.300,.470,lid),still_level(world_p))*(1.-.13*near_mark*gap),cover);"],
		["cover=plate*smoothstep(.100,.122,COLOR.a+.010*wash);", "cover=plate*smoothstep(.100,.122,COLOR.a+.010*wash+still_load(world_p,mass,-.018,.052));"],
	],
	"STILL_STONE": [
		# 돌의 그물은 모두 폭이 1 m라 배율이 곧 크기다. 작은 돌은 제 몸만큼만 인다
		["void vertex(){\n", """varying float still_crest;
void vertex(){
    vec3 still_top=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    still_crest=smoothstep(.10,.80,still_top.y);
    float still_wide=length(MODEL_MATRIX[0].xyz);
    VERTEX+=still_raise(still_top,MODEL_MATRIX,min(.24*still_wide,mix(.02,.24,still_level(MODEL_MATRIX[3].xyz))));
"""],
		["cover=smoothstep(.30,.48,.60*n.y+.40*plane.y+.20*wide);", "float still_in=.60*n.y+.40*plane.y+.20*wide+still_load(wp,n,-.13,.24)+.30*still_crest*still_level(wp);\n        cover=smoothstep(.30,.48,still_in);"],
		["surface=mix(rock,cap,cover);", "surface=mix(rock,still_lip(cap,smoothstep(.34,.62,still_in),still_level(wp)),cover);"],
	],
}


## 하늘. 맑은 겨울 하늘 위로 눈구름을 단계만큼 덮는다. 오르는 동안의 몫은 flurry.gd가 cover로 고친다.
func air(sky: Node) -> void:
	for node: Node in sky.get_children():
		if node is WorldEnvironment:
			var env: Environment = node.environment
			var paint: ShaderMaterial = env.sky.sky_material
			paint.shader = _over(paint.shader, "sky", "void sky(){", "    COLOR = col")
			paint.set_shader_parameter("still", 1.0)
			_clouds.append(paint)
			_air = env
	cover(cloud(SNOW[_map].x))


func cover(storm: float) -> void:
	for paint in _clouds:
		paint.set_shader_parameter("storm", storm)
	_air.fog_light_color = Color(0.80, 0.86, 0.92).lerp(Color(0.88, 0.91, 0.94), storm)


## 먼 산은 눈구름에 묻히고, 솟은 땅을 먹선이 따라간다.
func ranges(host: Node) -> void:
	for ridge: MeshInstance3D in host.get_node("DistantSpurs").get_children():
		var paint: ShaderMaterial = ridge.material_override
		paint.shader = _over(paint.shader, "ranges", "void fragment(){", "\tALBEDO=col;")
		paint.set_shader_parameter("still", 1.0)
		_clouds.append(paint)
	cover(cloud(SNOW[_map].x))
	_raise_line(host)


## 하늘과 먼 산의 셰이더에 storm.gdshaderinc의 한 줄을 끼운다. 색을 내보내는 줄 바로 앞이다.
func _over(day: Shader, kind: String, start: String, out: String) -> Shader:
	var path := home + "turned/" + day.resource_path.trim_prefix("res://")
	if _made.has(path):
		return _made[path]
	if not day.code.contains(start) or not day.code.contains(out):
		push_error("frost: %s에 눈구름을 얹을 자리가 없다" % day.resource_path)
		return day
	var call := "    col=still_%s(col,%s);\n" % [kind, "d,y" if kind == "sky" else "d"]
	var copy := Shader.new()
	copy.resource_path = path
	copy.code = day.code.replace(start, '#include "%sstorm.gdshaderinc"\n\n%s' % [home, start]).replace(out, call + out)
	_made[path] = copy
	return copy


## 땅의 먹선도 솟은 눈의 등을 따라간다. 벽과 바위의 먹선은 그대로다.
func _raise_line(host: Node) -> void:
	var ink: ShaderMaterial = null
	for surface: Node in host.get_parent().get_node("Surface").get_children():
		var line := surface.get_node_or_null("Meok") as MeshInstance3D
		if line == null:
			continue
		if ink == null:
			ink = (line.material_override as ShaderMaterial).duplicate()
			ink.shader = _lift(ink.shader)
			_snow_surfaces.append(ink)
			for key: String in ["bounds", "drift", "vale", "vale_bounds"]:
				ink.set_shader_parameter(key, host.land.get_shader_parameter(key))
		line.material_override = ink


## 발밑의 눈과 먹선을 같은 위치에서 함께 내린다.
func follow(at: Vector3) -> void:
	var feet := Vector2(at.x, at.z)
	for surface in _snow_surfaces:
		surface.set_shader_parameter("snow_feet", feet)


func _lift(flat: Shader) -> Shader:
	var path := home + "turned/" + flat.resource_path.trim_prefix("res://")
	if _made.has(path):
		return _made[path]
	var seat := "    vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);\n"
	if not flat.code.contains(BRUSH) or not flat.code.contains(seat):
		push_error("frost: 땅의 먹선을 들어 올릴 자리가 없다")
		return flat
	var copy := Shader.new()
	copy.resource_path = path
	copy.code = flat.code.replace(BRUSH, BRUSH + '\nuniform vec4 bounds;\n#define STILL_GROUND\n#include "%sheap.gdshaderinc"' % home) \
			.replace(seat, seat + "    at.y+=still_heap(at.xz,bounds)*smoothstep(.70,.88,n.y)*still_part(at,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);\n")
	_made[path] = copy
	return copy


## 골 지도의 B에 2를 얹어 적설 단계를 적는다. 1을 넘는 몫은 이미 한겨울의 뜻이라 다른 붓은 달라지지 않는다.
## 재질마다 같은 텍스처를 나눠 쓰므로 새로 만들지 않고 그 자리에서 고친다.
func _settle(land: ShaderMaterial, ground) -> void:
	var chart: ImageTexture = land.get_shader_parameter("vale")
	var frame: Vector4 = land.get_shader_parameter("vale_bounds")
	var image := chart.get_image()
	var step := Vector2(frame.z / image.get_width(), frame.w / image.get_height())
	for z in image.get_height():
		for x in image.get_width():
			var p := Vector2(frame.x, frame.y) + (Vector2(x, z) + Vector2.ONE * 0.5) * step
			var y: float = ground.height(p.x, p.y)
			var from := p - BLOW * step.x
			var lee := clampf((ground.height(from.x, from.y) - y) / step.x, -1.0, 1.0)
			var c := image.get_pixel(x, z)
			c.b = 2.0 + clampf(level(_map, y) + LEE * lee, 0.02, 1.0)
			image.set_pixel(x, z, c)
	chart.update(image)


## 눈이 솟아도 되는 자리. 길, 싸움터, 지물, 벽 앞, 언 개울, 굴 안은 비우고 가장자리는 둑처럼 오른다.
func _plot(mask: Image, stage) -> ImageTexture:
	var size := mask.get_size() / PLOT
	var plan := mask.duplicate() as Image
	plan.resize(size.x, size.y, Image.INTERPOLATE_TRILINEAR)
	var wide := plan.duplicate() as Image
	wide.resize(size.x / 2, size.y / 2, Image.INTERPOLATE_TRILINEAR)
	wide.resize(size.x, size.y, Image.INTERPOLATE_CUBIC)
	plan.convert(Image.FORMAT_RGBA8)
	wide.convert(Image.FORMAT_RGBA8)
	var way := plan.get_data()
	var shut := wide.get_data()
	var out := PackedByteArray()
	out.resize(size.x * size.y)
	for z in size.y:
		for x in size.x:
			var i := z * size.x + x
			var edge := mini(mini(x, z), mini(size.x - 1 - x, size.y - 1 - z)) * PLOT
			if edge < 3:
				continue  # 맵 밖의 산과 이어지는 솔기는 들지 않는다
			var open := 1.0 - smoothstep(0.05, 0.52, shut[i * 4 + 2] / 255.0)
			var bank := 1.0 - smoothstep(0.02, 0.44, way[i * 4] / 255.0)
			out[i] = int(255.0 * open * bank * smoothstep(3.0, 11.0, float(edge)))
	# 굴 안은 지붕 밑이다. 격자가 성겨서 벽 너머까지 비워야 안쪽 돌바닥이 눈에 덮이지 않는다
	for row: Dictionary in stage.data.solids:
		if row.kind != "cave":
			continue
		for at: Array in row.at:
			var den := Transform2D(-deg_to_rad(at[3]), Vector2(at[0], at[2]) - stage.data.bounds.position)
			var near := Rect2i(Vector2i(den.origin) / PLOT - Vector2i.ONE * 5, Vector2i.ONE * 11).intersection(Rect2i(Vector2i.ZERO, size))
			for z in range(near.position.y, near.end.y):
				for x in range(near.position.x, near.end.x):
					var q := ((Vector2(x, z) + Vector2.ONE * 0.5) * PLOT * den).abs() - DEN
					out[z * size.x + x] = int(out[z * size.x + x] * smoothstep(3.0, 5.0, q.max(Vector2.ZERO).length()))
	return ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, out))


## 땅과 벽의 재질. mask는 풀을 심는 데에도 쓰므로 사본의 밝기만 낮춘다.
func lay(land: ShaderMaterial, mask: Image, stage) -> void:
	_map = stage.data.map
	_settle(land, stage.ground)
	land.shader = relight(land.shader)
	_snow_surfaces.append(land)
	land.set_shader_parameter("drift", _plot(mask, stage))
	var walk := mask.duplicate() as Image
	walk.adjust_bcs(TREAD, 1.0, 1.0)
	land.set_shader_parameter("paths", ImageTexture.create_from_image(walk))
	var beds := []
	for row: Dictionary in stage.data.floors:
		if row.kind == "stream":
			beds.append(row)
	if beds.is_empty():
		return
	var bounds: Rect2 = stage.data.bounds
	land.set_shader_parameter("ice", ImageTexture.create_from_image(_rink(beds, bounds, mask)))
	land.set_shader_parameter("ice_bounds", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))


## 언 개울의 자리와 물길 좌표. 1 m 격자다. 길이 건너는 데는 밟힌 눈에 내준다.
func _rink(beds: Array, bounds: Rect2, mask: Image) -> Image:
	var w := int(bounds.size.x)
	var h := int(bounds.size.y)
	var image := Image.create(w, h, false, Image.FORMAT_RGBAH)
	for bed: Dictionary in beds:
		var rows := Ground.trace(bed.pts, 2.0)
		for i in range(1, rows.size()):
			var a := rows[i - 1]
			var b := rows[i]
			var from := Vector2(a[0], a[2])
			var to := Vector2(b[0], b[2])
			var way := (to - from).normalized()
			var reach := maxf(maxf(a[4], a[5]), maxf(b[4], b[5])) + BANK + 2.0
			var lo := Vector2i((from.min(to) - bounds.position - Vector2.ONE * reach).floor()).clamp(Vector2i.ZERO, Vector2i(w, h))
			var hi := Vector2i((from.max(to) - bounds.position + Vector2.ONE * reach).ceil()).clamp(Vector2i.ZERO, Vector2i(w, h))
			for z in range(lo.y, hi.y):
				for x in range(lo.x, hi.x):
					var p := bounds.position + Vector2(x + 0.5, z + 0.5)
					var t := clampf((p - from).dot(to - from) / from.distance_squared_to(to), 0.0, 1.0)
					var d := p.distance_to(from.lerp(to, t))
					if d > reach:
						continue
					var side := way.cross(p - from)
					var half := lerpf(a[4], b[4], t) if side < 0.0 else lerpf(a[5], b[5], t)
					var part := 1.0 - smoothstep(half - 1.2, half + BANK, d)
					var old := image.get_pixel(x, z)
					# 덮이지 않은 둘레에도 좌표는 적는다. 0과 섞이면 가장자리의 무늬가 뭉개진다
					if part < old.r or (part == old.r and old.a > 0.0 and d > absf(old.g)):
						continue
					image.set_pixel(x, z, Color(part, side, lerpf(a[3], b[3], t), 1.0))
	for z in h:
		for x in w:
			var c := image.get_pixel(x, z)
			if c.r > 0.0:
				c.r *= 1.0 - smoothstep(0.25, 0.70, mask.get_pixel(x, z).r)
				image.set_pixel(x, z, c)
	return image


## 붙을 수 없는 면의 그물에 벽 좌표를 싣고, 그 다각형을 아는 재질을 준다. 다각형마다 그물 하나로 가른다.
func freeze(shell: MeshInstance3D, row: Dictionary, cliff: ShaderMaterial) -> Array[ShaderMaterial]:
	var paints: Array[ShaderMaterial] = []
	var arrays := shell.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var spots := PackedVector2Array()
	spots.resize(at.size())
	for i in at.size():
		spots[i] = _spot(shell.global_transform * at[i], row.line)
	var sheets := []
	for patch: Dictionary in row.slick:
		sheets.append([PackedVector2Array(patch.poly), []])
	for i in range(0, at.size(), 3):
		var heart := (spots[i] + spots[i + 1] + spots[i + 2]) / 3.0
		var best := 0
		var gap := INF
		for k in sheets.size():
			var d := 0.0 if Geometry2D.is_point_in_polygon(heart, sheets[k][0]) else _apart(heart, sheets[k][0])
			if d < gap:
				gap = d
				best = k
		sheets[best][1].append(i)
	var mesh := ArrayMesh.new()
	for sheet: Array in sheets:
		if sheet[1].is_empty():
			continue
		var part := []
		part.resize(Mesh.ARRAY_MAX)
		for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
			var from = arrays[kind]
			var to = from.slice(0, 0)
			for i: int in sheet[1]:
				to.append_array(from.slice(i, i + 3))
			part[kind] = to
		var uv := PackedVector2Array()
		for i: int in sheet[1]:
			uv.append_array(spots.slice(i, i + 3))
		part[Mesh.ARRAY_TEX_UV] = uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
		var paint := cliff.duplicate() as ShaderMaterial
		var rim := sheet[0] as PackedVector2Array
		if rim.size() > RIMS:
			push_error("frost: %s의 젖은 면이 꼭짓점 %d개라 %d개까지만 두른다" % [row.id, rim.size(), RIMS])
		paint.set_shader_parameter("rims", mini(rim.size(), RIMS))
		rim.resize(RIMS)
		paint.set_shader_parameter("rim", rim)
		mesh.surface_set_material(mesh.get_surface_count() - 1, paint)
		paints.append(paint)
	shell.mesh = mesh
	shell.material_override = null
	return paints


## 벽 앞의 점을 벽 좌표 (u, y)로. u는 line을 따라간 길이다(src/geo/wall.gd).
static func _spot(at: Vector3, line: Array) -> Vector2:
	var p := Vector2(at.x, at.z)
	var run := 0.0
	var near := INF
	var u := 0.0
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1][0], line[i - 1][1])
		var b := Vector2(line[i][0], line[i][1])
		var span := a.distance_to(b)
		var t := (p - a).dot(b - a) / (span * span)
		# 벽의 두 끝에서는 선을 곧게 늘여 잰다
		t = clampf(t, 0.0 if i > 1 else -INF, 1.0 if i < line.size() - 1 else INF)
		var d := p.distance_squared_to(a.lerp(b, t))
		if d < near:
			near = d
			u = run + span * t
		run += span
	return Vector2(u, at.y)


static func _apart(p: Vector2, rim: PackedVector2Array) -> float:
	var d := INF
	for i in rim.size():
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, rim[i], rim[(i + 1) % rim.size()])))
	return d
