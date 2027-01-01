extends RefCounted
## 너럭여울에서 고른 A·B 중간 비율. 로컬 -Z가 앞, 장승은 +X, 이정표는 -X를 가리킨다.
## 외형만 만든다. 지형과의 접점, 길의 방향과 계절은 설치하는 쪽에서 정한다.
const Wood := preload("res://jeongja/paint.gd")
const Ink := preload("res://art/shared/season/ink.gd")
const GUARDIAN := preload("jangseung.glb")
const GUIDE := preload("guide.glb")
const GLYPHS := preload("glyphs.png")
const DESTINATIONS := ["송곳니재", "감투바위재", "용추물목", "노을고개", "학둥지봉"]
# 각 원형의 부재별 채색. 이름이 바뀐 부재를 몸통이나 기둥으로 칠하지 않는다.
const GUARDIAN_PARTS := {&"Trunk": 1, &"Gwan": 4, &"WingL": 4, &"WingR": 4}
const GUIDE_PARTS := {&"Post": 0, &"Board": 6, &"LowerPin": 7, &"TopPin": 7}
const UNIFORMS := """
uniform int way_kind = 0;
uniform float way_top = 0.;
uniform bool mirror_sign = false;
uniform sampler2D letters : filter_linear_mipmap_anisotropic, repeat_disable;
"""
const ADD := """
    vec2 p = UV2;
    vec3 way_ink=vec3(.081,.059,.079)+.018*brush;
    if(way_kind==1){
        float front=1.-smoothstep(-.05,.05,local_p.z);
        float x=abs(p.x);
        float y=p.y+.0018*hand+.00095*dab.g;
        float outer=1.-smoothstep(.119,.143,x);
        vec2 ck = (vec2(x,y)-vec2(.107,1.609))/vec2(.035,.019);
        float cheek=1.-smoothstep(.53,1.18,length(ck)+.16*brush);
        colour=mix(colour,colour*vec3(1.09,.46,.39),front*cheek*.88);
        float brow_t=(x-.077)/.066;
        float arch=1.-brow_t*brow_t;
        float eyes=1.-smoothstep(.0025,.0105,abs(y-1.671-.033*arch)-.003*arch);
        eyes*=smoothstep(.022,.038,x)*outer;
        float brow=1.-smoothstep(.008,.016,abs(y-1.741-.045*arch)-.006*arch);
        brow*=smoothstep(.002,.021,x)*(1.-smoothstep(.115,.145,x));
        float distance_=abs(y-1.519-.033*x*x/.011);
        float smile=(1.-smoothstep(.006,.011,distance_-.005*(1.-x/.125)))*(1.-smoothstep(.087,.113,x));
        float vermilion=(1.-smoothstep(.014,.028,distance_))*(1.-smoothstep(.074,.119,x));
        colour=mix(colour,colour*vec3(1.07,.52,.49),vermilion*front*.74);
        colour=mix(colour,way_ink*1.25,front*max(max(eyes,smile),.925*brow));
    }
    else if(way_kind==4){
        float light_ink=clamp(.24+.27*tilt+.24*brush+.20*hand+.22*(load-.86),0.,1.);
        vec3 blue_ink=mix(vec3(.048,.053,.095),vec3(.343,.416,.477),light_ink);
        colour=mix(blue_ink,colour,.125+.10*max(.0,brush)+.04*hand);
    }
    else if(way_kind==6){
        // A 70 mm board centred at z = -0.109. Keep the wood wash on both faces.
        float depth = local_p.z + .109;
        float face=smoothstep(.008,.025,abs(depth));
        float bounce_wood=mix(.295,.16,lit1);
        colour=mix(colour,vec3(.87,.652,.391)+.14*brush+.038*hand,face*bounce_wood);
        // Moonlight on the bare plank lifts the grain under the ink.
#ifdef SS_FIRSTLIGHT_HOUR
        float snow_bounce=1.-smoothstep(.15,.38,fl_hour);
        colour=mix(colour,vec3(.953,.829,.657)+.11*brush+.03*hand,face*snow_bounce*.71);
#endif
        // The approach is local -Z. Mirroring the arrow only flips X.
        if(depth < 0.){
            vec2 st = p + vec2(.003*dab.r+.001*hand,.006*sin(p.x*19.)+.004*brush+.005*dab.g+.01*(p.x-.5));
            if(mirror_sign) st.x=1.-st.x;
            float writing=texture(letters,st).r;
            float dry_ink=clamp(.895-.16*dab.g-.13*hand-.19*max(0.,brush),.47,.973);
            vec3 cut=mix(vec3(.11,.06,.068),vec3(.31,.094,.042),clamp(.28+.26*hand,.0,1.));
            colour=mix(colour,cut,face*writing*dry_ink);
        }
    }
    else if(way_kind==7){
        colour*=vec3(.62,.54,.56);
    }
"""

