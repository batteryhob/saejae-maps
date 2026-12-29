extends "res://art/shared/season/turn.gd"
## 5스테이지(M–O)의 한겨울. 한낮의 땅, 나무, 풀, 돌, 하늘을 그대로 쓰고 눈에 되비친 빛과 얼음만 더한다.
## 얼음은 그림이다. 언 개울은 맵이 정한 걷는 바닥(stream)에, 빙벽은 맵이 정한 붙을 수 없는 면(slick)에만 선다.
## 지형, 충돌, 물 계획은 읽기만 한다. M의 언 개울은 수계가 아니다(docs/winter/m.md).

const Ground := preload("res://src/geo/ground.gd")
const RIMS := 32  # light.gdshaderinc의 rim
const BANK := 2.0  # 얼음이 둑의 눈으로 풀리는 거리(m)
const TREAD := 0.78  # 눈길. 한겨울에는 밟힌 눈이 남고 젖은 흙은 가운데 한 줄만 끊어져 비친다


func _init() -> void:
	super("res://art/shared/season/frost/")


func _kind(code: String) -> String:
	if code.contains("sansu_land.gdshaderinc") and code.contains("root_mask"):
		return "#define STILL_LAND\n"
	return "#define STILL_TURF\n" if code.contains("meadow.gdshaderinc") else ""


## 하늘, 먼 산. 한낮의 셰이더가 아는 값만 넘긴다.
func air(sky: Node) -> void:
	for node: Node in sky.get_children():
		if node is WorldEnvironment:
			node.environment.sky.sky_material.set_shader_parameter("still", 1.0)
			node.environment.fog_light_color = Color(0.80, 0.86, 0.92)


func ranges(host: Node) -> void:
	for ridge: MeshInstance3D in host.get_node("DistantSpurs").get_children():
		ridge.material_override.set_shader_parameter("still", 1.0)


## 땅과 벽의 재질. mask는 풀을 심는 데에도 쓰므로 사본의 밝기만 낮춘다.
func lay(land: ShaderMaterial, mask: Image, stage) -> void:
	land.shader = relight(land.shader)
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
