extends RefCounted
## 먹선을 두를 큰 형태를 고른다. 산, 벼랑, 큰 바위, 줄기, 수관, 지은 것이며 풀, 꽃, 관목, 잔돌은 넣지 않는다.
## 같은 형태를 조금 크게 한 번 더 건다. 이 장은 붓을 댈 수 있는 자리만 알리고, 선은 그 물체의 몸 뒤가 비는
## 바깥 실루엣에만 선다. 몸은 여기서 재어 적는다. 바위와 벽은 저마다, 지은 것은 한 채, 나무는 한 그루가 한 몸이다.
## 맵 안의 것이면 멀어도 긋고, 맵 밖의 배경(Sky/Distance, DistantSpurs)은 부르지 않는다. 배경은 색과 바림으로만 선다.
## 굵기는 sansu.gdshaderinc의 ss_brush()와 ss_fore(), 설 자리는 ss_meok_at(), 두를 만한 크기는 ss_big()이 정한다.
## 그림에만 더한다. 지형, 충돌, 심은 자리와 수는 읽기만 한다.

const LAND := preload("res://art/shared/season/ink_land.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
const LOW := [3, 6, 7]  # leaves.gdshader의 억새, 진달래, 고사리. 낮은 풀꽃이라 두르지 않는다
const BODY := &"meok_body"  # 한 몸의 먹들. 맨 앞은 부품이 함께 쓰고 그 뒤는 조각(outline)마다 따로 쥔다. 그 몸의 노드에 달아 둔다
const STAND := &"meok_stand"  # 나무 그물의 반지름과 높이. 그 재질에 달아 둔다
# 먹을 더 싣는 몫. x는 가까이, y는 멀리. 암벽에만 싣는다. 지면은 멀어져 능선이 된 곳만 따르고, 여기 없는 바위와 굴은 그대로다.
const MORE := {"wall": Vector2(0.18, 0.18), "ground": Vector2(0.0, 0.18)}
const OPEN := ["ground"]  # 판으로 이어 붙인 땅. 한 몸으로 묶을 것이 없다
const BEND := 10.0  # 한 벼랑이라도 제 면이 이보다 깊이(m) 물러난 자리는 딴 굽이로 보고 다시 긋는다
const FAR := 10000.0  # 지은 것은 제 상자를 다 벗어나야 긋는다
const ROOM := Vector2(0.25, 0.03)  # 몸 뒤가 이만큼은 비어야 긋는다. x는 눈앞에서(m), y는 1 m 멀어질 때마다 더하는 몫
# 그리는 차례. 낙수(-3)와 수면(-2)은 깊이를 적으므로 그 뒤에 그은 선은 물속에 든 만큼 절로 가려진다.
# 물 앞에 선 몸은 물 다음에 긋는다. 물가를 이루는 땅은 물이 덮도록 먼저 그어 물가를 따라 선이 서지 않게 한다.
const UNDER := -4
const OVER := -1
const CELL := 0.6  # 벼랑과 바위를 위에서 본 그림의 칸(m). 한 변이 64칸을 넘으면 칸이 그만큼 커진다
const HEAP := 0.3  # 한 그물에 든 바위끼리 이보다 가까우면 맞닿은 한 무더기로 보고 한 몸으로 친다(m)

var _lands := {}  # 판으로 이어 붙인 땅의 종류 → 먹
var _pulls := {}  # 셰이더 → SS_BACK을 켠 먹 사본


## 땅과 바위의 선. kind는 조각의 종류다. 벽과 바위 그물은 면마다 법선이 갈라져 있으므로 한 껍질로 잇는다.
## swell: 벼랑의 물감(hills, dusk/hills, pigment)을 입힌 그물에만 켠다. 그 껍질의 법선을 볕이 읽을 수 있게 함께 적는다.
## body: 여러 부품으로 지은 것이면 그 한 채. 같은 body로 부른 부품은 한 몸이라 저희끼리 겹쳐도 선이 서지 않는다.
## outline: 한 장으로 그린 물체의 일부만 둘러야 하면 그 조각의 면. 몸은 body와 함께 재고 먹은 따로 쥐므로,
## 돌려받은 선의 stroke_scale이나 more를 고쳐도 그 채의 다른 선은 그대로다.
func trace(surface: MeshInstance3D, kind: String, swell := false, body: Node3D = null, outline: Mesh = null) -> MeshInstance3D:
	var owners: Array[PackedInt32Array] = []
	var source := outline if outline else surface.mesh
	var shell: Mesh = source if kind in OPEN else _weld(source, owners)
	if swell and not owners.is_empty():
		surface.mesh = _swell(surface.mesh, shell, owners)
	if kind in OPEN:
		if not _lands.has(kind):
			_lands[kind] = _land(kind)
		var sheet := _hang(surface, shell)
		sheet.material_override = _lands[kind]
		return sheet
	var rocks: Array = [shell]
	if swell and kind == "boulder":  # 산에 놓인 바위. 조각 하나가 맵 곳곳의 여러 덩이를 한 그물로 세우기도 한다(solids.gd의 at)
		rocks = _apart(shell)
	var first: MeshInstance3D
	var under: Node3D = surface
	for rock: ArrayMesh in rocks:
		var line := _hang(under, rock)
		if first == null:
			first = line
		under = line  # 다음 덩이의 선은 앞의 선에 매단다. 이름이 모두 "Meok"이라야 먹선을 이름으로 가려내는 쪽이 그대로 맞는다
		var whole: Node3D = body if body else line
		if not whole.has_meta(BODY):
			var ink := _land(kind)
			ink.set_shader_parameter("fold", FAR if body else BEND)
			ink.set_shader_parameter("room", ROOM)
			whole.set_meta(BODY, [ink])
			# 부르는 쪽이 아직 부품을 달고 자리를 잡는 중이다. 한 프레임의 일이 끝난 뒤에 한 번 잰다.
			_measure.call_deferred(weakref(whole))
		var inks: Array = whole.get_meta(BODY)
		if outline:
			inks.append(inks[0].duplicate())
		line.material_override = inks[-1] if outline else inks[0]
	return first


static func _hang(under: Node3D, mesh: Mesh) -> MeshInstance3D:
	var line := MeshInstance3D.new()
	line.name = "Meok"
	line.mesh = mesh
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(line)
	return line


## 나무 한 그루의 몸을 적는다. 줄기, 가지, 수관이 한 기둥을 함께 쓰므로 저희끼리 겹쳐도 선이 서지 않는다.
## 여러 그물이 재질을 나눠 쓰면 가장 큰 그루를 따른다. back()의 앞뒤 어느 때 불러도 된다.
func stand(mesh: Mesh) -> void:
	var box := mesh.get_aabb()
	var span := Vector2(maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z)), box.end.y)
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as ShaderMaterial
		if mat and mat.shader.code.contains("ss_meok_tree("):
			mat.set_meta(STAND, span.max(mat.get_meta(STAND, Vector2.ZERO)))
			if mat.next_pass is ShaderMaterial:
				mat.next_pass.set_shader_parameter("ss_stand", mat.get_meta(STAND))


