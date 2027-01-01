extends Node3D
## 송곳니재 두 바위 사이의 골안개. 문턱의 위치, 통과 조건과 신호는 부모 gate가 맡는다.
const Finish = preload("res://gwan/finish.gd")
const Built = preload("res://art/shared/season/built.gd")
const Footprint = preload("res://art/shared/footprint.gd")
const Posts = preload("res://gwan/posts.gd")
const MIST := preload("res://art/c/pass_mist.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
# 골 안쪽부터 낮게 길 위를 쓸고 나오는 세 겹. 중심 높이, 깊이, 높이, 농도.
const BANKS := [Vector4(3.9, -3.4, 12.6, 0.99), Vector4(2.5, -0.8, 8.8, 0.91), Vector4(0.9, 1.7, 4.1, 0.42)]

var _paints: Array[ShaderMaterial] = []
var _opening := -1.0
var _drift: Tween


func _ready() -> void:
	var stage = get_parent().map
	$Tower.global_transform = stage.piece("c_posts").seat
	# 진입 판정은 일주문보다 약 7 m 뒤에 있다. 주초와 같은 축에 놓아 낮은 겹만 두 기둥 앞을 감싼다.
	$Veils.global_transform = $Tower.global_transform
	Finish.paint($Tower)
	Built.settle(stage, $Tower)
	var width: float = get_parent().row["w"]
	for bank in BANKS:
		var wash := ShaderMaterial.new()
		wash.shader = MIST
		wash.set_shader_parameter("paper", PAPER)
		wash.set_shader_parameter("bank", bank)
		wash.set_shader_parameter("width", width)
		_paints.append(wash)
		var veil := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = Vector2(width * 1.42, bank.z)
		veil.mesh = sheet
		veil.position = Vector3(0, bank.x, bank.y)
		veil.material_override = wash
		veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$Veils.add_child(veil)


func passage_width() -> float:
	return 2.0 * (Posts.HALF - Posts.FOOT)


func reserves_tree_root(world: Vector3) -> bool:
	var p: Vector3 = $Tower.to_local(world)
	return absf(p.x) < 6.2 and absf(p.z) < 3.4 and p.y < 10.6


func clear_floor_plants(tables: Dictionary, starts: Dictionary, removed: Dictionary, tile := Rect2()) -> void:
	if Footprint.near(tile, $Tower.global_position, 6.0):
		Footprint.thin(tables, starts, removed, _at_post, Footprint.FLOOR_PLANTS)


func _at_post(world: Vector3) -> bool:
	var p: Vector3 = $Tower.to_local(world)
	return absf(absf(p.x) - Posts.HALF) < Posts.FOOT + 0.2 and absf(p.z) < Posts.FOOT + 0.2


# 재방문 때는 이미 열린 상태를 즉시 반영한다. 진행 중에 조건을 채우면 가운데서 양쪽으로 걷힌다.
func on_state(state: String) -> void:
	var goal := 1.0 if state == "open" else 0.0
	if _drift:
		_drift.kill()
	if _opening < 0.0 or is_equal_approx(_opening, goal):
		_part(goal)
		return
	_drift = create_tween().set_trans(Tween.TRANS_SINE)
	_drift.tween_method(_part, _opening, goal, 1.65)


func _part(amount: float) -> void:
	_opening = amount
	for wash in _paints:
		wash.set_shader_parameter("opening", amount)
