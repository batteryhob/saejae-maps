extends RefCounted
## 나무 밑동이 딛는 땅. 지면의 높이 격자를 그림 한 장에 적어 줄기의 물감에 건다. 앉히는 셈은 shaders/rooting.gdshaderinc가
## 하므로 심은 자리, 자세, 그물은 어느 거리에서나 그대로다. 맵마다 한 벌이고 지형과 충돌은 읽기만 한다.

const APART := 2.0 # 격자보다 이만큼 높이 선 나무는 벽 꼭대기 같은 딴 바닥을 딛는다(m)
const REACH := 3.0 # 그런 나무의 밑동이 읽는 거리. 가장 긴 뿌리에 격자 한 칸을 더했다. 이만큼 아래까지 바닥을 찾는다(m)

var _ground
var _land: Image
var _sheet: ImageTexture


func _init(ground) -> void:
	_ground = ground
	_land = Image.create_from_data(ground.size.x, ground.size.y, false, Image.FORMAT_RF, ground.heights.to_byte_array())
	_sheet = ImageTexture.create_from_image(_land)


## 줄기의 물감에 땅을 건다. 먹 사본은 걸려 있는 값을 옮겨 가므로 ink.gd의 back()보다 먼저 부른다.
func dress(bark: ShaderMaterial) -> void:
	bark.set_shader_parameter("root_land", _sheet)
	bark.set_shader_parameter("root_grid", Vector3(_ground.origin.x, _ground.origin.y, _ground.cell))


## 딴 바닥에 선 나무면 둘레의 격자점에 그 충돌면의 높이를 대신 적는다. 벽 밑의 골짜기에는 이 점을 읽는 나무가 없다.
func stand(foot: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	if foot.y - _ground.height(foot.x, foot.z) < APART:
		return
	if is_nan(_floor(foot, space)):
		push_error("Missing root support at %s" % foot)
		return
	var at: Vector2 = Vector2(foot.x, foot.z) - _ground.origin
	var low := Vector2i(((at - Vector2.ONE * REACH) / _ground.cell).floor()).max(Vector2i.ZERO)
	var high := Vector2i(((at + Vector2.ONE * REACH) / _ground.cell).ceil()).min(_land.get_size() - Vector2i.ONE)
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var spot: Vector2 = _ground.origin + Vector2(x, z) * _ground.cell
			var top := _floor(Vector3(spot.x, foot.y, spot.y), space)
			_land.set_pixel(x, z, Color(foot.y - REACH if is_nan(top) else top, 0.0, 0.0))
	_sheet.update(_land)


static func _floor(at: Vector3, space: PhysicsDirectSpaceState3D) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * APART, at + Vector3.DOWN * REACH, 1))
	return NAN if hit.is_empty() else hit.position.y
