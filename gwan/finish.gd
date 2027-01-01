extends RefCounted
## 다섯 문에 같은 정자 안료와 먹선을 적용한다. 부재는 모두 한 몸이라 먹선은 그 채의 바깥 윤곽에만 선다.
const Ink = preload("res://art/shared/season/ink.gd")
const Pigments = preload("res://jeongja/paint.gd")
const Mount = preload("res://jeongja/jeongja_fit.gd")
const STONE := [&"Wall", &"Arch", &"Vault", &"Parapet"]


## body: 문짝처럼 tower 밖에 따로 다는 부품까지 한 몸으로 잴 노드. 주지 않으면 tower 한 채다.
static func paint(tower: Node3D, body: Node3D = tower) -> Ink:
	var ink := Ink.new()
	for part: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Signboard" or part.name in Mount.OUTLINED or part.name in STONE:
			ink.trace(part, "boulder", false, body)
	Pigments.paint(tower)
	return ink


# 회전·배율을 적용한 문루 좌표에서 지면을 한 번 잰다. ±16 × ±9 안에 석축과
# 홍예 양쪽의 튀어나온 모서리까지 들어간다. 세 부재가 같은 높이 지도를 쓴다.
static func weather(tower: Node3D, ground: RefCounted) -> void:
	var radius := Vector2i(16, 9)
	var size := radius * 2 + Vector2i.ONE
	var bed := Image.create_empty(size.x, size.y, false, Image.FORMAT_RH)
	for z in size.y:
		for x in size.x:
			var at := tower.to_global(Vector3(x - radius.x, 0, z - radius.y))
			var rise: float = ground.height(at.x, at.z) - at.y
			bed.set_pixel(x, z, Color(rise, 0, 0))
	var grade := ImageTexture.create_from_image(bed)
	var grid := Vector3(1.0 / size.x, 1.0 / size.y, tower.global_basis.y.length())
	for name: NodePath in [^"Wall", ^"Arch", ^"Vault"]:
		var part := tower.get_node(name) as MeshInstance3D
		var paint := part.get_surface_override_material(0) as ShaderMaterial
		paint.set_shader_parameter("gate_grade", grade)
		paint.set_shader_parameter("gate_grid", grid)
