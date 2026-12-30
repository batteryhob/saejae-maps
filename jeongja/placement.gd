extends Node
## Instance placement.tscn under a map root to install the pavilion alone.
## Only the inspection scenes wait extra frames for the full terrain dressing.
signal installed

# 4~5스테이지 좌표는 보존하되, 검수 장면과 일반 맵 모두 이 목록만 설치한다.
const ACTIVE_MAPS := "abcdefghi"
const SITES := "res://jeongja/sites.json"
@export_range(0, 240) var warmup_frames := 0

var key: String
var site: Dictionary
var house: Node3D


func _ready() -> void:
	var level := get_parent()
	if not level.has_signal("playable") or not level.has_method("snapshot"):
		push_error("PavilionSite needs a map root as its parent.")
		return
	if not level.has_node("Pieces") or not level.has_node("Props") or not level.call("snapshot").get("playable", false):
		await Signal(level, "playable")
	key = level.get("data")["map"]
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

	for i in warmup_frames:
		await get_tree().process_frame
	var scene: PackedScene = load("res://jeongja/jeongja_d.tscn" if key == "d" else "res://jeongja/jeongja.tscn")
	if not scene:
		return
	house = scene.instantiate()
	var rotation_basis := Basis(Vector3.UP, deg_to_rad(pose[3]))
	house.transform = Transform3D(rotation_basis.scaled(Vector3.ONE * pose[4]), Vector3(pose[0], pose[1], pose[2]))
	house.set("fit_ledge", true)
	# The ledge fitter and the vegetation on D both need the map as parent.
	level.add_child(house)
	installed.emit()
