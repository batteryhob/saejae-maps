extends "deck_walk.gd"
## Walk the existing trail between the lanterns and return by the same route.
## Only the initial pose is placed. Let the actual gate Area3D emit the signal.
const Sections = preload("cross_sections.gd")
# C crosses the freestanding gate before the mist. O follows the knife ridge.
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
		var ok := player.is_on_floor()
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
