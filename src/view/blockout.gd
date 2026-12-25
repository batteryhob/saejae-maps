extends RefCounted
## 충돌 면을 그대로 비추는 무채색 표현. 조각, 진행 상태, 카메라를 읽기만 하므로 Skin과 Sky를 지워도 플레이는 같다.
##
## 조각마다 자식 Skin이 하나 붙는다. 지형은 충돌 물체의 삼각면에서 뽑고, 놓인 물건은 기능만 알리는 대역을 세운다.
## 길, 갈림길, 솟은 바위는 칠하지 않는다. 밝기가 알리는 것은 그 면에 설 수 있는지, 붙을 수 있는지뿐이다.
##
## 아트로 바꾸는 법: art/<map>/<id>.tscn을 넣으면 그 장면이 Skin이 된다. 하늘과 빛은 art/<map>/Sky.tscn이다.
## 지형(지면, 벽, 지물, 다리)의 원점은 맵의 원점이므로 맵 좌표로 만들고, 물건의 원점은 놓인 바닥이며 앞은 -Z다.
## id, 판정, 충돌은 조각에 남아 있어 바뀌지 않는다. 아트 장면에 딸려 온 충돌은 끈다.

const POSE_PATH := "res://src/player/pose.gd"

# 면의 밝기(선형). 같은 빛에서 걷는 면, 잡히는 벽, 막힌 사면, 젖은 벽 순으로 밝다.
const WALK := 0.5
const GRIP := 0.3
const STEEP := 0.17
const SLICK := 0.055

const HAZE := Color(0.8, 0.8, 0.8)
const SUN_BEARING := 231.0  # 남서쪽 고정광. 맵 A의 Q5가 이 방향을 전제로 하고, 그림자가 늘 북동쪽을 가리킨다
const FAR_SPAN := 300.0
const FAR_STEP := 20.0
const FAR_JOIN := 80.0  # 지면 규칙을 그대로 잇는 폭. 한 점씩 산을 다시 풀어야 해서 여기까지만 묻는다

## walk는 바닥 한계 40° 둘레에서 바뀐다(cos 44°~36°). 물리의 판정과 같은 각도를 눈으로 읽게 한다.
## AO는 그늘에서만 듣는다. 깊은 골은 대부분 그늘이라 이 값이 없으면 턱과 벼랑 밑이 한 덩어리로 뭉친다.
## facet은 가까운 땅의 삼각면을 살린다. 멀어지면 매끈한 법선만 남아 자글거리지 않는다.
const SURFACE := """
shader_type spatial;
render_mode specular_disabled;

uniform float walk;
uniform float other;
uniform float facet;

void fragment() {
	vec3 n = normalize(NORMAL);
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	ALBEDO = vec3(mix(other, walk, smoothstep(0.72, 0.81, up)));
	AO = COLOR.r * (0.8 + 0.2 * up);
	ROUGHNESS = 1.0;
	if (facet > 0.0) {
		vec3 face = cross(dFdx(VERTEX), dFdy(VERTEX));
		face *= sign(dot(face, n)) / max(length(face), 0.0000001);
		float near = 1.0 - smoothstep(12.0, 50.0, length(VERTEX));
		NORMAL = normalize(mix(n, face, facet * near));
	}
}
"""

## 소나무의 수관에는 충돌이 없어 카메라가 파고든다. 가까울수록 점점이 비워 몸과 벽을 가리지 않는다.
const CROWN := """
shader_type spatial;
render_mode specular_disabled;

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(1.5, 5.0, length(VERTEX)) <= grain) {
		discard;
	}
	ALBEDO = vec3(0.36);
	ROUGHNESS = 1.0;
}
"""


