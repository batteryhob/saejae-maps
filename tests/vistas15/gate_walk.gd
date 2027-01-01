extends "deck_walk.gd"
## Walk the existing trail between the lanterns and return by the same route.
## Only the initial pose is placed. Let the actual gate Area3D emit the signal.
const Sections = preload("cross_sections.gd")
# C crosses the freestanding gate after its mist clears. O follows the knife ridge.
const ENDPOINTS := {
	"c": [Vector2(-29, -604), Vector2(-26.6, -597.6), Vector2(-20, -586), Vector2(-8, -580)],
	"o": [Vector2(203, 67), Vector2(193, 62), Vector2(183, 58), Vector2(166.4, 46.48)],
}
var reached := 0


func run() -> void:
	var journey := root.get_node("Journey")
	journey.connect(&"boss_reached", func(): reached += 1)
	var errors := 0
	for key in "colfi":
		if change_scene_to_file("res://maps/%s.tscn" % key) != OK:
			quit(2)
			return
		await scene_changed
		var stage = current_scene
		if not stage.snapshot().playable:
			await stage.playable
		var boss: Area3D = stage.get_node("Props/BOSS")
		var stats := {"key":key, "ticks":0, "wall":0, "air":0}
		var path := PackedVector3Array()
		var axis: Array = ENDPOINTS[key] if ENDPOINTS.has(key) else Sections.AXES[key]
		for point: Vector2 in axis:
			path.push_back(Vector3(point.x, stage.ground.height(point.x, point.y), point.y))
		var player: CharacterBody3D = stage.player
		player.place(Transform3D(Basis.looking_at((path[2]-path[3]).slide(Vector3.UP).normalized()), path[3]))
		for i in 30:
			await physics_frame
		reached = 0
		var ok := player.is_on_floor() and _check_road(stage, boss, stats)
		if key == "c":
			ok = ok and boss.state() == "shut"
			journey.mark("lesson", "climb")
		for item in Sections.ITEMS.get(key, []):
			ok = ok and boss.state() == "shut" and reached == 0
			journey.mark("taken", item)
		for index in [2,1,0,1,2,3]:
			if not await walk(player, path[index], stats):
				ok = false
				stats.stopped_at = index
				break
			if index == 0:
				ok = ok and reached == 1
				if key == "c":
					stats.mist = boss.get_node("Skin/Veils").get_child(0).material_override.get_shader_parameter("opening")
					ok = ok and is_equal_approx(stats.mist, 1.0)
				else:
					stats.angle = boss.get_node("Skin/Doors/Left").rotation_degrees.y
					ok = ok and absf(stats.angle - 88.0) < 0.01
		stats.signals = reached
		stats.finish = player.global_position
		stats.ok = ok and boss.state() == "open" and reached == 1 and stats.wall == 0 and stats.air == 0
		print("GATE_WALK ", JSON.stringify(stats))
		if not stats.ok:
			errors += 1
	quit(1 if errors else 0)


