extends "rules.gd"
## rules.gd 자신의 회귀 시험. 필드 아이템이 하나도 없는 맵은 맵마다 그 한 줄로만 실패하고, 나머지 거부 시험은 끝까지 간다.
## 거부하는지는 rules가 본다. 여기서는 어디를 시험하러 가는지만 적으므로 금방 끝난다.

var heard: Array[String] = []  # rules.gd가 어긋났다고 한 말
var tried: Array[String] = []  # 거부 시험을 한 자리


func expect(ok: bool, what: String) -> bool:
	if not ok:
		heard.append(what)
	return ok


func _refuse(_data: Dictionary, where: String, _change: Callable) -> void:
	tried.append(where)


func _test() -> void:
	schema = load("res://src/schema.gd")
	for letters: String in HOPE:
		var quest: Dictionary = HOPE[letters]["quest"]
		var maps := _group(letters)
		_again(maps, HOPE[letters])
		super.expect(heard.is_empty(), "%s 임시 맵은 그대로면 통과한다: %s" % [letters, heard])
		var swap := func(where: String) -> bool: return where.ends_with(".item") and not quest.has(where.get_slice(".", 0))
		for map: String in letters:
			super.expect(tried.any(func(where: String) -> bool: return swap.call(where) and where.begins_with(map)),
					"%s의 필드 아이템을 다른 물건으로 바꿔 본다" % map)
		var rest := tried.filter(func(where: String) -> bool: return not swap.call(where))

		_again(maps.map(_strip.bind(HOPE[letters])), HOPE[letters])
		super.expect(heard.size() == 3, "%s 필드 아이템이 없으면 맵마다 한 줄로 실패한다: %s" % [letters, heard])
		for map: String in letters:
			super.expect(heard.any(func(line: String) -> bool: return line.begins_with(map) and "필드 아이템" in line), map + "를 짚는다")
		super.expect(tried == rest, "%s 나머지 거부 시험은 그대로 한다. %d곳 가운데 %d곳" % [letters, rest.size(), tried.size()])


## 필드 아이템을 하나도 두지 않은 맵. 그것을 가리키던 길과 볼거리도 함께 뺀다.
static func _strip(data: Dictionary, hope: Dictionary) -> Dictionary:
	var gone := _finds(data, hope).map(func(row: Dictionary) -> String: return row["id"])
	var kept := func(id: String) -> bool: return not id in gone
	var bare := data.duplicate(true)
	bare["props"] = bare["props"].filter(func(row: Dictionary) -> bool: return kept.call(row["id"]))
	bare["routes"] = bare["routes"].filter(func(row: Dictionary) -> bool: return row["via"].all(kept))
	for beat: Dictionary in bare["beats"]:
		beat["see"] = beat["see"].filter(kept)
		beat["hide"] = beat["hide"].filter(kept)
	return bare


func _again(maps: Array, hope: Dictionary) -> void:
	heard.clear()
	tried.clear()
	_normal(maps, hope)
	_reject(maps, hope)
