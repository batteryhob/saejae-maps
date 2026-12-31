extends RefCounted
## 한 단에 두 토막씩 엇갈려 얹는다. 아래는 평평하고 위쪽은 쪼개진 결을 드러낸다.
## (장작 길이, 중심에서 나란한 두 장작까지 거리, 첫 단과 이루는 각)
const TIERS := [Vector3(.96, .18, 0), Vector3(.86, .165, 90), Vector3(.75, .125, 0)]
const RING := [Vector2(-1, -.62), Vector2(-1, .53), Vector2(-.76, .86),
		Vector2(-.23, 1.07), Vector2(.42, 1.01), Vector2(.79, .76),
		Vector2(1, .43), Vector2(1, -.57), Vector2(.48, -.88),
		Vector2(.12, -1.04), Vector2(-.55, -.95)]
const HALF := .061
const WIDTH := .078


static func stack() -> ArrayMesh:
	var draw := SurfaceTool.new()
	draw.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in TIERS.size():
		var tier: Vector3 = TIERS[row]
		var turn := Basis(Vector3.UP, deg_to_rad(tier.z))
		for side in [-1, 1]:
			var seed := row * 2 + (1 if side > 0 else 0)
			var mid := Vector3(.014 * side, .044 + row * .118, tier.y * side)
			_log(draw, Transform3D(turn, turn * mid), .5 * tier.x + side * .009, seed)
	draw.generate_normals()
	draw.index()
	return draw.commit()


# UV2에는 토막 번호와 단면 여부를 싣는다. 장작 끝선을 얇게 모따기하고 절단면만 따로 채색한다.
static func _log(draw: SurfaceTool, pose: Transform3D, length: float, seed: int) -> void:
	var rings := []
	var slices := [-length, -length + .012, -.36 * length, .32 * length, length - .013, length]
	for k in slices.size():
		var loop := PackedVector3Array()
		for j in RING.size():
			var rim: Vector2 = RING[j]
			var edge := k == 0 or k == slices.size() - 1
			var bevel := .89 if edge else 1.0
			var cut := .006 * sin(j * 3.7 + seed * 1.8 + (0.0 if k < 2 else 1.9)) if k < 2 or k >= 4 else 0.
			var radius := WIDTH * (1. + .052 * sin(j * 5.7 + seed * 2.8 + k * .6))
			loop.append(Vector3(slices[k] + cut, rim.x * HALF * bevel, rim.y * radius * bevel))
		rings.append(loop)
	draw.set_smooth_group(-1)
	for j in RING.size():
		var next := (j + 1) % RING.size()
		draw.set_uv2(Vector2(seed, 0))
		for k in slices.size() - 1:
			var a: Vector3 = rings[k][j]
			var b: Vector3 = rings[k + 1][j]
			var c: Vector3 = rings[k][next]
			var d: Vector3 = rings[k + 1][next]
			for v: Vector3 in [a, c, b, c, d, b]:
				var around := float(j if v == a or v == b else j + 1) / RING.size()
				draw.set_uv(Vector2(v.x, around))
				draw.add_vertex(pose * v)
		draw.set_uv2(Vector2(seed, 1))
		for sign_ in [-1, 1]:
			var loop: PackedVector3Array = rings[0 if sign_ < 0 else -1]
			var face := [Vector3(sign_ * length, 0, 0), loop[j], loop[next]]
			if sign_ < 0:
				face.reverse()
			for v: Vector3 in face:
				draw.set_uv(Vector2(v.y / HALF, v.z / WIDTH))
				draw.add_vertex(pose * v)
