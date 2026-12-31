extends RefCounted
## 맵 데이터를 읽는 자리. maps/<맵>_data.gd라는 파일 이름(계약서 3절)과 DATA라는 상수 이름은 여기에만 적는다.
## 장면은 열지 않는다. 이웃 맵의 이름이나 출입구를 물어도 그 맵의 조각과 그림은 딸려 오지 않는다.

const PATH := "res://maps/%s_data.gd"


## 스크립트에 적힌 DATA. 스크립트가 없거나 깨졌으면 비어 있다.
static func read(script: Script) -> Dictionary:
	return script.get_script_constant_map().get("DATA", {}) if script != null else {}


## 이름으로 찾은 맵의 DATA. 파일이 없으면 비어 있다.
static func of(map_id: String) -> Dictionary:
	var path := PATH % map_id
	return read(load(path) as Script) if ResourceLoader.exists(path) else {}