## 지면의 높이 격자를 읽는다. 작업자 스레드에서 부르며 아무것도 고치지 않는다.
class Grid:
	var origin: Vector2
	var cell: float
	var size: Vector2i
	var heights: PackedFloat32Array
	var sums := PackedFloat64Array()  # 모서리부터의 누적합. 네 번 읽으면 어느 네모의 평균이든 나온다

	func _init(ground: RefCounted) -> void:
		origin = ground.origin
		cell = ground.cell
		size = ground.size
		heights = ground.heights
		var wide := size.x + 1
		sums.resize(wide * (size.y + 1))
		sums.fill(0.0)
		for iz: int in size.y:
			var row := 0.0
			for ix: int in size.x:
				row += heights[iz * size.x + ix]
				sums[(iz + 1) * wide + ix + 1] = sums[iz * wide + ix + 1] + row

	func mean(ix: int, iz: int, reach: int) -> float:
		var x0 := maxi(ix - reach, 0)
		var z0 := maxi(iz - reach, 0)
		var x1 := mini(ix + reach + 1, size.x)
		var z1 := mini(iz + reach + 1, size.y)
		var wide := size.x + 1
		var total := sums[z1 * wide + x1] - sums[z0 * wide + x1] - sums[z1 * wide + x0] + sums[z0 * wide + x0]
		return total / ((x1 - x0) * (z1 - z0))

	## 구획 하나의 그물. 점과 면은 충돌 면 그대로이고 법선만 격자에서 구해 구획 사이에 이음매가 없다.
	func weave(faces: PackedVector3Array) -> Array:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for point: Vector3 in faces:
			tool.add_vertex(point)
		tool.index()
		var arrays := tool.commit_to_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		normals.resize(points.size())
		colors.resize(points.size())
		for n: int in points.size():
			var point := points[n]
			var ix := clampi(roundi((point.x - origin.x) / cell), 0, size.x - 1)
			var iz := clampi(roundi((point.z - origin.y) / cell), 0, size.y - 1)
			var at := iz * size.x + ix
			var west := heights[at - mini(ix, 1)]
			var east := heights[at + mini(size.x - 1 - ix, 1)]
			var north := heights[at - size.x * mini(iz, 1)]
			var south := heights[at + size.x * mini(size.y - 1 - iz, 1)]
			normals[n] = Vector3(west - east, cell * 2.0, north - south).normalized()
			# 둘레보다 낮을수록 하늘이 좁다. 6 m 둘레는 벼랑 밑과 턱을, 30 m 둘레는 골의 깊이를 드러낸다.
			var open := clampf(1.0 + (point.y - mean(ix, iz, 4)) * 0.05, 0.62, 1.0)
			open *= clampf(1.0 + (point.y - mean(ix, iz, 20)) * 0.012, 0.66, 1.0)
			colors[n] = Color(open, open, open)
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		return arrays


## 놓인 물건의 대역. 조각이 알린 상태에 맞춰 보일 부분만 바꾼다. 판정과 시간은 조각이 갖는다.
class Proxy extends Node3D:
	var tail: Node3D  # 억새여우의 꼬리. 살랑거려서 억새와 구별된다
	var embers: Node3D  # 모닥불을 찬 순간 튀는 불씨
	var _when: Dictionary = {}  # 부분 → 보이는 상태 목록. 여기에 없는 부분은 늘 보인다

	func _ready() -> void:
		if tail != null:
			var sway := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			sway.tween_property(tail, ^"rotation:z", 0.2, 0.9)
			sway.tween_property(tail, ^"rotation:z", -0.2, 0.9)

	func put(part: Node3D, at: Vector3, states: Array = []) -> void:
		part.position = at
		add_child(part)
		if not states.is_empty():
			_when[part] = states

	func on_state(state: String) -> void:
		for part: Node3D in _when:
			part.visible = state in _when[part]
		if embers != null and state == "out":
			var burst := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			burst.tween_callback(embers.show)
			burst.tween_property(embers, ^"scale", Vector3.ONE, 0.3).from(Vector3.ONE * 0.05)
			burst.tween_interval(0.9)
			burst.tween_callback(embers.hide)


## map_root가 조각과 플레이어를 모두 세운 뒤 한 번 부른다. 이미 Skin이 있는 조각은 건드리지 않는다.
static func dress(map: Node3D) -> void:
	var tones := _tones()
	for piece: Node3D in map.get_tree().get_nodes_in_group(&"piece"):
		if map.is_ancestor_of(piece) and not piece.has_node(^"Skin"):
			_wear(piece, _skin(map, piece, tones))
	if not map.has_node(^"Sky"):
		var sky := _art(map.data["map"], "Sky")
		if sky == null:
			sky = _sky(map.data, map.ground, tones["ground"])
		sky.name = "Sky"
		map.add_child(sky)
	map.get_viewport().msaa_3d = Viewport.MSAA_4X  # 능선과 벽의 윤곽이 계단지지 않게 한다


