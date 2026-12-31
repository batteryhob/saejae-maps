extends Node3D
## 초행길에서 읽는 목제 표식. 설치 때 한 번만 방향을 정한다.
const Timber := preload("timber.gd")
const SITES := preload("forks.json")
const Schema := preload("res://src/schema.gd")
const MapData := preload("res://src/map_data.gd")
const Built := preload("res://art/shared/season/built.gd")
const Fringe := preload("res://art/shared/season/fringe.gd")
const RI := 393.0


func install(stage: Node) -> void:
	var key: String = stage.data.map
	var last := ""
	for chapter: Dictionary in Schema.STAGES:
		if key in chapter.maps:
			last = chapter.maps.back()
			break
	if not SITES.data.has(key) or last.is_empty():
		stage.stop("갈림길 설치표 또는 스테이지 누락: " + key)
		return
	var title: String = MapData.of(last).title
	for row: Dictionary in SITES.data[key]:
		var marker := _plant(stage, row, title)
		if row.has("stone"):
			marker.set_meta(&"shrine", row.stone)
		else:
			marker.set_meta(&"destination_map", last)
			marker.set_meta(&"distance_m", row.m)
			marker.set_meta(&"distance_ri", snappedf(row.m / RI, 0.1))
	if not await Built.settle(stage, self):
		return
	for marker: Node3D in get_children():
		_tufts(stage, marker)


# 기둥은 갈림길 건너편에 세우고 글판과 얼굴은 오는 사람을 마주 본다.
# 이 방향에서 화면 오른쪽은 기둥의 로컬 -X다. 다음 길이 보이는 쪽으로만
# 장승과 화살촉을 뒤집는다. 모형과 글자를 따로 다뤄 양면 모두 정자로 쓴다.
func _plant(stage: Node, row: Dictionary, title: String) -> Node3D:
	var foot := _xz(row.foot)
	var front := foot.direction_to(_xz(row.approach))
	var facing := Basis.looking_at(front)
	var guardian := row.has("stone")
	var next_right := (_xz(row.toward) - foot).dot(-facing.x) > 0.0
	var mirror := next_right if guardian else not next_right
	var marker := Timber.make(guardian, title, float(row.get("m", 0)) / RI, mirror)
	marker.name = row.id
	add_child(marker)
	foot.y = stage.ground.height(foot.x, foot.z)
	marker.global_transform = Transform3D(facing, foot)
	return marker


func _tufts(stage: Node, marker: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(marker.name))
	var clumps := []
	for i in 7:
		var yaw := rng.randf_range(-1.85, 1.85)
		var spot := marker.global_position + Vector3(sin(yaw), 0.0, cos(yaw)) * rng.randf_range(0.20, 0.51)
		var base: Variant = Fringe.root(stage, spot.x, spot.z)
		if base != null:
			clumps.append([Fringe.pick(stage, rng), base, rng.randf_range(0.52, 0.86), yaw])
	Fringe.sow(stage, marker, clumps)


static func _xz(v: Array) -> Vector3:
	return Vector3(v[0], 0.0, v[1])
