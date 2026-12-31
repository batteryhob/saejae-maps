extends Node3D
## 송곳니재 두 바위 사이의 골안개. 문턱의 위치, 통과 조건과 신호는 부모 gate가 맡는다.
const MIST := preload("res://art/c/pass_mist.gdshader")
const PAPER := preload("res://art/shared/hanji.png")
# 골 안쪽부터 낮게 길 위를 쓸고 나오는 세 겹. 중심 높이, 깊이, 높이, 농도.
const BANKS := [Vector4(2.7, -2.6, 10.2, 0.81), Vector4(1.7, -0.5, 6.7, 0.73), Vector4(0.7, 1.7, 3.2, 0.65)]

var _paints: Array[ShaderMaterial] = []
var _opening := -1.0
var _drift: Tween


func _ready() -> void:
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
		add_child(veil)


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
