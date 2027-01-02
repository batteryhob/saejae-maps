extends RefCounted
## 미리 셈해 maps/<맵>_ground.res에 실어 둔 지면. tools/ground/bake.gd가 굽고 map_root.gd가 맵을 처음 열 때 읽는다.
## 무엇으로 셈했는지와 담은 것의 해시를 함께 적는다. 하나라도 지금과 다르면 까닭을 알리고 쓰지 않는다.
## 그 맵은 전처럼 새로 셈하므로, 낡거나 깨진 파일은 여는 시간만 늘리고 지형을 바꾸지 못한다. docs/load.md

const Journey := preload("res://src/journey.gd")
const PATH := "res://maps/%s_ground.res"
const RULE := "res://src/geo/ground.gd"  # 높이를 정하는 식은 모두 이 파일에 있다
const META := &"ground"
const FORMAT := 1  # 담는 것의 뜻이나 차례를 바꾸면 올린다


## 구워 싣는 맵. 스테이지에 든 맵 모두이므로 목록을 따로 적지 않는다.
static func maps() -> Array[String]:
	var out: Array[String] = []
	for stage: Array in Journey.STAGES.values():
		out.append_array(stage)
	return out


## data로 셈해 둔 ground.solved(). 스테이지에 없는 시험 맵이거나 쓸 수 없으면 비어 있다.
static func of(data: Dictionary) -> Array:
	var id: String = data.get("map", "")
	if id not in maps():
		return []
	var row := read(PATH % id)
	var why := flaw(row, data)
	if why == "":
		return row["parts"]
	push_warning("map %s: 구운 지면을 쓰지 않고 새로 셈한다. %s: %s" % [id, why, PATH % id])
	return []


## 파일에 적힌 그대로. 없거나 열 수 없으면 비어 있다.
static func read(path: String) -> Dictionary:
	var kept: Resource = null
	if ResourceLoader.exists(path):
		kept = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var row: Variant = kept.get_meta(META, null) if kept != null else null
	return row if row is Dictionary else {}


## 이 데이터에 쓰지 못할 까닭. 없으면 빈 문자열이다.
## 내용의 해시부터 본다. 그것이 맞으면 나머지 칸은 bake.gd가 적은 그대로라 형을 의심하지 않고 견준다.
static func flaw(row: Dictionary, data: Dictionary) -> String:
	if row.is_empty():
		return "파일이 없거나 열리지 않는다"
	if str(row.get("seal")) != seal(row):
		return "담긴 내용이 깨졌다"
	if row["format"] != FORMAT:
		return "담는 꼴이 바뀌었다"
	if row["engine"] != engine():
		return "엔진이 바뀌었다"
	if rule() not in row["rules"]:
		return "ground.gd가 바뀌었다"
	if row["data"] != digest(data):
		return "맵 데이터가 바뀌었다"
	return ""


## seal을 뺀 모든 칸의 해시
static func seal(row: Dictionary) -> String:
	var rest := row.duplicate()
	rest.erase("seal")
	return digest(rest)


static func engine() -> String:
	return Engine.get_version_info()["hash"]


## 지금 돌고 있는 식의 해시. 내보낸 게임에는 원문 대신 토큰 파일(.gdc)이 있으므로 그것을 읽는다.
static func rule() -> String:
	if FileAccess.file_exists(RULE):
		return rule_text(FileAccess.get_file_as_string(RULE))
	return FileAccess.get_sha256(RULE + "c") if FileAccess.file_exists(RULE + "c") else ""


## 줄 끝이 바뀐 사본(CRLF)도 같은 식이다.
static func rule_text(source: String) -> String:
	return source.replace("\r", "").sha256_text()


static func digest(value: Variant) -> String:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(var_to_bytes(value))
	return sha.finish().hex_encode()
