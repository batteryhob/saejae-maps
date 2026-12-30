extends Node
## 맵 장면(maps/a.tscn–i.tscn)의 자식으로 두면 정자 한 채를 세운다. 자리는 sites.json이 정한다.
## 검수 장면은 맵 장면을 상속하므로 이 마디를 또 붙이지 않는다.
signal installed

# 4~5스테이지 좌표는 보존하되, 검수 장면과 일반 맵 모두 이 목록만 설치한다.
const ACTIVE_MAPS := "abcdefghi"
const SITES := "res://jeongja/sites.json"

var key: String
var site: Dictionary
var house: Node3D


func _ready() -> void:
	var level := get_parent()
	if not level.has_signal("playable") or not level.has_method("snapshot"):
		push_error("PavilionSite needs a map root as its parent.")
		return
	key = level.data_script.get_script_constant_map()["DATA"]["map"]
	if key not in ACTIVE_MAPS:
		return
	var sites = JSON.parse_string(FileAccess.get_file_as_string(SITES))
	if not sites is Dictionary or not sites.get(key) is Dictionary:
		push_error("Missing pavilion site for map %s in %s" % [key, SITES])
		return
	site = sites[key]
	var pose = site.get("pose")
	if not pose is Array or pose.size() != 5 or pose[4] <= 0.0:
		push_error("Invalid pavilion pose for map %s" % key)
		return
	var scene: PackedScene = load("res://jeongja/jeongja_d.tscn" if key == "d" else "res://jeongja/jeongja.tscn")
	if not scene:
		return
	house = scene.instantiate()
	var turn := Basis(Vector3.UP, deg_to_rad(pose[3]))
	house.transform = Transform3D(turn.scaled(Vector3.ONE * pose[4]), Vector3(pose[0], pose[1], pose[2]))
	house.set("fit_ledge", true)
	# 맵이 물건을 바닥에 앉히기(settle) 전에 몸을 세워야 마루에 내려놓은 돌이 다시 열 때도 마루에 남는다.
	await get_tree().process_frame
	level.add_child(house)
	installed.emit()