static var _pen: Shader
static var _atlas: Image


static func make(guardian: bool, mirrored: bool, letters: Texture2D) -> Node3D:
	var wood := (GUARDIAN if guardian else GUIDE).instantiate() as Node3D
	# 먹선은 부재가 아니라 표식 한 기를 한 몸으로 두른다. 뒤집는 배율은 안쪽 wood에만 걸고 몸은 root로 잡는다.
	# wood를 몸으로 주면 거울상에서 크기가 음수로 재여 선이 모두 사라진다.
	var root := Node3D.new()
	root.name = wood.name
	root.add_child(wood)
	var ink := Ink.new()
	var parts := wood.find_children("*", "MeshInstance3D", true, false)
	var kinds := GUARDIAN_PARTS if guardian else GUIDE_PARTS
	var missing := kinds.duplicate()
	for part: MeshInstance3D in parts:
		if not missing.erase(part.name) or not part.mesh or part.mesh.get_surface_count() != 1:
			push_error("길 표식 부재 오류: %s/%s" % [wood.name, part.name])
			root.free()
			return null
		ink.trace(part, "boulder", false, root)
	if not missing.is_empty():
		push_error("길 표식 부재 누락: %s %s" % [wood.name, missing.keys()])
		root.free()
		return null
	Wood.paint(wood, true, 0.88)
	if not _pen:
		_pen = _brush()
		if not _pen:
			root.free()
			return null
	for part: MeshInstance3D in parts:
		var mat := part.get_surface_override_material(0) as ShaderMaterial
		if not mat:
			root.free()
			return null
		mat.shader = _pen
		mat.set_shader_parameter("way_kind", kinds[part.name])
		if part.name in [&"Board", &"Post"]:
			mat.set_shader_parameter("way_top", part.get_aabb().end.y)
		if part.name == &"Board":
			mat.set_shader_parameter("letters", letters)
			mat.set_shader_parameter("mirror_sign", mirrored)
	if mirrored:
		wood.scale.x = -1.0
	return root


# 계절마다 사본을 경로로 구분한다. 독립된 이름이 없으면 첫빛과 장마가 이 채색을 건너뛴다.
static func _brush() -> Shader:
	var source := Wood.LOOK.code
	var finish := "    colour=max(colour,vec3(.02));"  # built.gd도 이 줄을 찾아 눈을 얹는다
	var uniforms := "uniform float paint_load"
	if source.count(uniforms) != 1 or source.count(finish) != 1:
		push_error("정자 채색에 길 표식 붓결을 넣을 자리가 없습니다.")
		return null
	var pen := Shader.new()
	pen.resource_path = "res://waymark/painted".path_join(Wood.LOOK.resource_path.get_file())
	pen.code = source.replace(uniforms, UNIFORMS + uniforms).replace(finish, ADD + finish)
	return pen


# 앞 다섯 줄은 지명, 끝 두 줄은 0~5와 6~9, 소수점, 리. 획을 먼저 한 줄로 합쳐
# 밉맵을 만드므로 멀리 물러나도 옆 글자가 번지지 않는다.
static func label(dest: String, distance_ri: float) -> Texture2D:
	var row := DESTINATIONS.find(dest)
	if row < 0 or distance_ri <= 0 or not is_finite(distance_ri):
		push_error("이정표 지명이나 거리를 확인하세요. %s %s" % [dest, distance_ri])
		return null
	if not _atlas:
		_atlas = GLYPHS.get_image()
		_atlas.convert(Image.FORMAT_R8)
	var name_width := dest.length() * 200 + 16
	var digits := String.num(distance_ri, 1).trim_suffix(".0")
	var slots: Array[Rect2i] = []
	var width := name_width + 20
	for symbol in digits:
		var rect := Rect2i(600, 1536, 60, 256)
		if symbol != ".":
			var n := symbol.to_int()
			rect = Rect2i((n % 6) * 150, 1280 if n < 6 else 1536, 150, 256)
		slots.append(rect)
		width += rect.size.x
	slots.append(Rect2i(660, 1536, 196, 256))
	var line := Image.create_empty(width + 196, 256, false, Image.FORMAT_R8)
	line.blit_rect(_atlas, Rect2i(0, row * 256, name_width, 256), Vector2i.ZERO)
	var x := name_width + 20
	for rect in slots:
		line.blit_rect(_atlas, rect, Vector2i(x, 0))
		x += rect.size.x
	line.generate_mipmaps()
	return ImageTexture.create_from_image(line)
