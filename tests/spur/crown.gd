extends "watch_base.gd"
## 물길 도구의 watch.gd(여기서는 watch_base.gd)가 적는 것에 더해, 소나무 수관과 바위가 화면과 시선을 가린 정도를 틱마다 적는다.
## 수관과 암반을 세운 검사 사본에서 eye.py --crown이 부른다.
##
## 게임의 수관은 레이어가 비어 있어 광선에 걸리지 않는다. 여기서만 아무도 쓰지 않는 레이어를 켜서 찾는다. 몸과 카메라의 충돌은 그대로다.
## 게임은 카메라에서 1.5 m 안의 수관을 지우고 5 m까지 점점이 되살린다(src/view/blockout.gd의 CROWN). 가린 정도도 그 식으로 센다.
## 앞면만 그리므로 수관 속에 든 카메라는 그 수관에 가리지 않는다. 광선도 앞면에만 걸린다.
##
## leaf.jsonl 한 줄은 [틱, 몸이 가린 정도, 화면에서 수관의 비율, 화면에서 검사용 바위의 비율, [[볼 자리의 번호, 가린 정도, 수관 id, 바위 id], …]]다.
## 화면의 비율은 EVERY틱마다 재고 그 사이에는 null이다.

const LEAF := 1 << 19
const CLEAR := 1.5
const SOLID := 5.0
const GRID := Vector2i(16, 9)
const EVERY := 6
const FAR := 400.0
const BODY: Array[float] = [1.65, 1.25, 0.9, 0.3]  # 발바닥에서 머리, 가슴, 골반, 정강이까지
const TRIAL := "try"  # 검사용으로 세운 것은 id에 이 글자가 든다

var leaves: FileAccess
var veil := PhysicsRayQueryParameters3D.new()
var beam := PhysicsRayQueryParameters3D.new()


func _pulse(actions: Dictionary, allow_cross := false) -> void:
	await super(actions, allow_cross)
	if failure or paused or not last_frame.has("pos") or journey.get("traveling"):
		return
	var cam := root.get_camera_3d()
	if not cam or not is_instance_valid(actor):
		return
	if not leaves:
		leaves = FileAccess.open(out + "/leaf.jsonl", FileAccess.WRITE)
		veil.collision_mask = LEAF
		beam.collision_mask = 1
		beam.exclude = [actor.get_rid()]
		for crown: Node in root.find_children("crown", "StaticBody3D", true, false):
			crown.set("collision_layer", LEAF)
	var space := cam.get_world_3d().direct_space_state
	var eye := cam.global_position
	var page := root.get_visible_rect()
	var body := 0.0
	for up in BODY:
		body += _veiled(space, eye, actor.global_position + Vector3.UP * up)[0] / BODY.size()
	var shares := [null, null]
	if tick % EVERY == 0:
		shares = _page(space, cam, page)
	var hid := []
	for i in goals.size():
		var at := Vector3(goals[i][0], goals[i][1], goals[i][2])
		if cam.is_position_behind(at) or not page.has_point(cam.unproject_position(at)):
			continue
		var leaf := _veiled(space, eye, at)
		beam.from = eye
		beam.to = at
		var hit := space.intersect_ray(beam)
		var rock := ""
		if not hit.is_empty() and at.distance_to(hit.position) > NEAR_ENOUGH:
			rock = _name(hit.collider)
		if leaf[0] > 0.05 or not rock.is_empty():
			hid.append([i, snappedf(leaf[0], 0.01), leaf[1], rock])
	leaves.store_line(JSON.stringify([tick, snappedf(body, 0.01), shares[0], shares[1], hid]))


## 눈에서 at까지 수관이 가린 정도와 가장 짙게 가린 수관
func _veiled(space: PhysicsDirectSpaceState3D, eye: Vector3, at: Vector3) -> Array:
	var open := 1.0
	var most := 0.05
	var who := ""
	var way := eye.direction_to(at)
	veil.from = eye
	veil.to = at
	for i in 6:
		var hit := space.intersect_ray(veil)
		if hit.is_empty():
			break
		var thick := smoothstep(CLEAR, SOLID, eye.distance_to(hit.position))
		open *= 1.0 - thick
		if thick > most:
			most = thick
			who = _name(hit.collider)
		veil.from = hit.position + way * 0.05
	return [1.0 - open, who]


## 화면을 고르게 나눈 자리마다 광선을 놓아 수관과 검사용 바위가 차지한 비율을 잰다
func _page(space: PhysicsDirectSpaceState3D, cam: Camera3D, page: Rect2) -> Array:
	var leaf := 0.0
	var rock := 0.0
	for k in GRID.y:
		for i in GRID.x:
			var spot := page.position + page.size * Vector2((i + 0.5) / GRID.x, (k + 0.5) / GRID.y)
			var from := cam.project_ray_origin(spot)
			beam.from = from
			beam.to = from + cam.project_ray_normal(spot) * FAR
			var hit := space.intersect_ray(beam)
			var gone: float = _veiled(space, from, beam.to if hit.is_empty() else hit.position)[0]
			leaf += gone
			if not hit.is_empty() and TRIAL in _name(hit.collider):
				rock += 1.0 - gone
	var all := GRID.x * GRID.y
	return [snappedf(leaf / all, 0.001), snappedf(rock / all, 0.001)]


func _name(node: Object) -> String:
	return str(node.get_meta("id", "")) if node and str(node.get_meta("kind", "")) in ["boulder", "pine"] else ""
