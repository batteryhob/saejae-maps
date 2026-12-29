extends "res://art/shared/season/turn.gd"
## 4스테이지(J–L)의 해질녘. 맵이 세운 하늘, 빛, 땅, 나무, 물을 그대로 두고 물감과 값만 바꾼다.
## 나무와 풀과 돌과 물은 한낮의 셰이더를 이 폴더의 빛으로 돌린 사본을 쓴다(turn.gd).
## 지형, 충돌, 심은 자리와 수는 읽기만 한다.

const HILLS := preload("res://art/shared/season/dusk/hills.gdshader")
const CROWN := preload("res://art/shared/season/dusk/crown.gdshader")
const HERBS := preload("res://art/shared/season/dusk/herbs.gdshader")
const SKY := preload("res://art/shared/season/dusk/sky.gdshader")
const RANGES := preload("res://art/shared/season/dusk/ranges.gdshader")
# 해가 있는 쪽. light.gdshaderinc의 DUSK_SUN과 같은 값이다.
const SUN := Vector3(-0.8325, 0.5000, 0.2387)

# 억새가 서는 높이(m)와 그 몫. 맵이 정한 억새벌, 묵밭, 고갯마루의 실제 표고다. docs/autumn/j·k·l.md
const REEDS := {
	"j": [Vector3(40, 72, 1.0), Vector3(100, 130, 1.0), Vector3(182, 224, 1.0)],
	"k": [Vector3(58, 78, 0.9), Vector3(134, 152, 0.45), Vector3(262, 284, 0.7)],
	"l": [Vector3(60, 96, 0.5), Vector3(150, 172, 0.6), Vector3(222, 304, 1.0)],
}
const THIN := 0.22 # 억새벌 밖의 빈 들에 드문드문 선 몫
# 가랑잎이 깔린 바닥. K의 이름이 된 동쪽 낙엽 바닥과 가랑잎벌이다.
const LEAFY := {"k": ["k_fe", "k_lobe", "k_f1"]}
const DRY_FALL := "k_w5" # 물이 끊긴 폭포가 지나던 벽
# 볕에 바랜 풀빛. J는 억새너울, K는 응달 골, L은 가장 마른 고갯길이다.
const TURF := {"j": Color(1.02, 1.0, 0.98), "k": Color(0.98, 0.99, 1.0), "l": Color(1.05, 1.0, 0.94)}
const SHADE_STEP := 3 # vale 한 칸(12 m)을 나누는 수. 산 그늘의 가장자리는 4 m로 잰다

var index: String


func _init(map: String) -> void:
	super("res://art/shared/season/dusk/")
	index = map


# ---- 빛과 공기 ----------------------------------------------------------------

func air(sky: Node) -> void:
	for node: Node in sky.get_children():
		if node is WorldEnvironment:
			var env: Environment = node.environment
			env.sky.sky_material.shader = SKY
			# 아래 둘은 사람과 지물에만 닿는다. 그려진 산수는 제 셰이더가 공기와 그늘을 칠한다.
			env.ambient_light_color = Color(0.66, 0.74, 0.95)
			env.fog_light_color = Color(0.72, 0.68, 0.78)
		elif node is DirectionalLight3D and node.shadow_enabled:
			node.look_at_from_position(SUN, Vector3.ZERO)
			node.light_color = Color(1.0, 0.82, 0.58)
			node.shadow_normal_bias = 4.0 # 낮은 해가 비탈을 스치며 생기는 그림자 빗금을 누른다
		elif node is DirectionalLight3D:
			node.hide() # 반대쪽 보조광. 그림자 없이 모든 면에 볕을 더해 남색 그늘을 걷어 낸다


func ranges(host: Node) -> void:
	for ridge: MeshInstance3D in host.get_node("DistantSpurs").get_children():
		ridge.material_override.shader = RANGES


## 산 그늘. vale의 A에 그 자리에서 해가 비로소 보이는 높이(m)를 적는다. 해 쪽 끝에서부터 한 칸씩 물러나며
## 앞 칸의 땅과 그 그늘 가운데 높은 쪽을 볕의 기울기만큼 낮춰 넘긴다.
func shade(vale: Dictionary, ground) -> Dictionary:
	var image: Image = vale.map.get_image()
	var frame: Vector4 = vale.bounds
	var nx := image.get_width() * SHADE_STEP
	var nz := image.get_height() * SHADE_STEP
	image.resize(nx, nz, Image.INTERPOLATE_BILINEAR)
	var cell := frame.z / nx
	var land := PackedFloat32Array()
	land.resize(nx * nz)
	for z in nz:
		for x in nx:
			land[z * nx + x] = ground.height(frame.x + (x + 0.5) * cell, frame.y + (z + 0.5) * cell)
	# 해는 서쪽(-x)에 있다. x가 한 칸 커질 때 해 쪽으로 어긋나는 z의 칸 수
	var slip := SUN.z / -SUN.x
	var fall := cell * SUN.y / -SUN.x
	var edge := PackedFloat32Array()
	edge.resize(nx * nz)
	for x in nx:
		for z in nz:
			var i := z * nx + x
			if x == 0:
				edge[i] = land[i] - 60.0
				continue
			var from := clampf(z + slip, 0.0, nz - 1.0)
			var a := int(from)
			var b := mini(a + 1, nz - 1)
			var t := from - a
			var hill := lerpf(land[a * nx + x - 1], land[b * nx + x - 1], t)
			var dark := lerpf(edge[a * nx + x - 1], edge[b * nx + x - 1], t)
			edge[i] = maxf(hill, dark) - fall
	for z in nz:
		for x in nx:
			var c := image.get_pixel(x, z)
			c.a = edge[z * nx + x]
			image.set_pixel(x, z, c)
	return {"map": ImageTexture.create_from_image(image), "bounds": frame}


