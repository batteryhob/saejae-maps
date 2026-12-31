extends SceneTree
## 1 m 격자마다 땅의 성질과 Land.bars가 허용하는지를 적는다. -- <맵> <절대경로 접두어>
## <접두어>.bits는 land.gd의 표시, .f32는 [높이, x 기울기, z 기울기, 길까지, 물가까지, 예약 마스크 넷], .json은 벽·길·물건이다.
const Land = preload("res://src/geo/land.gd")
const SMALL := Vector2(2.4, 6.0)
const FULL := Vector2(4.2, 8.4)
var done := false
func _initialize():
	_run.call_deferred()
# 실제 물가 단면. refit/audit.gd와 같은 간격이고 wash.res의 물가 띠를 굽는 데 쓴다.
func _sections(water) -> Array:
	var cuts := []
	for river in water.rivers():
		for reach in river.reaches:
			var prev := {}
			for cut in water.sections(reach):
				var a: Vector3 = cut.left
				var b: Vector3 = cut.right
				var steps := 1 if prev.is_empty() else maxi(1, ceili(maxf(a.distance_to(prev.left), b.distance_to(prev.right)) / .25))
				for i in steps:
					var l := a.lerp(prev.get("left", a), float(i) / steps)
					var r := b.lerp(prev.get("right", b), float(i) / steps)
					cuts.append([l.x, l.z, r.x, r.z])
				prev = cut
	return cuts


func _run():
	var arg := OS.get_cmdline_user_args()
	if change_scene_to_file("res://maps/%s.tscn" % arg[0]) != OK:
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:await stage.playable
	for t in 4:await physics_frame
	var skin = stage.piece("ground").get_node("Skin")
	var d: bool = skin.has_node("Dressing")
	var layer = skin.get_node("Dressing" if d else "SeasonStudy")
	var land = Land.of(stage)
	var g = stage.ground
	var box: Rect2 = stage.data.bounds
	var nx := int(box.size.x)
	var nz := int(box.size.y)
	var bits := PackedInt32Array()
	var f := PackedFloat32Array()
	var t0 := Time.get_ticks_msec()
	for iz in nz:
		for ix in nx:
			var p := box.position + Vector2(ix + .5, iz + .5)
			var here: Dictionary = land.at(p.x, p.y)
			var b: int = here.area
			if land._bars(p, here, "low", Vector2(0., .5), true).is_empty():b |= Land.LOW
			if here.slope <= 35.:
				if land._bars(p, here, "tree", FULL, true).is_empty():b |= Land.TREE
				if land._bars(p, here, "tree", SMALL, true).is_empty():b |= Land.ROCK
			bits.append(b)
			var gx: float = g.height(p.x+.5,p.y)-g.height(p.x-.5,p.y)
			var gz: float = g.height(p.x,p.y+.5)-g.height(p.x,p.y-.5)
			var m := Color(0,0,0,0)
			if not d:m = layer._reserve_cell(p)
			elif layer.RECT.has_point(p):
				# D의 마스크는 뜻이 다르다. 셋째 칸을 다른 맵처럼 "실행 중의 풀이 나지 않는 곳"으로 바꿔 적는다(field.gd의 tile).
				m = layer.at(layer.mask, p)
				var eco: Color = layer.at(layer.habitat, p)
				m.b = 1. if eco.g < .5 or eco.a < .069 or (1. - m.r) * 4.5 < 1.1 or (.5 - m.g) * 20. < .3 else 0.
			f.append_array([here.pos.y, gx, gz, minf(here.edge, 99.), here.water.get("shore", 99.) if not here.water.is_empty() else 99., m.r, m.g, m.b, m.a])
	var out := FileAccess.open(arg[1] + ".bits", FileAccess.WRITE)
	out.store_buffer(bits.to_byte_array())
	out.close()
	out = FileAccess.open(arg[1] + ".f32", FileAccess.WRITE)
	out.store_buffer(f.to_byte_array())
	out.close()
	var info := {"map": arg[0], "x0": box.position.x, "z0": box.position.y, "nx": nx, "nz": nz, "walls": [], "floors": [], "arenas": [], "props": [], "beats": [], "links": [], "solids": [], "falls": []}
	for row in stage.data.walls:info.walls.append({"id": row.id, "line": row.line, "kind": row.get("kind", ""), "h": row.get("h", 0)})
	for row in stage.data.floors:info.floors.append({"id": row.id, "kind": row.kind, "pts": row.get("pts", []), "poly": row.get("poly", [])})
	for row in stage.data.arenas:info.arenas.append({"id": row.id, "c": [row.center.x, row.center.y, row.center.z], "clear": row.clear})
	for row in stage.data.props:
		var w: Vector3 = stage.where(row)
		info.props.append({"id": row.id, "kind": row.kind, "at": [w.x, w.y, w.z]})
	for row in stage.data.beats:info.beats.append({"id": row.id, "pos": [row.pos.x, row.pos.y, row.pos.z], "see": row.see})
	for row in stage.data.links:info.links.append({"id": row.id, "from": [row.from.x, row.from.y, row.from.z], "to": [row.to.x, row.to.y, row.to.z], "w": row.w})
	for row in stage.data.solids:info.solids.append({"id": row.get("id", ""), "kind": row.kind, "at": row.at, "size": [row.size.x, row.size.y, row.size.z]})
	info["banks"] = _sections(land.water)
	out = FileAccess.open(arg[1] + ".json", FileAccess.WRITE)
	out.store_string(JSON.stringify(info))
	out.close()
	print("LAND ", arg[0], " ", nx, "x", nz, " ms=", Time.get_ticks_msec() - t0)
	quit()
