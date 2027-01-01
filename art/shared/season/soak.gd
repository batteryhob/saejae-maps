extends RefCounted
## 맵에 선 그림에서 산수 붓을 쓰는 재질을 찾아 그 철의 빛으로 돌린다. 걸으면서 새로 서는 구획도 그 프레임에 챙긴다.
## 재질은 새로 만들지 않고 셰이더만 바꾼다. 배치 도구와 grove.gd, field.gd가 쥔 재질은 그대로다.
## 그림자 없는 보조광은 사람과 지물에만 비춘다. 칠한 산수에 닿으면 드리운 그늘까지 볕을 더해 걷어 내기 때문이다.
## 봄볕(bloom/spring.gd), 장마(monsoon/monsoon.gd), 한겨울(frost/flurry.gd)이 함께 쓴다.

const Air := preload("res://art/shared/season/air.gd")
const BARE := 2  # 산수 붓을 쓰지 않는 그림의 렌더 레이어. 사람과 지물에만 비출 빛을 이것으로 가른다

var paints := {}  # 돌린 재질과, 부르는 쪽이 더 올린 재질
var _stage: Node3D
var _sky: Air
var _light: RefCounted  # turn.gd를 이은 그 철의 빛. 심을 때 이미 돌린 철(M–O)은 비우고, 그림만 가른다
var _ink: RefCounted  # ink.gd. 몸에 딸린 먹선은 몸을 돌린 뒤 새로 뜬다
var _met: Array  # 아직 살피지 않은 그림
var _sunlit := {}  # 셰이더 → 제 볕을 스스로 칠하는가


func _init(stage: Node3D, light: RefCounted = null, ink: RefCounted = null) -> void:
	_stage = stage
	_light = light
	_ink = ink
	_met = stage.find_children("*", "GeometryInstance3D", true, false)
	stage.get_tree().node_added.connect(_meet)
	_sky = Air.new(stage)
	for fill in _sky.fills:
		fill.light_cull_mask = BARE


func _meet(node: Node) -> void:
	if node is GeometryInstance3D:
		_met.append(node)


## 새로 선 그림을 돌린다. 하나라도 새것이 있으면 참이다.
func gather() -> bool:
	if _met.is_empty():
		return false
	var before := paints.size()
	for view in _met:
		if not is_instance_valid(view) or not _stage.is_ancestor_of(view) or _sky.keeps(view):
			continue
		var worn: Array = [view.material_override]
		var mesh: Mesh = null
		if view is MeshInstance3D:
			mesh = view.mesh
			for i: int in view.get_surface_override_material_count():
				worn.append(view.get_surface_override_material(i))
		elif view is MultiMeshInstance3D and view.multimesh:
			mesh = view.multimesh.mesh
		if mesh:
			for i: int in mesh.get_surface_count():
				worn.append(mesh.surface_get_material(i))
		var painted := false
		for coat: Material in worn:
			painted = take(coat) or painted
		if not painted and _sky.ours:  # 바꾼 하늘에는 가를 보조광이 없다
			view.layers |= BARE
	_met.clear()
	return paints.size() > before


## 산수 붓을 쓰는 재질이면 돌린다. 돌린 재질이면 참이다.
## 그대로 두는 것은 셋이다. 파일에서 온 재질(다른 맵도 함께 쓴다), 글로 만든 셰이더(기물의 것이고 turn.gd가 경로로
## 가르지 못한다), 먹선만 긋는 셰이더.
func take(material: Material) -> bool:
	var paint := material as ShaderMaterial
	if paint == null or paint.shader == null:
		return false
	if paints.has(paint):
		return true
	if _light == null:
		return _paints_sun(paint.shader)
	if not paint.resource_path.is_empty() or paint.shader.resource_path.is_empty() or paint.shader.code.contains("#define SS_BACK"):
		return false
	var turned: Shader = _light.relight(paint.shader)
	if turned == paint.shader:
		return false
	paints[paint] = true
	paint.shader = turned
	if paint.next_pass and turned.code.contains("SS_BACK"):
		_ink.back(paint)
		paints[paint.next_pass] = true
	return true


func _paints_sun(shader: Shader) -> bool:
	if not _sunlit.has(shader):
		_sunlit[shader] = shader.code.contains("void light(") or shader.code.contains("meadow.gdshaderinc")
	return _sunlit[shader]
