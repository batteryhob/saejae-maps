extends SceneTree
## 길바닥 위 모든 자리(1 m 간격, 폭 전체)에서 목표가 보이는지 실제 충돌체로 센다. 맵 상태는 바꾸지 않는다.
## 눈높이 1.6 m 시선과, 그 자리에서 목표를 향해 돌린 실제 게임 카메라 시선을 따로 센다.
## 사용: godot --headless --path <사본> --script <이 파일> -- <출력.json> <floor>=<목표>[,<floor>=<목표>...]
var level
var cam: Camera3D
var world: PhysicsDirectSpaceState3D

func _initialize() -> void:
	_start.call_deferred()

func _clear(p: Vector3, q: Vector3, own: Node) -> bool:
	var hit := world.intersect_ray(PhysicsRayQueryParameters3D.create(p, q, 1))
	if hit.is_empty():
		return true
	return own != null and (hit.collider == own or own.is_ancestor_of(hit.collider))

func _prop(id: String) -> Node:
	for node: Node in root.find_children("*", "", true, false):
		if node.has_meta(&"id") and str(node.get_meta(&"id")) == id:
			return node
	return null

## 너럭은 다각형 안을 1.5 m 격자로 본다.
func _pad(row: Dictionary, rec: Dictionary, base: Vector3, own: Node) -> void:
	var poly := PackedVector2Array()
	var box := Rect2(Vector2(row.poly[0][0], row.poly[0][1]), Vector2.ZERO)
	for corner: Array in row.poly:
		poly.append(Vector2(corner[0], corner[1]))
		box = box.expand(poly[-1])
	var z := box.position.y
	while z <= box.end.y:
		var x := box.position.x
		while x <= box.end.x:
			if Geometry2D.is_point_in_polygon(Vector2(x, z), poly):
				var over := Vector3(x, row.y, z)
				var down := world.intersect_ray(PhysicsRayQueryParameters3D.create(over + Vector3.UP * 5.0, over - Vector3.UP * 4.0, 1))
				if not down.is_empty():
					_look(rec, down.position, base, own, 0.0, 0)
			x += 1.5
		z += 1.5

func _look(rec: Dictionary, foot: Vector3, base: Vector3, own: Node, run: float, k: int) -> void:
	rec.samples += 1
	cam.snap(atan2(foot.x - base.x, foot.z - base.z), foot + Vector3.UP * 1.25)
	var eye_seen := false
	var cam_seen := false
	for h: float in [0.35, 0.7, 1.0, 1.4]:
		var q := base + Vector3.UP * h
		eye_seen = eye_seen or _clear(foot + Vector3.UP * 1.6, q, own)
		cam_seen = cam_seen or _clear(cam.global_position, q, own)
	var spot := [snappedf(foot.x, 0.1), snappedf(foot.z, 0.1), snappedf(run, 0.1), k]
	if eye_seen:
		rec.eye += 1
		rec.eye_at.append(spot)
	if cam_seen:
		rec.camera += 1
		rec.camera_at.append(spot)

func _start() -> void:
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://maps/g.tscn")
	await scene_changed
	level = current_scene
	for i in 90:
		await physics_frame
	world = level.get_world_3d().direct_space_state
	cam = load("res://src/player/camera.gd").new()
	root.add_child(cam)
	cam.current = true
	var args := OS.get_cmdline_user_args()
	var Ground: Script = load("res://src/geo/ground.gd")
	var out := []
	for pair: String in args[1].split(","):
		var fid := pair.get_slice("=", 0)
		var tid := pair.get_slice("=", 1)
		var row: Dictionary = {}
		for f: Dictionary in level.data.floors:
			if f.id == fid:
				row = f
		var base: Vector3 = level.anchor(tid)
		var own := _prop(tid)
		var rec := {"floor": fid, "target": tid, "at": [base.x, base.y, base.z], "samples": 0, "eye": 0, "camera": 0, "eye_at": [], "camera_at": []}
		if not row.has("pts"):
			_pad(row, rec, base, own)
			print("EXPOSE ", fid, " -> ", tid, " own=", own != null, " samples=", rec.samples, " eye=", rec.eye, " camera=", rec.camera)
			out.append(rec)
			continue
		for step: PackedFloat32Array in Ground.trace(row.pts, 1.0):
			var here := Vector3(step[0], step[1], step[2])
			var way := Vector3.ZERO
			for other: PackedFloat32Array in Ground.trace(row.pts, 1.0):
				if other[3] > step[3] + 0.4:
					way = Vector3(other[0], 0, other[2]) - Vector3(here.x, 0, here.z)
					break
			if way == Vector3.ZERO:
				continue
			var side := way.normalized().cross(Vector3.UP)
			for k: int in range(-int(step[4]), int(step[5]) + 1):
				var over := here + side * k
				var down := world.intersect_ray(PhysicsRayQueryParameters3D.create(over + Vector3.UP * 5.0, over - Vector3.UP * 4.0, 1))
				if down.is_empty():
					continue
				_look(rec, down.position, base, own, step[3], k)
		print("EXPOSE ", fid, " -> ", tid, " own=", own != null, " samples=", rec.samples, " eye=", rec.eye, " camera=", rec.camera)
		out.append(rec)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()