static func _skin(map: Node3D, piece: Node3D, tones: Dictionary) -> Node3D:
	var id: String = piece.get_meta(&"id")
	var kind: String = piece.get_meta(&"kind")
	var art := _art(map.data["map"], id)
	if art != null:
		return art
	if kind == "player":
		return _body(tones)
	if piece is Area3D:
		return _stand_in(piece, kind, tones)
	if kind == "ground" and piece.scene_file_path.is_empty():  # 충돌을 교체한 지면은 높이 격자와 어긋날 수 있다
		return _terrain(piece, map.ground, tones["ground"])
	return _shell(piece, tones)


static func _wear(piece: Node3D, skin: Node3D) -> void:
	skin.name = "Skin"
	piece.add_child(skin)
	if skin.has_method(&"on_state") and piece.has_signal(&"state_changed"):
		skin.call(&"on_state", piece.call(&"state"))
		piece.connect(&"state_changed", Callable(skin, &"on_state"))


## 다른 맵에서 들고 온 돌은 id 앞글자의 맵에서 찾는다.
static func _art(map_id: String, id: String) -> Node3D:
	var home := id.get_slice("_", 0) if id.contains("_") else map_id
	var path := "res://art/%s/%s.tscn" % [home, id]
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	var root: Node = scene.instantiate() if scene != null else null
	if not root is Node3D:
		push_error("blockout: 루트가 Node3D인 장면이 아니라 회색 상자로 둔다: %s" % path)
		if root != null:
			root.free()
		return null
	# 모델에 딸려 온 충돌이 길과 벽을 바꾸면 그레이박스에서 검수한 플레이와 달라진다
	var bodies: Array = root.find_children("*", "CollisionObject3D", true, false)
	if root is CollisionObject3D:
		bodies.append(root)
	for body: CollisionObject3D in bodies:
		body.collision_layer = 0
		body.collision_mask = 0
	if not bodies.is_empty():
		push_warning("blockout: 아트에 든 충돌 %d개를 껐다. 충돌까지 바꾸려면 pieces/에 넣는다: %s" % [bodies.size(), path])
	return root as Node3D


static func _tones() -> Dictionary:
	var shader := Shader.new()
	shader.code = SURFACE
	var tones := {}
	# 이름은 벽과 지물이 붙인 충돌 물체의 이름과 같다. [이름, 설 수 있는 면, 나머지, facet]
	for tone: Array in [
			["ground", WALK, STEEP, 0.55], ["solid", WALK, STEEP, 0.0],
			["grip", WALK, GRIP, 0.0], ["slick", SLICK, SLICK, 0.0]]:
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter(&"walk", tone[1])
		material.set_shader_parameter(&"other", tone[2])
		material.set_shader_parameter(&"facet", tone[3])
		tones[tone[0]] = material
	var crown := ShaderMaterial.new()
	crown.shader = Shader.new()
	crown.shader.code = CROWN
	tones["crown"] = crown
	# 놓인 물건은 먹과 분필 두 가지를 함께 쓴다. 밝은 바닥과 어두운 사면 어느 쪽 앞에서도 한쪽은 남는다.
	tones["ink"] = _plain(0.13)
	tones["chalk"] = _plain(0.93, 0.12)
	tones["glow"] = _plain(1.0, 1.0)
	tones["reed"] = _plain(0.45)
	return tones


