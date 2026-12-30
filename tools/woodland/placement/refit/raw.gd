extends "../runtime/survey.gd"
## 장부에 적힌 나무와 돌을 빠짐없이 적는다. 결과는 runtime/survey.gd와 같다.
## godot --headless --path <사본> --script raw.gd -- <맵> <결과.bin> <접지 음영.res 또는 ->
##
## 게임은 관문과 기도굴이 지키는 자리의 줄을 심지 않는다(art/shared/footprint.gd). 그대로 적으면 석축 안에 든 줄이 조사에서 빠진다.
## 게임 코드는 고치지 않는다. 숲이 다 선 뒤 그 판정만 빈 것으로 바꿔 끼우고, 게임의 함수로 장부를 처음부터 다시 심는다.
## HELD 뒤의 두 수는 게임이 심지 않은 나무와 돌이다.

# 음영을 굽고 적기 직전에 survey.gd가 부른다.
func check_moves(layout) -> bool:
	var grove = current_scene.piece("ground").get_node("Skin/SeasonStudy")
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/%s/siting.json" % grove.index))
	var stood := _planted()
	if "footprint" in grove: # 건물을 합치기 전 판에는 없다
		var nowhere := Node.new()
		root.add_child(nowhere)
		grove.footprint = grove.footprint.get_script().new(nowhere)
		rows.clear()
		grove.tree_rows.clear()
		grove._woodland(plan.trees)
		grove._outcrops(plan.stones)
	var all := _planted()
	if all.x != 3 * plan.trees.size():
		push_error("%d trees stand for %d ledger rows. Only art/shared/footprint.gd may withhold them" % [all.x / 3, plan.trees.size()])
		return false
	print("HELD ", grove.index, " ", (all.x - stood.x) / 3, " ", all.y - stood.y)
	return super(layout)

# 적힌 나무와 돌의 줄 수. 나무는 거리마다 하나씩 세 줄이다.
func _planted() -> Vector2i:
	var stones := rows.filter(func(row): return row[4]).size()
	return Vector2i(rows.size() - stones, stones)
