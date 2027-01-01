extends RefCounted
## 불이 지난 빈 비탈에 새로 세우는 고사목이 수형마다 비워야 하는 자리. snag_room.json을 읽고 검사한다.
## 한 줄이 수형 하나다. 둘레를 열여섯으로 나눈 방위마다 가장 낮고 멀리 뻗은 가지 끝 [x, y, z](m, 배율 1)을 적고,
## 가지가 없는 방위는 null로 둔다. 0번은 +x에서 시작해 +z 쪽으로 돈다.
## 나무의 그물은 읽지 않는다. 산 나무의 가지를 다듬거나 점의 차례를 바꿔도 고사목의 자리는 그대로다. 고치는 절차는 snag.md에 있다.

const FILE := "res://art/shared/season/dusk/snag_room.json"
const WAYS := 16
const WAIST := 1.2 # 이보다 낮은 데는 줄기와 뿌리라 가지로 보지 않는다(m)
const SPAN := 12.0 # 배율 1인 나무에서 이보다 먼 점은 단위를 잘못 적은 것이다(m)
const SLACK := 0.002 # 반올림해 적은 점이 제 방위를 이만큼 벗어난 것은 봐준다(m)


## 수형 → 가지 끝. 하나라도 빠지거나 잘못 적혔으면 까닭을 모두 알리고 빈 표를 돌려준다. 다른 수형이나 어림값으로 메우지 않는다.
static func read(forms: PackedStringArray) -> Dictionary:
	var sheet = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var wrong := faults(sheet, forms)
	for line in wrong:
		push_error("snag_room.json: " + line)
	var out := {}
	if wrong.is_empty():
		for form in forms:
			out[form] = PackedVector3Array()
			for tip in sheet.rooms[form]:
				if tip != null:
					out[form].append(Vector3(tip[0], tip[1], tip[2]))
	return out


## 장부가 forms의 자리를 빠짐없이, 남는 것 없이, 바르게 적었는가. 잘못마다 한 줄이다.
static func faults(sheet, forms: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	if not sheet is Dictionary or not sheet.get("rooms") is Dictionary:
		out.append("rooms를 읽을 수 없다")
		return out
	for form in forms:
		if not sheet.rooms.has(form):
			out.append("%s의 자리가 없다" % form)
	for form: String in sheet.rooms:
		var row = sheet.rooms[form]
		if form not in forms:
			out.append("%s의 자리가 남아 있다. burn.gd가 세우지 않는 수형이다" % form)
		elif not row is Array or row.size() != WAYS:
			out.append("%s의 방위가 %d개가 아니다" % [form, WAYS])
		elif row.count(null) == WAYS:
			out.append("%s에 가지 끝이 하나도 없다" % form)
		else:
			for way in WAYS:
				if row[way] != null and not _sound(row[way], way):
					out.append("%s의 %d번 방위가 잘못됐다 %s" % [form, way, row[way]])
	return out


## 세 수로 적혔고, 허리 아래가 아니고, 나무만 한 거리 안이고, 제 방위에 있는가. 방위의 끝에서는 반올림한 2 mm까지 봐준다.
static func _sound(tip, way: int) -> bool:
	if not tip is Array or tip.size() != 3 or not tip.all(func(v) -> bool: return (v is float or v is int) and is_finite(v)):
		return false
	if absf(tip[0]) <= SLACK and absf(tip[2]) <= SLACK: # 줄기 축에 붙어 방위가 없다. 그냥 두면 봐주는 각이 한없이 커져 어느 방위든 맞는다
		return false
	var at := Vector3(tip[0], tip[1], tip[2])
	var aside := absf(angle_difference(atan2(at.z, at.x), (way + 0.5) * TAU / WAYS))
	return tip[1] >= WAIST and at.length() < SPAN and aside <= 0.5 * TAU / WAYS + SLACK / Vector2(at.x, at.z).length()
