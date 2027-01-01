extends RefCounted
## 지은 것을 그 맵의 철에 들인다. 기도굴, 성황당, 서낭돌, 홍예다리가 함께 쓰고 다른 건물도 부를 수 있다.
##
##     if not await Built.settle(stage, self):
##         return
##
## 다 마치면 참을 준다. 기다리다 깨어났을 때 맵이나 건물이 트리에 없으면 거짓이고, 부른 쪽은 거기서 그친다.
##
## 골안개의 지도(vale)는 어느 맵에서나 넣는다. 눈이 남은 맵에서는 기와와 돌, 길 표식의 윗면에 눈을 얹는다. 밤빛(firstlight)과
## 비(monsoon)는 그 뒤에 맵 전체를 제 사본으로 돌린다. 해질녘(dusk)과 한겨울(frost)은 제가 심은 산수만 돌리므로
## 지은 것은 여기서 같은 붓으로 돌린다. 재질만 바꾸며, 파일에서 온 재질은 부르는 쪽이 먼저 복제해 두어야 한다.
## 다른 맵도 함께 쓰기 때문이다.

const Vale = preload("res://art/shared/season/vale.gd")
const Ink = preload("res://art/shared/season/ink.gd")
const WISH = preload("res://seonghwang/wish.gdshader")
# 눈을 받는 채색과, 그 글에서 바꿔 넣을 자리. 글이 고쳐져 찾지 못하면 오류를 낸다.
const BRUSH := '#include "res://art/shared/season/sansu.gdshaderinc"'
const FALL := {
	"jeongja/pavilion.gdshader": {  # 기와(2)와 화강암(3)
		"colour=max(colour,vec3(.02));": """float cover=pigment==2||pigment==3?ss_cap(n.y,load,.7*splash+.3*hand,ss_left(world_p)):0.;
    colour=ss_capped(colour,cover,tilt,splash);
    colour=max(colour,vec3(.02));""",
		"ss_shade(colour,0.)": "ss_shade(colour,cover)",
	},
	# 길 표식은 정자에서 글씨와 얼굴을 더한 별도 셰이더다. 복두와 날개(4),
	# 기둥 끝(0), 글판(6)의 윗면만 받는다. 이정표 앞뒤의 윗모서리에는 눈턱을 남긴다.
	"waymark/painted/pavilion.gdshader": {
		"colour=max(colour,vec3(.02));": """float cover=0.;
    if(way_kind==4 || way_kind==0 || way_kind==6){
        float left=ss_left(world_p);
        float fleck=.47*splash+.28*hand+.25*brush;
        cover=ss_cap(n.y,load,fleck,left);
        if(way_kind==6 || way_kind==0){
            float line=way_top-.029*left-.012*fleck;
            float aa_lip=max(.003,fwidth(local_p.y));
            float lip=smoothstep(line-aa_lip,line+aa_lip,local_p.y);
            cover=max(cover,lip*smoothstep(.18,.70,left));
        }
    }
    colour=ss_capped(colour,cover,tilt,splash);
    colour=max(colour,vec3(.02));""",
		"ss_shade(colour,0.)": "ss_shade(colour,cover)",
	},
	"art/d/stone/stone.gdshader": {  # 산의 바위는 윗면이 다 희다. 지은 돌은 지붕처럼 그 자리의 추위를 따른다
		"cover=smoothstep(.30,.48,.60*n.y+.40*plane.y+.20*wide);": "cover=ss_cap(.60*n.y+.40*plane.y,1.,1.2*wide,ss_frost(wp));",
	},
}

static var _capped := {}  # 한낮의 셰이더 → 눈 얹은 사본. 맵을 건너가도 한 번만 만든다