## 나무와 돌의 선. 재질의 셰이더가 SS_BACK을 알면 같은 셰이더를 먹으로 돌려 다음 장으로 건다.
## 셰이더를 간 뒤 다시 부르면 그 셰이더로 새로 건다.
func back(mat: ShaderMaterial) -> ShaderMaterial:
	if mat.get_shader_parameter("species") in LOW or not mat.shader.code.contains("SS_BACK"):
		mat.next_pass = null
		return null
	if not _pulls.has(mat.shader):
		_pulls[mat.shader] = _pull(mat.shader)
	var ink := mat.next_pass as ShaderMaterial
	if ink == null:
		ink = ShaderMaterial.new()
		ink.render_priority = OVER
		mat.next_pass = ink
	ink.shader = _pulls[mat.shader]
	for uniform in mat.shader.get_shader_uniform_list():
		var value = mat.get_shader_parameter(uniform.name)
		if value != null:
			ink.set_shader_parameter(uniform.name, value)
	if mat.has_meta(STAND):
		ink.set_shader_parameter("ss_stand", mat.get_meta(STAND))
	return ink


static func _land(kind: String) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = LAND
	ink.set_shader_parameter("paper", PAPER)
	ink.set_shader_parameter("more", MORE.get(kind, Vector2.ZERO))
	ink.set_shader_parameter("boulder", kind == "boulder")
	ink.render_priority = UNDER if kind in OPEN else OVER
	return ink