# 문턱에서 26 m까지 다시 벽이 생기지 않아야 한다. 길 양쪽은 석축 외곽까지 산에 묻는다.
# 등성이의 높이만 낮춰도 통과하는 검사가 되지 않게 길의 중심선과 홍예 폭, 양끝을 따로 잰다.
func _check_road(stage, boss: Area3D, stats: Dictionary) -> bool:
	var key: String = stats.key
	var width: float = boss.get_node("Skin").passage_width()
	var flank: float = {"c":8.0, "f":11.7, "i":15.4, "l":17.2, "o":13.7}[key]
	var space := boss.get_world_3d().direct_space_state
	var base := boss.global_position
	var rise := 0.0
	for n in range(53):
		var center := boss.to_global(Vector3(0, 0, -0.5 * n))
		rise = maxf(rise, stage.ground.height(center.x, center.z) - base.y)
	var cover := INF
	var grade := 0.0
	var field = stage.piece("ground").get_node("Skin/SeasonStudy")
	var worn := 1.0
	for side: float in [-1.0, 1.0]:
		var shoulder := boss.to_global(Vector3(side * flank, 0, 0))
		cover = minf(cover, stage.ground.height(shoulder.x, shoulder.z) - base.y)
		# 1 m 격자 위의 길빛. 예전 고정 반경(3.05 m)으로 돌아가면 이 자리까지 닿지 않는다.
		var sample := boss.to_global(Vector3(side * width * 0.32, 0, 0))
		worn = minf(worn, field._reserve_cell(Vector2(sample.x, sample.z)).r)
		for step in range(1 if key == "c" else 10):
			var p := boss.to_global(Vector3(side * width * 0.41, 0, -step))
			grade = maxf(grade, absf(stage.ground.height(p.x, p.z) - base.y))
	stats.peak = rise
	stats.cover = cover
	stats.crossfall = grade
	stats.trail = worn
	var ok := rise < 1.6 and cover > 2.5 and grade < 0.68 and worn > 0.44
	if key == "o":
		ok = _check_summit(stage.ground, boss, stats) and ok
	# 기존 보스전 입구부터 길 건너편까지 몸과 카메라에 걸리는 막이가 없어야 한다.
	for lane: float in [-0.25, 0.0, 0.25]:
		var a := boss.to_global(Vector3(width * lane, 1.35, 0))
		var b := boss.to_global(Vector3(width * lane, 1.35, -10.0))
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1 | 16)).is_empty():
			return false
	var near := boss.to_global(Vector3(0, 1.0, -9))
	var far := boss.to_global(Vector3(0, 1.0, -24))
	var stop := space.intersect_ray(PhysicsRayQueryParameters3D.create(near, far, 16))
	if stop.is_empty() or stop.collider != stage.get_node_or_null("PassBoundary"):
		return false
	stats.limit = -boss.to_local(stop.position).z
	ok = ok and stop.collider.collision_layer == 16 and stats.limit > 10.0 and stats.limit < 23.0
	return ok


# 석축 끝 한 점만 높고 곧바로 떨어지는 얇은 능선은 정면에서 빈 하늘로 보인다.
# 문봉 왼쪽의 앞모서리부터 산등성이까지 이어져야 하며 아래 학둥지턱은 열어 둔다.
func _check_summit(ground, boss: Area3D, stats: Dictionary) -> bool:
	var shoulder := INF
	for z in [0, 4, 7]:
		for x in range(14, (18 if z == 7 else 22) + 1):
			var p := boss.to_global(Vector3(-x, 0, z))
			shoulder = minf(shoulder, ground.height(p.x, p.z) - p.y)
	var crest := boss.to_global(Vector3(-25, 0, -5))
	var hollow := boss.to_global(Vector3(-32, 0, 7))
	stats.shoulder = shoulder
	stats.crest = ground.height(crest.x, crest.z) - crest.y
	stats.hollow = hollow.y - ground.height(hollow.x, hollow.z)
	var left_ok: bool = shoulder > 2.5 and stats.crest > 15.0 and stats.hollow > 20.0

	# 오른쪽은 석축에서 이어지는 비탈과 그 바깥의 두꺼운 등허리를 두 단면에서 잰다.
	var right_shoulder := INF
	var right_back := INF
	for z in [0, 4]:
		for x in range(14, 33):
			var p := boss.to_global(Vector3(x, 0, z))
			var rise: float = ground.height(p.x, p.z) - p.y
			if x <= 28:
				right_shoulder = minf(right_shoulder, rise)
			if x >= 22:
				right_back = minf(right_back, rise)
	# 봉우리 위치는 고정하지 않고 문 앞뒤 6 m 안에서 가장 높은 곳을 찾는다.
	var right_crest := -INF
	for z in range(-6, 7, 2):
		for x in range(22, 45, 2):
			var p := boss.to_global(Vector3(x, 0, z))
			right_crest = maxf(right_crest, ground.height(p.x, p.z) - p.y)
	stats.right_shoulder = right_shoulder
	stats.right_back = right_back
	stats.right_crest = right_crest
	return left_ok and right_shoulder > 4.0 and right_back > 10.0 and right_crest > 25.0
