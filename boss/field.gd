extends Node3D
## 공통 지면과 충돌을 만든다. 장면을 직접 실행할 때만 답사용 카메라와 플레이어를 붙인다.

const Ground := preload("res://src/geo/ground.gd")
const Surface := preload("res://src/view/surface.gd")
const Blockout := preload("res://src/view/blockout.gd")
const Player := preload("res://src/player/player.gd")
const Pose := preload("res://src/player/pose.gd")

@export var data_script: Script

var data: Dictionary
var ground := Ground.new()
var player: Player
var ready_to_walk := false


## 입구와 중앙에서 지물 뒤로 겹치는 원경을 낮춘다. 지면과 맞닿은 이음새는 그대로 둔다.
class Backdrop extends Blockout.Beyond:
	var focus: Vector2
	var axis: Vector2
	var half_angle: float
	var level: float

	func _init(field: Dictionary, terrain: Ground) -> void:
		super(field, terrain)
		focus = field.vista
		var from_center := focus.normalized()
		var from_entry: Vector2 = field.entry.direction_to(focus)
		axis = (from_center + from_entry).normalized()
		half_angle = absf(axis.angle_to(from_center)) + deg_to_rad(13.0)
		level = terrain.height(focus.x, focus.y)

	func shape_horizon(at: Vector2, gap: float, y: float) -> float:
		var angle := absf(axis.angle_to(at - focus))
		var weight := 1.0 - smoothstep(half_angle, half_angle + deg_to_rad(18.0), angle)
		# 먼 산의 굴곡은 남기되 뒤로 갈수록 낮춘다.
		var low := level + 0.2 * (y - level) - gap * 0.07
		return lerpf(y, minf(y, low), weight * smoothstep(0.0, 24.0, gap))


func _ready() -> void:
	data = data_script.DATA
	ground.setup(data)
	var piece := Node3D.new()
	piece.name = "Ground"
	piece.set_meta(&"id", "ground")
	ground.build(piece)
	add_child(piece)
	var skin := Surface.terrain(piece, ground)
	piece.add_child(skin)
	if get_tree().current_scene == self:
		_preview(skin)


func _preview(skin: Node3D) -> void:
	var viewport := get_viewport()
	var veil: CanvasLayer = get_node(^"/root/Veil")
	var was_visible := veil.visible
	var msaa := viewport.msaa_3d
	var mouse := Input.mouse_mode
	tree_exiting.connect(func() -> void:
		viewport.msaa_3d = msaa
		veil.visible = was_visible
		Input.mouse_mode = mouse
	)
	viewport.msaa_3d = Viewport.MSAA_4X
	# 낮은 사광으로 공터 안의 완사면도 읽히게 한다. 원경과 지면은 같은 재질을 쓴다.
	var clay: ShaderMaterial = Surface.tones()["ground"]
	clay.set_shader_parameter(&"walk", 0.38)
	clay.set_shader_parameter(&"other", 0.30)
	for patch: MeshInstance3D in skin.get_children():
		patch.material_override = clay
	var beyond := Backdrop.new(data, ground) if data.has("vista") else Blockout.Beyond.new(data, ground)
	var sky := Blockout.make_sky(beyond, clay)
	for node in sky.get_children():
		if node is WorldEnvironment:
			node.environment.ambient_light_energy = 0.34
		elif node is DirectionalLight3D and node.shadow_enabled:
			node.rotation_degrees = Vector3(-30, -111, 0)
			node.light_energy = 1.5
	add_child(sky)
	var props := Node3D.new()
	props.name = "Props"
	add_child(props)
	# place()가 처음부터 지면을 쓸 수 있도록 물리 서버에 충돌을 반영한다.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p: Vector2 = data.entry
	player = Player.new()
	add_child(player)
	player.setup(self)
	player.place(Transform3D(Basis.IDENTITY, Vector3(p.x, ground.height(p.x, p.y), p.y)))
	player.add_child(Pose.new())
	veil.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ready_to_walk = true


func _unhandled_input(event: InputEvent) -> void:
	if not ready_to_walk:
		return
	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## 플레이어가 빈손으로 상호작용 키를 눌렀을 때. 답사에는 운반물과 저장 상태가 없다.
func drop_carried() -> void:
	pass
