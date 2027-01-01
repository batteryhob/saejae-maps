extends RefCounted
## 지형에 길의 농도와 접지 위치만 넘긴다. 흙·풀·눈·그늘의 채색은 그 맵의 길이 맡는다.
enum Site { PAVILION, SHRINE, LAMP, POST, GUARDIAN }
const RADIUS := [4.6, 2.45, 1., .50, .58]
const CELL := 4.0
const KEY := &"ground_wear"

var _origin: Vector2
var _table: Image
var _map: ImageTexture
var _count := 0
var _pending := false


# 땅과 지물이 어느 순서로 올라와도 같은 맵에서 한 장을 쓴다.
static func _of(stage: Node):
	if not stage.has_meta(KEY):
		stage.set_meta(KEY, new(stage.data.bounds))
	return stage.get_meta(KEY)


static func bind(land: ShaderMaterial, stage: Node) -> void:
	land.set_shader_parameter("wear_map", _of(stage)._map)


static func lay(host: Node3D, stage: Node, site: Site) -> void:
	_of(stage)._add(host.global_transform, site)


func _init(bounds: Rect2) -> void:
	_origin = bounds.position
	# 0·1행은 지물의 위치와 역변환, 2행부터는 4m 칸마다 그 위치를 덮는 지물 번호.
	var size := Vector2i((bounds.size / CELL).ceil())
	_table = Image.create_empty(maxi(32, size.x), size.y + 2, false, Image.FORMAT_RGBAF)
	_map = ImageTexture.create_from_image(_table)


func _add(pose: Transform3D, site: Site) -> void:
	if _count + 1 >= _table.get_width():
		push_error("발치 등록 공간 부족")
		return
	_count += 1
	var at := pose.origin
	var inv := pose.basis.inverse()
	_table.set_pixel(_count, 0, Color(at.x, at.y, at.z, site + 1))
	_table.set_pixel(_count, 1, Color(inv.x.x, inv.z.x, inv.x.z, inv.z.z))
	var radius: Vector2 = Vector2.ONE * RADIUS[site] * pose.basis.x.length()
	var center := Vector2(at.x, at.z) - _origin
	var lo := Vector2i(((center - radius) / CELL).floor()).max(Vector2i.ZERO)
	var hi := Vector2i(((center + radius) / CELL).ceil()).min(_table.get_size() - Vector2i(0, 2))
	for z in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			var ids := _table.get_pixel(x, z + 2)
			if ids.a > 0.:
				push_error("발치가 한 칸에 다섯 이상 겹침 " + str(at))
				continue
			_table.set_pixel(x, z + 2, Color(_count, ids.r, ids.g, ids.b))
	if not _pending:
		_pending = true
		_publish.call_deferred()


func _publish() -> void:
	_map.update(_table)
	_pending = false