static func _plain(value: float, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(value, value, value)
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.emission_enabled = glow > 0.0
	material.emission = Color(glow, glow, glow)
	return material


# 지형 ---------------------------------------------------------------------

static func _terrain(piece: Node3D, ground: RefCounted, tone: Material) -> Node3D:
	var soups: Array[PackedVector3Array] = []
	for holder: CollisionShape3D in _holders(piece):
		soups.append((holder.shape as ConcavePolygonShape3D).get_faces())
	var grid := Grid.new(ground)
	var weave := func(n: int) -> Array:
		return grid.weave(soups[n])
	var skin := Node3D.new()
	for arrays: Array in _spread(soups.size(), weave):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		skin.add_child(_solid(mesh, tone))
	return skin


## 충돌 물체마다 면을 그대로 옮긴 그물 하나. 모난 면이 살아야 고깔과 부채의 옆면과 밑면이 갈려 보인다.
static func _shell(piece: Node3D, tones: Dictionary) -> Node3D:
	var skin := Node3D.new()
	for holder: CollisionShape3D in _holders(piece):
		var shape := holder.shape as ConcavePolygonShape3D
		if shape == null:
			push_warning("blockout: 삼각면이 아닌 충돌은 그리지 않는다. art 장면을 함께 넣는다: %s" % piece.name)
			continue
		var place := piece.global_transform.affine_inverse() * holder.global_transform
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		tool.set_color(Color.WHITE)  # SURFACE가 AO로 읽는다. 비워 두면 그늘이 검게 죽을 수 있다
		for point: Vector3 in place * shape.get_faces():
			tool.add_vertex(point)
		tool.generate_normals()
		var tone: Material = tones.get(String(holder.get_parent().name), tones["solid"])
		skin.add_child(_solid(tool.commit(), tone))
	return skin


static func _holders(piece: Node3D) -> Array[Node]:
	return piece.find_children("*", "CollisionShape3D", true, false)


# 대역 ---------------------------------------------------------------------

## 몸은 PLAYER의 pose.gd가 실제 접점에 손발을 놓아 그린다. 그 파일을 쓸 수 없으면 캡슐만 한 기둥으로 자리를 보인다.
static func _body(tones: Dictionary) -> Node3D:
	var pose := load(POSE_PATH) as GDScript
	if pose != null and pose.can_instantiate():
		return pose.new()
	push_error("blockout: 손발 없이 몸의 자리만 그린다. 쓸 수 없는 파일: %s" % POSE_PATH)
	var skin := Proxy.new()
	skin.put(_post(0.35, 0.35, 1.8, tones["chalk"]), Vector3(0.0, 0.9, 0.0))
	return skin


## 물건이 무엇이고 지금 어떤 상태인지만 알린다. 앞은 -Z이고 원점은 바닥이다. start와 hint는 보이지 않는다.
static func _stand_in(piece: Node3D, kind: String, tones: Dictionary) -> Proxy:
	var skin := Proxy.new()
	var ink: Material = tones["ink"]
	var chalk: Material = tones["chalk"]
	match kind:
		"portal", "gate":  # 문턱의 폭을 두 기둥으로 보인다. 관문은 높고 들보가 있으며 조건을 채우면 빗장이 풀린다
			var tall := 5.0 if kind == "gate" else 2.6
			var half: float = piece.row["w"] * 0.5
			for side: float in [-half, half]:
				skin.put(_post(tall * 0.08, tall * 0.06, tall + 1.0, ink), Vector3(side, (tall - 1.0) * 0.5, 0.0))
				skin.put(_ball(tall * 0.16, tall * 0.1, chalk), Vector3(side, tall, 0.0))
			if kind == "gate":
				skin.put(_slab(Vector3(half * 2.0 + 1.4, 0.4, 0.5), ink), Vector3(0.0, tall - 0.5, 0.0))
				skin.put(_slab(Vector3(half * 2.0, 0.2, 0.16), chalk), Vector3(0.0, 1.2, 0.0), ["shut"])
		"prayer":
			skin.put(_slab(Vector3(1.0, 0.08, 0.8), ink), Vector3(0.0, 0.04, 0.0))
			skin.put(_slab(Vector3(0.6, 1.1, 0.16), chalk), Vector3(0.0, 0.55, -1.0))
			skin.put(_lamp(6.0, 0.7), Vector3(0.0, 1.5, -0.5))
		"plinth":  # 깔린 기단 위로 쌓은 돌의 수만큼 층이 는다. 넷이면 모두 다섯 층이다
			skin.put(_post(0.75, 0.68, 0.34, ink), Vector3(0.0, 0.1, 0.0))
			for n: int in range(1, 5):
				var seen: Array = ["1", "2", "3", "4"].slice(n - 1)
				skin.put(_ball(1.16 - n * 0.16, 0.3, chalk), Vector3(0.0, 0.14 + n * 0.25, 0.0), seen)
		"stone":
			skin.put(_ball(0.6, 0.38, chalk), Vector3(0.0, 0.17, 0.0))
			skin.put(_post(0.305, 0.305, 0.05, ink), Vector3(0.0, 0.17, 0.0))
		"loot":
			skin.put(_post(0.24, 0.2, 0.08, ink), Vector3(0.0, 0.04, 0.0))
			_stand_in_item(skin, piece.row["item"], ink, chalk)
		"fox":
			_stand_in_fox(skin, String(piece.name), tones)
		"npc":  # 장인. 앞에 놓인 모루가 보는 쪽을 알린다
			skin.put(_post(0.34, 0.2, 1.3, ink), Vector3(0.0, 0.65, 0.0))
			skin.put(_ball(0.3, 0.34, chalk), Vector3(0.0, 1.45, 0.0))
			skin.put(_post(0.36, 0.03, 0.2, ink), Vector3(0.0, 1.66, 0.0))
			skin.put(_slab(Vector3(0.6, 0.4, 0.35), chalk), Vector3(0.0, 0.2, -0.8))
		"fire":
			_stand_in_fire(skin, piece, tones)
		"dummy":  # 서 있으면 멀쩡하고, 멈춘 동안 뒤로 젖혀지며 머리 위에 고리가 뜬다
			for lean: float in [0.0, 14.0]:
				var post := Proxy.new()
				post.rotation_degrees = Vector3(lean, 0.0, 0.0)
				post.put(_post(0.35, 0.3, 1.8, ink), Vector3(0.0, 0.9, 0.0))
				post.put(_post(0.35, 0.35, 0.14, chalk), Vector3(0.0, 1.35, 0.0))
				if lean > 0.0:
					post.put(_ring(0.42, tones["glow"]), Vector3(0.0, 2.1, 0.0))
				skin.put(post, Vector3.ZERO, ["stunned"] if lean > 0.0 else ["idle"])
		"lever":
			skin.put(_slab(Vector3(0.24, 0.8, 0.24), ink), Vector3(0.0, 0.4, 0.0))
			for lean: float in [-40.0, 40.0]:
				var arm := Proxy.new()
				arm.rotation_degrees = Vector3(lean, 0.0, 0.0)
				arm.put(_post(0.04, 0.05, 0.7, chalk), Vector3(0.0, 0.35, 0.0))
				skin.put(arm, Vector3(0.0, 0.75, 0.0), ["open"] if lean < 0.0 else ["shut"])
	return skin


static func _stand_in_item(skin: Proxy, item: String, ink: Material, chalk: Material) -> void:
	match item:
		"gotgam":  # 납작한 열매와 꼭지
			skin.put(_ball(0.36, 0.22, chalk), Vector3(0.0, 0.19, 0.0))
			skin.put(_post(0.03, 0.02, 0.12, ink), Vector3(0.0, 0.34, 0.0))
		"herb":  # 벌어진 잎 세 장
			for turn: float in [0.0, 120.0, 240.0]:
				var leaf := _post(0.05, 0.0, 0.42, chalk)
				leaf.rotation_degrees = Vector3(26.0, turn, 0.0)
				skin.put(leaf, Vector3(0.0, 0.26, 0.0))
		"sansam":  # 아래로 갈라진 뿌리와 잎
			for turn: float in [0.0, 120.0, 240.0]:
				var root := _post(0.0, 0.07, 0.36, chalk)
				root.rotation_degrees = Vector3(16.0, turn, 0.0)
				skin.put(root, Vector3(0.0, 0.24, 0.0))
			skin.put(_ball(0.22, 0.1, ink), Vector3(0.0, 0.46, 0.0))


## 숨어 있을 때는 억새 위로 꼬리만 나온다. 찾으면 억새가 걷히고 여우가 드러난다.
static func _stand_in_fox(skin: Proxy, id: String, tones: Dictionary) -> void:
	var ink: Material = tones["ink"]
	var chalk: Material = tones["chalk"]
	skin.put(_reeds(id, tones["reed"]), Vector3.ZERO, ["hidden"])
	var tail := Proxy.new()
	tail.put(_ball(0.2, 0.8, chalk), Vector3(0.0, 0.4, 0.0))
	tail.put(_ball(0.32, 0.8, chalk), Vector3(0.0, 0.95, 0.0))
	tail.put(_ball(0.14, 0.3, ink), Vector3(0.0, 1.4, 0.0))
	skin.tail = tail
	skin.put(tail, Vector3(0.0, 0.2, 0.0), ["hidden"])
	var fox := Proxy.new()
	fox.put(_ball(0.42, 0.72, chalk), Vector3(0.0, 0.36, 0.0))
	fox.put(_ball(0.34, 0.3, chalk), Vector3(0.0, 0.8, -0.12))
	for side: float in [-0.1, 0.1]:
		fox.put(_post(0.06, 0.0, 0.18, ink), Vector3(side, 1.0, -0.1))
	var brush := _ball(0.26, 0.8, chalk)
	brush.rotation_degrees = Vector3(50.0, 0.0, 0.0)
	fox.put(brush, Vector3(0.0, 0.32, 0.45))
	skin.put(fox, Vector3.ZERO, ["found"])


## 가는 줄기만 세운 풀숲. 부딪히지 않으며 지형의 윤곽을 가릴 만큼 높거나 넓지 않다.
static func _reeds(id: String, tone: Material) -> MultiMeshInstance3D:
	var blade := CylinderMesh.new()
	blade.bottom_radius = 0.035
	blade.top_radius = 0.0
	blade.height = 1.0
	blade.radial_segments = 4
	blade.rings = 1
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.mesh = blade
	field.instance_count = 110
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for n: int in field.instance_count:
		var spot := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 1.9
		var tall := rng.randf_range(1.0, 1.35)
		var lean := Basis.from_euler(Vector3(rng.randf_range(-0.16, 0.16), 0.0, rng.randf_range(-0.16, 0.16)))
		field.set_instance_transform(n, Transform3D(
				lean * Basis.from_scale(Vector3(1.0, tall, 1.0)), Vector3(spot.x, tall * 0.5 - 0.15, spot.y)))
	var reeds := MultiMeshInstance3D.new()
	reeds.multimesh = field
	reeds.material_override = tone
	return reeds


## 차면 fire.gd가 불씨가 튄 쪽을 앞으로 돌린다. 튄 자리는 실제로 표적을 멈추는 거리와 각도까지만 놓는다.
static func _stand_in_fire(skin: Proxy, piece: Node3D, tones: Dictionary) -> void:
	for turn: float in [0.0, 60.0, 120.0]:
		var stick := _post(0.07, 0.07, 1.0, tones["ink"])
		stick.rotation_degrees = Vector3(0.0, turn, 90.0)
		skin.put(stick, Vector3(0.0, 0.08, 0.0))
	skin.put(_post(0.3, 0.0, 0.9, tones["glow"]), Vector3(0.0, 0.55, 0.0), ["lit"])
	skin.put(_lamp(8.0, 0.9), Vector3(0.0, 1.0, 0.0), ["lit"])
	var rule: Dictionary = (piece.get_script() as GDScript).get_script_constant_map()
	var reach: float = rule.get("REACH", 7.0)
	var spread: float = rule.get("SPREAD_DEG", 35.0)
	skin.embers = Node3D.new()
	for far: float in [0.45, 0.72, 1.0]:
		for side: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var ember := _ball(0.16, 0.16, tones["glow"])
			var away := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(side * spread))
			ember.position = away * reach * far + Vector3.UP * 0.12
			skin.embers.add_child(ember)
	skin.put(skin.embers, Vector3.ZERO)
	skin.embers.hide()