static func settle(stage: Node, root: Node) -> bool:
	if not stage.is_inside_tree():  # root는 여기서 묻지 않는다. gwan/test_gate.gd는 트리에 넣지 않은 견본을 들인다
		return false
	if not stage.snapshot().playable:
		await stage.playable
		if _gone(stage, root):  # 같은 신호를 먼저 받은 쪽이 맵을 떠났다
			return false
	var skin := stage.get_node(^"Pieces/ground/Skin")
	var grove := skin.get_node_or_null(^"SeasonStudy")
	if grove:
		while not grove.built:
			await stage.get_tree().process_frame
			if _gone(stage, root):  # 다른 맵에서 온 돌은 맵이 다 서기 전에 제자리로 돌아가 사라지기도 한다
				return false
		Vale.dress_tree(root, grove.vale)
		if grove.climate > 0.0:
			snow(root, grove.frost != null)
		if grove.dusk or grove.frost:
			turn(root, grove)
		return true
	var field := skin.get_node_or_null(^"Dressing")  # D는 한 물리 틱 뒤에 골안개를 넘긴다
	if not field:
		return true
	if not field.shader_land or not field.shader_land.get_shader_parameter("vale"):
		await field.mist_settled  # 그 전에 떠난 맵은 알리지 않는다. 기다리던 건물도 맵과 함께 사라진다
		if _gone(stage, root):
			return false
	Vale.dress_tree(root, {"map": field.shader_land.get_shader_parameter("vale"),
			"bounds": field.shader_land.get_shader_parameter("vale_bounds")})
	return true


# 기다리는 사이에 맵이나 건물이 트리를 떠났는가. 해제된 노드도 받아야 해서 인자에 형을 적지 않는다.
static func _gone(stage, root) -> bool:
	return not (is_instance_valid(stage) and stage.is_inside_tree() and is_instance_valid(root) and root.is_inside_tree())


## 기와와 돌, 길 표식의 윗면에 눈을 얹는다. 그 밖의 목재와 먹선은 그대로다. 메타 indoors를 붙인 그림은 지붕 밑에 있어 건너뛴다.
## deep: 한겨울(M–O). 돌의 눈은 산의 바위처럼 frost.gd가 두껍게 얹으므로 켜 두기만 한다.
static func snow(root: Node, deep := false) -> void:
	for paint: ShaderMaterial in _coats(root, true):
		if deep and paint.shader.resource_path.ends_with("art/d/stone/stone.gdshader"):
			paint.set_shader_parameter("winter", true)
		else:
			_cap(paint)


## 해질녘과 한겨울의 붓으로 돌린다. 탄 자리에서는 돌과 기둥 밑이 그을리고, 멀리서는 연기와 눈보라에 함께 묻힌다.
## 소원성취돌은 갓 옮겨 온 것이라 그을리지 않는다. 처마 밑의 돌에는 눈이 솟지 않게 한겨울의 붓을 대지 않는다.
static func turn(root: Node, grove: Node) -> void:
	var season = grove.dusk if grove.dusk else grove.frost
	for paint: ShaderMaterial in _coats(root, season == grove.frost):
		var day := paint.shader
		paint.shader = season.relight(day)
		if paint.shader == day:
			continue
		if grove.dusk and day != WISH:
			season.brand(paint)
		if paint.next_pass:
			grove.ink.back(paint)


# 건물의 채색. 먹선은 뺀다. outside면 지붕 밑의 것도 뺀다.
static func _coats(root: Node, outside: bool) -> Array[ShaderMaterial]:
	var coats: Array[ShaderMaterial] = []
	for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if part.name == &"Meok" or outside and part.has_meta(&"indoors"):
			continue
		var worn: Array[Material] = [part.material_override]
		if part is MeshInstance3D:
			for i: int in part.get_surface_override_material_count():
				worn.append(part.get_surface_override_material(i))
		for coat in worn:
			if coat is ShaderMaterial and coat.shader and not coats.has(coat):
				coats.append(coat)
	return coats


static func _cap(paint: ShaderMaterial) -> void:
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
			push_error("built: 눈을 얹을 자리를 찾지 못했다 " + day.resource_path)
			return day
		code = code.replace(place, places[place])
	var copy := Shader.new()
	copy.resource_path = "res://art/shared/season/snowcap/" + day.resource_path.trim_prefix("res://")
	copy.code = code
	return copy
