extends RefCounted
## 지은 것을 그 맵의 철에 들인다. 기도굴, 성황당, 서낭돌, 홍예다리가 함께 쓰고 다른 건물도 부를 수 있다.
##
##     await Built.settle(stage, self)
##
## 골안개의 지도(vale)는 어느 맵에서나 넣는다. 눈이 남은 맵에서는 기와와 돌에 잔설을 얹는다. 밤빛(firstlight)과
## 비(monsoon)는 그 뒤에 제 사본으로 돌리므로 여기서 가르지 않는다. 재질만 바꾸며, 파일에서 온 재질은 부르는 쪽이
## 먼저 복제해 두어야 한다. 다른 맵도 함께 쓰기 때문이다.

const Vale = preload("res://art/shared/season/vale.gd")
const Ink = preload("res://art/shared/season/ink.gd")
# 눈을 받는 채색과, 그 글에서 바꿔 넣을 자리. 글이 고쳐져 찾지 못하면 경고하고 눈 없이 둔다.
const BRUSH := '#include "res://art/shared/season/sansu.gdshaderinc"'
const FALL := {
	"jeongja/pavilion.gdshader": {  # 기와(2)와 화강암(3)
		"colour=ss_hold(max(colour,": """float cover=pigment==2||pigment==3?ss_cap(n.y,load,.7*splash+.3*hand,ss_frost(world_p)):0.;
    colour=ss_capped(colour,cover,tilt,splash);
    colour=ss_hold(max(colour,""",
		"ss_shade(colour,0.)": "ss_shade(colour,cover)",
	},
	"art/d/stone/stone.gdshader": {  # 산의 바위는 윗면이 다 희다. 지은 돌은 지붕처럼 그 자리의 추위를 따른다
		"cover=smoothstep(.30,.48,.60*n.y+.40*plane.y+.20*wide);": "cover=ss_cap(.60*n.y+.40*plane.y,1.,1.2*wide,ss_frost(wp));",
	},
}

static var _capped := {}  # 한낮의 셰이더 → 눈 얹은 사본. 맵을 건너가도 한 번만 만든다


static func settle(stage: Node, root: Node) -> void:
	if not stage.snapshot().playable:
		await stage.playable
	var skin := stage.get_node(^"Pieces/ground/Skin")
	var grove := skin.get_node_or_null(^"SeasonStudy")
	if grove:
		while not grove.built:
			await stage.get_tree().process_frame
			if not is_instance_valid(grove):
				return
		Vale.dress_tree(root, grove.vale)
		if grove.climate > 0.0:
			snow(root)
		return
	var field := skin.get_node_or_null(^"Dressing")  # D는 한 물리 틱 뒤에 골안개를 넘긴다
	if not field:
		return
	while not field.shader_land or not field.shader_land.get_shader_parameter("vale"):
		await stage.get_tree().physics_frame
		if not is_instance_valid(field):
			return
	Vale.dress_tree(root, {"map": field.shader_land.get_shader_parameter("vale"),
			"bounds": field.shader_land.get_shader_parameter("vale_bounds")})


## 기와와 돌에 잔설을 얹는다. 나무와 먹선은 그대로다. 메타 indoors를 붙인 그림은 지붕 밑에 있어 건너뛴다.
static func snow(root: Node) -> void:
	for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if part.has_meta(&"indoors"):
			continue
		_cap(part.material_override)
		if part is MeshInstance3D:
			for i: int in part.get_surface_override_material_count():
				_cap(part.get_surface_override_material(i))


static func _cap(coat: Material) -> void:
	var paint := coat as ShaderMaterial
	if not paint or not paint.shader:
		return
	for path: String in FALL:
		if not paint.shader.resource_path.ends_with(path) or _capped.values().has(paint.shader):
			continue
		if not _capped.has(paint.shader):
			_capped[paint.shader] = _lay(paint.shader, FALL[path])
		paint.shader = _capped[paint.shader]
		if path.ends_with("stone.gdshader"):
			paint.set_shader_parameter("winter", true)
		if paint.next_pass:
			Ink.new().back(paint)


static func _lay(day: Shader, places: Dictionary) -> Shader:
	var code := day.code.replace(BRUSH, BRUSH + '\n#include "res://art/shared/season/snowcap.gdshaderinc"')
	for place: String in places:
		if not day.code.contains(place) or not day.code.contains(BRUSH):
			push_warning("built: 눈을 얹을 자리를 찾지 못했다 " + day.resource_path)
			return day
		code = code.replace(place, places[place])
	var copy := Shader.new()
	copy.resource_path = "res://art/shared/season/snowcap/" + day.resource_path.trim_prefix("res://")
	copy.code = code
	return copy