static func _post(bottom: float, top: float, tall: float, tone: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = tall
	mesh.radial_segments = 10
	mesh.rings = 1
	return _solid(mesh, tone)


static func _ball(wide: float, tall: float, tone: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = wide * 0.5
	mesh.height = tall
	mesh.radial_segments = 12
	mesh.rings = 6
	return _solid(mesh, tone)


static func _slab(size: Vector3, tone: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _solid(mesh, tone)


static func _ring(radius: float, tone: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.05
	mesh.outer_radius = radius
	mesh.rings = 20
	mesh.ring_segments = 6
	return _solid(mesh, tone)


static func _solid(mesh: Mesh, tone: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = tone
	return part


static func _lamp(reach: float, power: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.omni_range = reach
	lamp.light_energy = power
	lamp.light_specular = 0.0
	return lamp


# 하늘 ---------------------------------------------------------------------

## 고른 하늘과 고정된 빛 둘. 하늘과 안개의 밝기가 같아 능선이 멀수록 하늘에 녹고 겹친 순서가 읽힌다.
static func _sky(data: Dictionary, ground: RefCounted, tone: Material) -> Node3D:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = HAZE
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color.WHITE
	air.ambient_light_energy = 0.65
	air.fog_enabled = true
	air.fog_light_color = HAZE
	air.fog_density = 0.0016  # 100 m에서 15%, 300 m에서 38%, 600 m에서 62%
	var world := WorldEnvironment.new()
	world.environment = air

	var sun := _beam(SUN_BEARING, 46.0, 1.0)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.85
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 240.0
	# 해를 등진 벽에서도 솟은 바위의 옆면이 갈려 보이게 하는 반대쪽 빛. 그림자는 없다.
	var fill := _beam(SUN_BEARING + 160.0, 24.0, 0.3)

	var sky := Node3D.new()
	for node: Node in [world, sun, fill, _distance(data, ground, tone)]:
		sky.add_child(node)
	return sky


## bearing은 빛이 오는 쪽을 북쪽에서 시계 방향으로 잰 방위, high는 고도각이다.
static func _beam(bearing: float, high: float, energy: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-high, 180.0 - bearing, 0.0)
	light.light_energy = energy
	light.light_specular = 0.0
	return light


## bounds 밖 300 m. 맵 끝의 낭떠러지와 빈 하늘을 막는 덩어리이며 충돌과 그림자가 없다.
## 가까이는 지면 규칙을 그대로 잇고, 멀어질수록 같은 높이의 산이 겹겹이 이어진다.
## 산속의 체감은 맵 안의 지형이 맡는다. 여기를 높여 맵의 얕은 골을 가리지 않는다.
static func _distance(data: Dictionary, ground: RefCounted, tone: Material) -> MeshInstance3D:
	var bounds: Rect2 = data["bounds"]
	var base: float = data["base_y"]
	var peak := base
	for ridge: Dictionary in data["ridges"]:
		for point: Array in ridge["pts"]:
			peak = maxf(peak, point[1])
	var folds := FastNoiseLite.new()
	folds.seed = hash(data["map"]) % 10007
	folds.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	folds.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	folds.fractal_octaves = 3
	folds.frequency = 1.0 / 280.0

	# 격자선이 bounds의 변을 정확히 지나므로 맵 안을 덮는 면이 생기지 않는다
	var xs := _lines(bounds.position.x, bounds.end.x)
	var zs := _lines(bounds.position.y, bounds.end.y)
	var inner := bounds.grow(-0.1)
	var survey := func(j: int) -> PackedVector3Array:
		var row := PackedVector3Array()
		for x: float in xs:
			var spot := Vector2(x, zs[j])
			var gap := spot.distance_to(spot.clamp(bounds.position, bounds.end))
			var y := base
			if gap > 0.0:
				var fold := 0.5 + 0.35 * folds.get_noise_2d(x, zs[j])
				y += (peak - base) * fold * (0.65 + 0.5 * gap / FAR_SPAN) * smoothstep(0.0, 120.0, gap)
				if gap < FAR_JOIN:
					var near: float = ground.height(x, zs[j])
					y = maxf(y, lerpf(near, base, smoothstep(FAR_JOIN * 0.5, FAR_JOIN, gap)))
			elif not inner.has_point(spot):
				# 성긴 격자가 맵의 가장자리보다 낮게 시작해야 그 사이로 하늘이 새지 않는다
				y = ground.height(x, zs[j]) - 4.0
			row.append(Vector3(x, y, zs[j]))
		return row

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(Color.WHITE)
	for row: PackedVector3Array in _spread(zs.size(), survey):
		for point: Vector3 in row:
			tool.add_vertex(point)
	var wide := xs.size()
	for j: int in zs.size() - 1:
		for i: int in wide - 1:
			if inner.has_point(Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.5):
				continue
			var at := j * wide + i
			for corner: int in [at, at + 1, at + wide + 1, at, at + wide + 1, at + wide]:
				tool.add_index(corner)
	tool.generate_normals()
	var far := MeshInstance3D.new()
	far.name = "Distance"
	far.mesh = tool.commit()
	far.material_override = tone
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return far


static func _lines(from: float, to: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var steps := roundi(FAR_SPAN / FAR_STEP)
	for n: int in range(steps, 0, -1):
		out.append(from - n * FAR_STEP)
	var parts := maxi(ceili((to - from) / FAR_STEP), 1)
	for n: int in parts + 1:
		out.append(lerpf(from, to, float(n) / parts))
	for n: int in range(1, steps + 1):
		out.append(to + n * FAR_STEP)
	return out


## work(0)부터 work(count - 1)까지를 여러 스레드로 나눠 돌리고 결과를 순서대로 준다.
static func _spread(count: int, work: Callable) -> Array:
	var out := []
	out.resize(count)
	if count == 0:
		return out
	var lock := Mutex.new()
	var one := func(n: int) -> void:
		var made: Variant = work.call(n)
		lock.lock()
		out[n] = made
		lock.unlock()
	WorkerThreadPool.wait_for_group_task_completion(
			WorkerThreadPool.add_group_task(one, count, -1, true, "blockout"))
	return out