# ---- 물감 --------------------------------------------------------------------

func _kind(code: String) -> String:
	if code.contains(WATER):
		return "#define DUSK_FLAT\n"
	if code.contains("crown.gdshaderinc"):
		return "#define DUSK_LEAF\n"
	return "#define DUSK_TURF\n" if code.contains("meadow.gdshaderinc") else ""


# 물은 빛을 받지 않는다. fragment()의 끝에 해질녘을 한 줄 더한다.
func _finish(code: String) -> String:
	if not code.contains(WATER):
		return code
	var deep := 0
	for i in range(code.find("{", code.find("void fragment()")), code.length()):
		if code[i] == "{":
			deep += 1
		elif code[i] == "}":
			deep -= 1
			if deep == 0:
				return code.insert(i, "    ALBEDO=dusk_water(ALBEDO,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[3].xyz);\n")
	return code


## grove의 _paint가 만든 재질 하나를 물들인다. 단풍과 황엽은 가을 수관으로, 나머지는 빛만 돌린다.
func dye(mat: ShaderMaterial, source: ShaderMaterial) -> void:
	var kind := source.resource_path.get_file().get_basename()
	if kind in ["maple", "gold"]:
		mat.shader = CROWN
		mat.set_shader_parameter("gold", kind == "gold")
	else:
		mat.shader = relight(mat.shader)
	# 풀의 볕 지도는 한낮의 해로 잰 것이다. 해질녘의 그늘은 그림자와 vale의 A가 맡는다.
	mat.set_shader_parameter("chae_exposure_enabled", false)


## 따로 만들어진 물의 재질. 수면이 없는 재질(물보라)은 그대로 둔다.
## 카메라가 물에 잠길 때 뒤에 이어 붙는 물속의 재질(hydro/summer.gd의 deep)은 아직 그물에 걸려 있지 않아 따로 챙긴다.
func steep(root: Node) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mats: Array[Material] = []
		for i in view.get_surface_override_material_count():
			mats.append(view.get_surface_override_material(i))
		var inside := view.get("deep") as Material
		while inside:
			mats.append(inside)
			inside = inside.next_pass
		for mat in mats:
			if mat is ShaderMaterial and mat.shader and mat.shader.code.contains(WATER):
				mat.shader = relight(mat.shader)


# ---- 땅에 까는 것 --------------------------------------------------------------

## 억새가 서는 정도 0..1. 풀을 심는 자리와 먼 땅의 물감이 같은 값을 읽는다.
func reed(p: Vector2, y: float) -> float:
	var high := THIN
	for band: Vector3 in REEDS[index]:
		high = maxf(high, band.z * smoothstep(band.x - 7.0, band.x + 3.0, y) * (1.0 - smoothstep(band.y - 3.0, band.y + 7.0, y)))
	var tide := sin(0.137 * p.x + 0.094 * p.y) + 0.71 * sin(0.121 * p.y - 0.083 * p.x + 1.7) + 0.35 * sin(0.31 * p.x - 0.27 * p.y)
	return high * smoothstep(-0.72, 0.42, tide)


## R 억새 군락, G 가랑잎이 깔린 바닥. 4 m 격자다.
func fields(ground, bounds: Rect2, floors: Array) -> ImageTexture:
	var w := ceili(bounds.size.x / 4.0)
	var h := ceili(bounds.size.y / 4.0)
	var step := bounds.size / Vector2(w, h)
	var data := PackedByteArray()
	data.resize(w * h * 2)
	for z in h:
		for x in w:
			var p := bounds.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * step
			data[(z * w + x) * 2] = int(255.0 * reed(p, ground.height(p.x, p.y)))
	for row: Dictionary in floors:
		if not row.id in LEAFY.get(index, []):
			continue
		var spots := []
		if row.has("poly"):
			var middle := Vector2.ZERO
			for p: Array in row.poly:
				middle += Vector2(p[0], p[1]) / row.poly.size()
			for p: Array in row.poly:
				spots.append([middle, Vector2(p[0], p[1]), 9.0])
		else:
			for i in range(1, row.pts.size()):
				var a: Array = row.pts[i - 1]
				var b: Array = row.pts[i]
				spots.append([Vector2(a[0], a[2]), Vector2(b[0], b[2]), 4.0 + maxf(maxf(a[3], a[4]), maxf(b[3], b[4]))])
		for spot: Array in spots:
			var reach: float = spot[2] + 6.0
			var lo := Vector2i(((spot[0].min(spot[1]) - bounds.position - Vector2.ONE * reach) / step).floor()).maxi(0)
			var hi := Vector2i(((spot[0].max(spot[1]) - bounds.position + Vector2.ONE * reach) / step).ceil()).min(Vector2i(w, h))
			for z in range(lo.y, hi.y):
				for x in range(lo.x, hi.x):
					var p := bounds.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * step
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, spot[0], spot[1]))
					var i := (z * w + x) * 2 + 1
					data[i] = maxi(data[i], int(255.0 * (1.0 - smoothstep(0.45 * reach, reach, d))))
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RG8, data))


