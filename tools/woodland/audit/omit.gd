extends SceneTree
## 배치표(art/shared/edge/<맵>.json)의 보충 포기마다 게임이 세우는지, 비켜 세우는지, 빼는지를 적는다.
## 맵, 그림, 저장은 읽기만 한다. 그리기 직전의 표를 보므로 헤드리스로 돈다. omit.py가 부르고 읽는다.
##
## 규칙을 옮겨 적지 않는다. grove.gd의 _meadow()가 부르는 게임의 함수에 행 하나만 넣어 같은 차례로 부른다.
## 그 답이 맞는지는 같은 칸을 _meadow()로 통째로 심은 표에서 다시 본다. 가까운 칸과 바깥 고리의 칸을 모두 본다.
##
## 행마다 [배치표의 번호, 판정, 게임이 세우는 x, y, z, 탄 정도, 가까운 칸이 같은가, 바깥 고리가 같은가]

const TILE := 10

var drawn := {}


func _initialize() -> void:
	run.call_deferred()


## grove.gd가 칸 하나를 다 심고 그리기 직전에 넘기는 표
func survey_meadow(tables: Dictionary, _frame := Transform3D.IDENTITY, fixed := false) -> void:
	if not fixed:
		drawn = tables


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or change_scene_to_file("res://maps/%s.tscn" % args[0]) != OK:
		push_error("OMIT 맵 하나와 결과 파일이 필요하다")
		quit(2)
		return
	await scene_changed
	var stage = current_scene
	if not stage.snapshot().playable:
		await stage.playable
	var layer = stage.piece("ground").get_node("Skin/SeasonStudy")
	while not layer.built:
		await process_frame
	layer.set_process(false)

	var herbs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://art/shared/edge/%s.json" % args[0])).herbs
	var cells := {}
	for n: int in herbs.size():
		var cell := Vector2i((Vector2(herbs[n][1], herbs[n][3]) / TILE).floor())
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(n)

	var burn = layer.dusk.burn if layer.dusk else null
	var whole: Dictionary = layer.companions.clumps
	var rows := []
	var wrong := []  # 게임이 스스로 센 수(lower_counts)와 심은 표가 다른 칸
	for cell: Vector2i in cells:
		var near := planted(layer, cell, false)
		var tally := {}
		for key: String in drawn:
			var kind := key.get_slice("_", 0)
			tally[kind] = tally.get(kind, 0) + drawn[key].size()
		var said: Dictionary = layer.lower_counts[cell]
		if not said.has_all(tally.keys()) or said.keys().any(func(kind: String) -> bool: return said[kind] != tally.get(kind, 0)):
			wrong.append([cell.x, cell.y])
		var far := planted(layer, cell, true)
		for n: int in cells[cell]:
			var key: String = herbs[n][0]
			var one := {}
			layer.companions.clumps = {cell: [herbs[n]]}
			layer.companions.plant(cell, one)
			var from: Vector3 = one[key][0].origin
			var to := from
			var fate := "섬"
			if burn:
				burn.graze(one)
			if one.is_empty():
				fate = "탄 자리"
			else:
				layer.clearance.meadow(one, {})
				if one.is_empty():
					fate = "장부가 뺌"
				else:
					layer.footprint.clear(one, {}, {}, Rect2(Vector2(cell * TILE), Vector2.ONE * TILE))
					if one.is_empty():
						fate = "지물 바닥"
					else:
						to = one[key][0].origin
						if to != from:
							fate = "비켜 섬"
			var here := fate in ["섬", "비켜 섬"]
			var same := [near, far].map(func(table: Dictionary) -> bool:
				var spots: Dictionary = table.get(key, {})
				return spots.has(to) == here and (to == from or not spots.has(from)))
			rows.append([n, fate, to.x, to.y, to.z, burn.at(Vector2(from.x, from.z)) if burn else 0.0] + same)
		layer.companions.clumps = whole
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	out.store_string(JSON.stringify({"rows": rows, "miscounted": wrong}))
	out.close()
	print("OMIT %s 행 %d, 칸 %d" % [args[0], rows.size(), cells.size()])
	quit()


## 게임이 칸 하나를 심은 표. 종_단계_변형마다 밑동의 좌표를 모은다.
func planted(layer, cell: Vector2i, far: bool) -> Dictionary:
	drawn = {}
	layer._meadow(cell, far).free()
	var out := {}
	for key: String in drawn:
		out[key] = {}
		for pose: Transform3D in drawn[key]:
			out[key][pose.origin] = true
	return out
