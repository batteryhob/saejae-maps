extends Node3D
## 초행길에서 읽는 목제 표식. 설치 때 한 번만 방향을 정한다.
const Wear = preload("res://art/shared/season/ground_wear.gd")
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
	var target := MapData.of(last)
	if not target.has("title"):
		stage.stop("이정표 목적지 누락: " + last)
		return
	for row: Dictionary in SITES.data[key]:
		if row.has("stone") == row.has("m"):
			stage.stop("길 표식 역할 오류: " + row.id)
			return
		var letters: Texture2D
		var distance_ri: float
		if row.has("m"):
			distance_ri = snappedf(row.m / RI, 0.1)
			letters = Timber.label(target.title, distance_ri)
			if not letters:
				stage.stop("이정표 글씨 누락: " + row.id)
				return
		var marker := _plant(stage, row, letters)
		if not marker:
			stage.stop("길 표식 제작 실패: " + row.id)
			return
		if row.has("stone"):
			marker.set_meta(&"shrine", row.stone)
		else:
			marker.set_meta(&"destination_map", last)
			marker.set_meta(&"distance_m", row.m)
			marker.set_meta(&"distance_ri", distance_ri)
	if not await Built.settle(stage, self):
		return
	for marker: Node3D in get_children():
		_tufts(stage, marker)


# 장승은 성황당 길을 먼저 따라간 뒤 그 길의 안쪽 가장자리로 비킨다.
# 몸을 기울일 방향도 같은 갈림점에서 정한다. 이정표는 지정한 밑동에서
# 본길을 가리킨다. 두 모형 모두 진입하는 사람을 마주 본다.
func _plant(stage: Node, row: Dictionary, letters: Texture2D) -> Node3D:
	var approach := _xz(row.approach)
	var toward := _xz(row.toward)
	var guardian := row.has("stone")
	var foot: Vector3
	var next_right: bool
	if guardian:
		var pivot := _xz(row.at)
		var right := approach.direction_to(pivot).cross(Vector3.UP)
		var path := pivot.direction_to(toward)
		next_right = path.dot(right) > 0.0
		var inward := path.cross(Vector3.UP) * (-1.0 if next_right else 1.0)
		foot = pivot + path * row.along + inward * row.shoulder
	else:
		foot = _xz(row.foot)
		next_right = (toward - foot).dot(approach.direction_to(foot).cross(Vector3.UP)) > 0.0
	var facing := Basis.looking_at(foot.direction_to(approach))
	var mirror := next_right if guardian else not next_right
	var marker := Timber.make(guardian, mirror, letters)
	if not marker:
		return null
	marker.name = row.id
	add_child(marker)
	foot.y = stage.ground.height(foot.x, foot.z)
	marker.global_transform = Transform3D(facing, foot)
	Wear.lay(marker, stage.ground.height, Wear.Site.GUARDIAN if guardian else Wear.Site.POST)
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
