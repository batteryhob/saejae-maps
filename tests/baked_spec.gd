extends SceneTree
## 구운 지면을 편 것이 새로 셈한 지면과 비트까지 같은지, 낡거나 깨진 파일을 까닭을 대고 물리는지 본다. docs/load.md
## godot --headless --path <사본> --script res://tests/baked_spec.gd
const Ground := preload("res://src/geo/ground.gd")
const Baked := preload("res://src/geo/baked.gd")
const MapData := preload("res://src/map_data.gd")
const STEP := 19.0  # 물어볼 자리의 간격(m). 격자의 배수가 아니라 삼각형 안의 여러 자리에 떨어진다
const BEYOND := 240.0  # 경계 밖으로 물어볼 거리(m)

var failures := 0


func _initialize() -> void:
	var maps := Baked.maps()
	for id: String in maps:
		same(id)
	refuse(maps[0])
	wreck(Baked.PATH % maps[0])
	expect(Baked.of({"map": "x"}).is_empty(), "스테이지에 없는 시험 맵에서 지면을 내놓았다")
	print("BAKED_UNIT failures=", failures)
	quit(1 if failures else 0)


func expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)


## 물체가 지닌 변수를 모두 견주므로, _compute()가 남기는 것이 늘었는데 solved()에 더하지 않으면 여기서 걸린다.
func same(id: String) -> void:
	var data := MapData.of(id)
	var parts := Baked.of(data)
	expect(not parts.is_empty(), "%s: 구운 지면을 쓰지 못한다" % id)
	var fresh := Ground.new()
	fresh.setup(data)
	var laid := Ground.new()
	laid.setup(data, parts)
	var want: Dictionary = spread(fresh)
	var got: Dictionary = spread(laid)
	for field: String in want:
		expect(var_to_bytes(want[field]) == var_to_bytes(got.get(field)), "%s: %s의 값이 다르다" % [id, field])
	var area := Rect2(data["bounds"]).grow(BEYOND)
	var inside := 0
	var outside := 0
	var wrong := 0
	for row: int in floori(area.size.y / STEP):
		for column: int in floori(area.size.x / STEP):
			var p := area.position + Vector2(column, row) * STEP
			inside += int(Rect2(data["bounds"]).has_point(p))
			outside += int(not Rect2(data["bounds"]).has_point(p))
			wrong += int(ask(fresh, p) != ask(laid, p))
	expect(wrong == 0, "%s: %d자리에서 물음의 답이 다르다" % [id, wrong])
	print("BAKED_MAP %s fields=%d inside=%d outside=%d wrong=%d" % [id, want.size(), inside, outside, wrong])


static func ask(ground: Ground, p: Vector2) -> PackedByteArray:
	return var_to_bytes([ground.height(p.x, p.y), ground.normal(p.x, p.y), ground.floor_at(p.x, p.y)])


## 변수를 모두, 안에 든 물체까지 펴서 적는다.
static func spread(value: Variant) -> Variant:
	if value is Array:
		return value.map(spread)
	if value is not Object:
		return value
	var out := {}
	for field: Dictionary in value.get_property_list():
		if field["usage"] & (PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_STORAGE) and field["name"] != "script":
			out[field["name"]] = spread(value.get(field["name"]))
	return out


## 적힌 것을 하나씩 어긋나게 하면 그 까닭으로 물린다. 바르게 봉한 낡은 파일은 어긋난 칸을, 봉한 뒤에 바뀐 파일은 깨졌다고 댄다.
func refuse(id: String) -> void:
	var data := MapData.of(id)
	var row := Baked.read(Baked.PATH % id)
	expect(Baked.flaw(row, data) == "", "%s: 성한 파일을 물렸다" % id)
	var moved := data.duplicate(true)
	moved["bounds"].position.x += 0.001
	expect(Baked.flaw(row, moved) == "맵 데이터가 바뀌었다", "바뀐 맵 데이터를 놓쳤다")
	expect(Baked.flaw({}, data) == "파일이 없거나 열리지 않는다", "빈 파일을 놓쳤다")
	var old: Dictionary[String, Array] = {"format": [Baked.FORMAT + 1, "담는 꼴이 바뀌었다"], "engine": ["", "엔진이 바뀌었다"],
			"rules": [PackedStringArray([""]), "ground.gd가 바뀌었다"], "data": ["", "맵 데이터가 바뀌었다"]}
	for field: String in old:
		var bad := row.duplicate()
		bad[field] = old[field][0]
		expect(Baked.flaw(bad, data) == "담긴 내용이 깨졌다", "봉한 뒤에 바뀐 %s을(를) 놓쳤다" % field)
		bad["seal"] = Baked.seal(bad)
		expect(Baked.flaw(bad, data) == old[field][1], "낡은 %s을(를) 놓쳤다" % field)
	for field: String in row:
		for junk: Variant in [null, 7, [], "x"]:  # 형이 다르면 비교가 멈추고 빈 까닭이 돌아온다. 그 전에 물려야 한다
			var bad := row.duplicate()
			bad[field] = junk
			expect(Baked.flaw(bad, data) == "담긴 내용이 깨졌다", "%s 자리의 %s을(를) 놓쳤다" % [field, junk])
	var parts: Array = row["parts"].duplicate(true)
	parts[0][0] += 0.001
	var bent := row.duplicate()
	bent["parts"] = parts
	expect(Baked.flaw(bent, data) == "담긴 내용이 깨졌다", "바뀐 높이 하나를 놓쳤다")
	var source := FileAccess.get_file_as_string(Baked.RULE)
	expect(Baked.rule_text(source.replace("\n", "\r\n")) == Baked.rule(), "줄 끝만 바뀐 식을 다른 식으로 보았다")
	expect(Baked.rule_text(source.replace("const CELL := 1.5", "const CELL := 1.6")) != Baked.rule(), "바뀐 식을 놓쳤다")


## 파일이 없거나, 잘리거나, 가운데가 뒤집혀도 멈추지 않고 물린다. 뒤집힌 자리가 내용과 상관없을 때만 그대로 쓴다.
func wreck(path: String) -> void:
	var data := MapData.of(path.get_file()[0])
	var whole := FileAccess.get_file_as_bytes(path)
	var want := Baked.digest(Baked.read(path)["parts"])
	var folder := DirAccess.create_temp("saejae-baked")
	var spoiled := folder.get_current_dir().path_join("x.res")
	Engine.print_error_messages = false  # 엔진이 깨진 파일마다 오류를 적는다
	expect(Baked.read(spoiled).is_empty(), "없는 파일을 읽었다")
	for n: int in 64:
		var bytes := whole.duplicate()
		var at: int = floori(whole.size() * (n + 0.5) / 64)
		if n % 4 == 0:
			bytes.resize(at)
		else:
			bytes[at] ^= 0xff
		var file := FileAccess.open(spoiled, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		var row := Baked.read(spoiled)
		expect(Baked.flaw(row, data) != "" or Baked.digest(row["parts"]) == want, "%d번째 바이트부터 깨진 파일을 썼다" % at)
	Engine.print_error_messages = true