# 한 몸을 감싼 상자. 그 몸의 먹을 쓰는 선만 모으므로 그 안에 놓인 석등이나 촛불처럼 딴 몸인 것은 들지 않는다.
static func _measure(held: WeakRef) -> void:
	var whole := held.get_ref() as Node3D
	if whole == null:
		return
	if not whole.is_inside_tree():
		whole.tree_entered.connect(_measure.bind(held), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		return
	var inks: Array = whole.get_meta(BODY)
	var home := whole.global_transform.affine_inverse()
	var parts: Array[AABB] = []
	var lines := whole.find_children("Meok", "MeshInstance3D", true, false)
	lines.append(whole)  # 바위와 벽은 선 하나가 곧 한 몸이다
	for node: Node in lines:
		var line := node as MeshInstance3D
		if line and line.material_override in inks:
			parts.append(home * line.global_transform * line.mesh.get_aabb())
	if parts.is_empty():
		return
	var box := parts[0]
	for part in parts:
		box = box.merge(part)
	var size := box.size * whole.global_transform.basis.get_scale()
	box = box.grow(0.02)
	var place := Transform3D(Basis.from_scale(Vector3.ONE * 2.0 / box.size), -box.get_center() * 2.0 / box.size)
	var alone: bool = whole is MeshInstance3D and whole.material_override in inks
	var plan := _plan(box, parts, whole.mesh if alone else null)
	for ink: ShaderMaterial in inks:
		ink.set_shader_parameter("whole", Projection(place * home))
		ink.set_shader_parameter("girth", size[size.max_axis_index()])
		ink.set_shader_parameter("plan", plan)


# 몸을 위에서 본 그림. 칸마다 제 몸이 선 높이를 상자의 0~1로 적는다. r은 1-아래, g는 위고 0이면 제 몸이 없다.
# 지은 것은 부품을 감싼 상자로 채운다. 처마 밑이라도 석축 밖이면 빈 칸이라, 석축은 곁의 벼랑과 갈린다.
# 벼랑과 바위(shell)는 세모를 짚어 간다. 석등처럼 네 칸에 드는 것은 세모가 촘촘해도 상자로 충분하다.
# 화면의 한 점을 되짚은 자리는 한 뼘쯤 어긋나므로 곁의 칸까지, 위아래로 0.3 m까지 제 몸으로 친다.
static func _plan(box: AABB, parts: Array[AABB], shell: ArrayMesh) -> ImageTexture:
	var cells := clampi(ceili(maxf(box.size.x, box.size.z) / CELL), 4, 64)
	var unit := Vector3(cells, 1.0, cells) / box.size
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	low.resize(cells * cells)
	high.resize(cells * cells)
	low.fill(INF)
	high.fill(-INF)
	if shell == null or cells == 4:
		for part in parts:
			var from := (part.position - box.position) * unit
			var to := (part.end - box.position) * unit
			for z in range(int(from.z), int(to.z) + 1):
				for x in range(int(from.x), int(to.x) + 1):
					low[z * cells + x] = minf(low[z * cells + x], from.y)
					high[z * cells + x] = maxf(high[z * cells + x], to.y)
	else:
		var rows := shell.surface_get_arrays(0)
		var spots: PackedVector3Array = Transform3D(Basis.from_scale(unit), -box.position * unit) * rows[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
		for i in range(0, order.size(), 3):
			var a := spots[order[i]]
			var u := spots[order[i + 1]] - a
			var v := spots[order[i + 2]] - a
			var reach := u.abs().max(v.abs()).max((u - v).abs())
			var n := maxi(1, ceili(maxf(reach.x, reach.z)))  # 큰 세모는 칸보다 잘게 짚어 간다
			for j in n + 1:
				for k in n + 1 - j:
					var p := a + u * (float(j) / n) + v * (float(k) / n)
					var c := int(p.z) * cells + int(p.x)
					low[c] = minf(low[c], p.y)
					high[c] = maxf(high[c], p.y)
	var play := 0.3 / box.size.y
	var sheet := Image.create_empty(cells, cells, false, Image.FORMAT_RG8)
	for z in cells:
		for x in cells:
			var bottom := INF
			var top := -INF
			for q in range(maxi(z - 1, 0), mini(z + 2, cells)):
				for p in range(maxi(x - 1, 0), mini(x + 2, cells)):
					bottom = minf(bottom, low[q * cells + p])
					top = maxf(top, high[q * cells + p])
			if top >= bottom:
				sheet.set_pixel(x, z, Color(1.0 - bottom + play, top + play, 0.0))
	return ImageTexture.create_from_image(sheet)


func _pull(source: Shader) -> Shader:
	var code := source.code.replace("shader_type spatial;", "shader_type spatial;\n#define SS_BACK")
	# 사본에는 경로가 없어 곁의 파일을 찾지 못한다. 짧은 경로를 온전히 적는다.
	var near := RegEx.create_from_string("#include \"(?!res://|/)([^\"]+)\"")
	code = near.sub(code, "#include \"" + source.resource_path.get_base_dir() + "/$1\"", true)
	var ink := Shader.new()
	ink.code = code
	return ink


# 볕이 면마다 세모로 끊기지 않고 바위의 덩어리를 따라 갈리도록, 둘레까지 고른 법선을 정점 색의 빈 칸(gba)에 적는다.
# 그늘의 먹(r)과 점과 면의 법선은 그대로다. 읽는 쪽은 hills, dusk/hills, pigment의 vertex()이고 적지 않은 그물은 흰색이다.
static func _swell(source: Mesh, shell: ArrayMesh, owners: Array[PackedInt32Array]) -> ArrayMesh:
	var rows := shell.surface_get_arrays(0)
	var near: PackedVector3Array = rows[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var wide := near.duplicate()
	for i in range(0, order.size(), 3):
		var sum := near[order[i]] + near[order[i + 1]] + near[order[i + 2]]
		wide[order[i]] += sum
		wide[order[i + 1]] += sum
		wide[order[i + 2]] += sum
	var tints := PackedColorArray()
	tints.resize(wide.size())
	for i in wide.size():
		var way := wide[i].normalized() * 0.5
		tints[i] = Color(1.0, way.x + 0.5, way.y + 0.5, way.z + 0.5)
	var mesh := ArrayMesh.new()
	for s in owners.size():
		var arrays := source.surface_get_arrays(s)
		var own := owners[s]
		var shades: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var colors := PackedColorArray()
		colors.resize(own.size())
		for i in own.size():
			colors[i] = tints[own[i]]
		for i in shades.size():
			colors[i].r = shades[i].r
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# 같은 자리의 점을 하나로 묶고 둘레 면의 법선을 넓이대로 모은다. 그래야 모서리에서 선이 벌어지지 않는다.
# owners에는 면(surface)마다 원래 점이 어느 묶음에 들었는지 적어 준다.
static func _weld(source: Mesh, owners: Array[PackedInt32Array] = []) -> ArrayMesh:
	var spots := {}
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	for s in source.get_surface_count():
		var rows := source.surface_get_arrays(s)
		var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
		var own := PackedInt32Array()
		own.resize(at.size())
		for i in at.size():
			var key := Vector3i((at[i] * 200.0).round())
			if not spots.has(key):
				spots[key] = points.size()
				points.append(at[i])
				normals.append(Vector3.ZERO)
			own[i] = spots[key]
		owners.append(own)
		var index: PackedInt32Array = rows[Mesh.ARRAY_INDEX] if rows[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(at.size()))
		for i in range(0, index.size() - 2, 3):
			var a := own[index[i]]
			var b := own[index[i + 1]]
			var c := own[index[i + 2]]
			if a == b or b == c or c == a:
				continue
			order.append_array([a, b, c])
			var face := (points[c] - points[a]).cross(points[b] - points[a])
			normals[a] += face
			normals[b] += face
			normals[c] += face
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 1e-12 else Vector3.UP
	return _sheet(points, normals, order)


# 한 껍질에 든 바위를 떨어진 덩이마다 제 그물로 가른다. 통째로 재면 상자가 맵만 해져 어느 바위에서도 시선이 몸을 빠져나가지 못한다.
# 점과 법선은 껍질의 것을 그대로 옮긴다. 한 덩이뿐이면 껍질을 그대로 돌려준다.
static func _apart(shell: ArrayMesh) -> Array[ArrayMesh]:
	var rows := shell.surface_get_arrays(0)
	var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = rows[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var first := PackedInt32Array(range(points.size()))  # 점마다, 면으로 이어진 점 가운데 가장 앞선 것
	for i in order.size():
		var a := order[i]
		var b := order[i - i % 3]
		while first[a] != a:
			a = first[a]
		while first[b] != b:
			b = first[b]
		first[maxi(a, b)] = mini(a, b)
	var boxes := {}  # 바위의 첫 점 → 그 바위를 감싼 상자
	for i in points.size():
		first[i] = first[first[i]]  # 앞선 점은 이미 제 바위의 첫 점을 가리킨다
		var box: AABB = boxes.get(first[i], AABB(points[i], Vector3.ZERO))
		boxes[first[i]] = box.expand(points[i])
	var heaps := []  # 맞닿은 바위끼리 묶은 첫 점의 목록
	for rock: int in boxes:
		var room: AABB = boxes[rock].grow(HEAP)
		var heap := [rock]
		for i in range(heaps.size() - 1, -1, -1):
			if heaps[i].any(func(other: int) -> bool: return room.intersects(boxes[other])):
				heap.append_array(heaps.pop_at(i))
		heaps.append(heap)
	if heaps.size() < 2:
		return [shell]
	var parts: Array[ArrayMesh] = []
	for heap: Array in heaps:
		var own := {}  # 껍질의 점 → 이 덩이의 점
		var at := PackedVector3Array()
		var out := PackedVector3Array()
		var turn := PackedInt32Array()
		for i in order:
			if not first[i] in heap:
				continue
			if not own.has(i):
				own[i] = at.size()
				at.append(points[i])
				out.append(normals[i])
			turn.append(own[i])
		parts.append(_sheet(at, out, turn))
	return parts


static func _sheet(points: PackedVector3Array, normals: PackedVector3Array, order: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
