extends Node3D
## 정자 한 채의 그림. 맵 뿌리의 자식으로 두고 fit_ledge를 켜면 발밑의 지형에 주춧돌과 계단을 맞춘다. 건물은 늘 수직으로 선다.
## 지형이 받치지 못하면 까닭을 알리고 서지 않는다. 평지에 세우는 것은 fit_ledge를 끈 미리보기뿐이다.
const Wear = preload("res://art/shared/season/ground_wear.gd")
const Mount = preload("jeongja_fit.gd")
const Pigments = preload("paint.gd")
const Eaves = preload("eaves.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const Built = preload("res://art/shared/season/built.gd")
const Fringe = preload("res://art/shared/season/fringe.gd")
const SKIRT := {  # 풀이 붙는 띠. 정자 좌표의 (x, z, 폭, 깊이)와 포기 수
	Rect2(-2.4, -2.5, 4.8, 0.45): 5,  # 뒤
	Rect2(-2.75, -2.2, 0.45, 4.4): 8, Rect2(2.3, -2.2, 0.45, 4.4): 8,  # 옆
	Rect2(-2.3, 2.1, 1.1, 0.5): 2, Rect2(1.2, 2.1, 1.1, 0.5): 3,  # 계단 양옆
}
@export var cel_shading := true
@export var use_ink := true
@export_range(0.,2.,.05) var brush_strength := 1.
@export var fit_ledge := false
@export_flags_3d_physics var cap_layer := 1
@onready var model: Node3D = $Structure
var body: StaticBody3D  # 이 정자의 충돌. 발밑의 지형을 잴 때 뺀다


func _ready() -> void:
	var level := get_parent()
	var mapped := fit_ledge and level.has_signal("playable") and level.has_method("snapshot")
	if mapped and not level.call("snapshot").get("playable", false):
		await Signal(level, "playable")
		if not is_inside_tree():
			return  # 기다리는 사이에 맵을 떠났다
	if fit_ledge and not _on_ledge():
		hide()
		return
	# 여기서 프레임을 넘기지 않는다. 밤빛과 장마가 물들이기 전에 다 칠해야 한다.
	Mount.apply(model, _cap if fit_ledge else _flat, Ink.new() if use_ink else null)
	if cel_shading:
		Pigments.paint(model, use_ink, brush_strength)
	else:
		Mount.matte_preview(model)
	var land := level.get_node_or_null(^"Pieces/ground/Skin") if mapped else null
	if land == null:
		return
	Wear.lay(self, level, Wear.Site.PAVILION)
	if land.has_node(^"Monsoon"):
		land.add_child(Eaves.new(self))
	if not await Built.settle(level, self):
		return
	if not has_node(^"Bank"):  # D에는 따로 심은 둔덕이 있다
		Fringe.sow(level, self, _tufts(level))


# 발치에 붙는 짧은 풀. 오르내리는 앞은 비운다. 벼랑 턱의 바닥은 벽이 덮은 것이라 ground.height()가 아니라 충돌로 잰다.
func _tufts(level: Node) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:jeongja" % level.data.map)
	var rows := []
	for strip: Rect2 in SKIRT:
		for i: int in SKIRT[strip]:
			var spot := strip.position + strip.size * Vector2(rng.randf(), rng.randf())
			var at := to_global(Vector3(spot.x, 0.0, spot.y))
			at.y = _cap(at.x, at.z) - 0.05
			if absf(at.y - global_position.y) < 0.7:
				rows.append([Fringe.pick(level, rng, rng.randf() < 0.15), at, rng.randf_range(0.42, 0.72), rng.randf() * TAU])
	return rows


func _on_ledge() -> bool:
	for spot: Vector2 in Mount.CENTERS + [Vector2(-.84, 2.60), Vector2(0, 2.60), Vector2(.84, 2.60)]:
		var at := model.to_global(Vector3(spot.x, 0, spot.y))
		var h := _cap(at.x, at.z)
		if not is_finite(h) or h > at.y + .26 or h < at.y - .6:
			push_error("jeongja: 받칠 땅이 맞지 않아 세우지 않는다. %s 정자 좌표 %s: %s" % [
					get_path(), spot, "%+.2f m" % (h - at.y) if is_finite(h) else "땅 없음"])
			return false
	return true


func _flat(_x: float, _z: float) -> float:
	return model.global_position.y


func _cap(x: float, z: float) -> float:
	var at := Vector3(x, model.global_position.y, z)
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 2.8, cap_layer)
	if body:
		ray.exclude = [body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else INF