## 낙엽이 쌓이는 자리. 실제로 선 나무의 수관 밑에서 바람 부는 쪽으로 조금 밀린다. R 붉은 잎, G 노란 잎
func litter(rows: Dictionary, bounds: Rect2) -> ImageTexture:
	var w := int(bounds.size.x)
	var h := int(bounds.size.y)
	var data := PackedByteArray()
	data.resize(w * h * 2)
	for id in rows:
		for key: String in rows[id]:
			var kind := key.get_slice("_", 0)
			if not kind in ["maple", "zelkova", "gold", "oak", "hornbeam", "willow", "cherry"]:
				continue
			var hue := 0 if kind in ["maple", "zelkova", "cherry"] else 1
			for t: Transform3D in rows[id][key]:
				var foot := Vector2(t.origin.x, t.origin.z) - bounds.position + Vector2(0.9, 0.43)
				var reach := 5.4 * t.basis.y.length()
				for z in range(maxi(0, floori(foot.y - reach)), mini(h, ceili(foot.y + reach))):
					for x in range(maxi(0, floori(foot.x - reach)), mini(w, ceili(foot.x + reach))):
						var heap := 1.0 - smoothstep(0.2 * reach, reach, foot.distance_to(Vector2(x + 0.5, z + 0.5)))
						var i := (z * w + x) * 2 + hue
						data[i] = maxi(data[i], int(255.0 * heap))
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RG8, data))


# ---- 풀 ----------------------------------------------------------------------

## 이 자리에 설 풀. near는 길과 터의 낮은 띠(mask.g)다. 거기서는 억새를 성기게 두어 길과 지물이 보이게 한다.
## 꽃은 원화 12처럼 풀 사이의 흰 구절초와 노란 감국 몇 송이뿐이다.
func herb(p: Vector2, y: float, f: float, near: bool) -> String:
	if f < 0.30 * reed(p, y) * (0.62 if near else 1.0):
		return "silver"
	var patch := sin(0.31 * p.x + 0.19 * p.y) + 0.77 * sin(0.42 * p.y - 0.23 * p.x)
	if patch > 0.62 and f > 0.976 and not near:
		return "azalea"
	if patch < -0.60 and f > 0.955:
		return "flower" if f < 0.985 else "yellow"
	return "grass"


## 억새와 떨기의 재질. 밑그림은 풀의 재질이므로 발자리와 볕 지도를 그대로 이어받는다.
func plume(blade: ShaderMaterial) -> ShaderMaterial:
	var mat: ShaderMaterial = blade.duplicate()
	mat.shader = HERBS
	mat.next_pass = null
	return mat


## 철쭉 메시는 발치의 풀과 한 면으로 묶여 있다. 풀은 제 물감에 남기고 떨기만 떼어 물들인다.
## 가을에는 꽃이 없으므로 꽃술(13)은 빼고, 꽃송이(12)의 갈래는 가지 끝에 돌려난 뾰족한 잎으로 여민다.
func shrub(source: Mesh, leaf: ShaderMaterial) -> Mesh:
	var arrays := source.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var heart := Vector3.ZERO
	for i in at.size():
		if floori(uv[i].y) != 12:
			continue
		var side := uv[i].x
		var t := (fposmod(uv[i].y, 1.0) - 0.065) / 0.87
		if t < 0.2:
			heart = at[i]
		elif t < 0.45:
			at[i] = heart + (at[i] - heart) * 1.35
		elif side < 0.01:
			pass
		elif side < 0.1 or side > 0.9: # 갈래 사이의 골
			at[i] = heart + (at[i] - heart) * 0.5
		elif side < 0.5: # 갈래 끝의 두 점을 잎끝 하나로 모은다
			var tip := heart + ((at[i] + at[i + 1]) * 0.5 - heart) * 1.25
			var half := (at[i + 1] - at[i]) * 0.12
			at[i] = tip - half
			at[i + 1] = tip + half
	arrays[Mesh.ARRAY_VERTEX] = at

	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parts := [PackedInt32Array(), PackedInt32Array()]
	for i in range(0, order.size(), 3):
		var role := floori(uv[order[i]].y)
		if role != 13:
			parts[mini(role, 1)].append_array(order.slice(i, i + 3))
	var mesh := ArrayMesh.new()
	for part in 2:
		if parts[part].is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = parts[part]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(0) if part == 0 else leaf)
	return mesh
