shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://art/shared/flame.gdshaderinc"

varying vec2 point;
varying float phase;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	phase = fract(dot(at.xz,vec2(.127,.219))) * 6.283;
	vec3 sight = normalize(CAMERA_POSITION_WORLD - at);
	vec3 right = normalize(vec3(sight.z, 0., -sight.x) + vec3(.00001, 0., 0.));
	vec3 up = mix(vec3(0., 1., 0.), normalize(cross(sight, right)), .45);
	point = VERTEX.xy + vec2(0., .39);
	// 카메라를 향해 다시 세운 면에도 장작과 같은 배율을 적용한다.
	vec3 offset = (right * point.x + up * point.y) * length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at + offset, 1.);
}

// 불꽃마다 밑동은 고정하고 올라가는 파동이 끝을 끌어당긴다.
// 돌아오는 한 주기마다 한쪽이 먼저 가늘어져 주 불길에서 갈라진다.
float tongue(vec2 p, float t, float root, float tall, float radius, float offset) {
	float wind = fire_gust(t * .93, offset);
	float h = p.y / (tall * (1. + .18 * wind));
	float u = clamp(h, 0., 1.);
	float curl = sin(9. * u - 5.5 * t + offset);
	float path = root * (1. - .32 * u) + u * (.115 * wind + .073 * curl);
	float wide = radius * fire_width(u) * (1. + .28 * sin(13.*u - 7.*t + offset));
	return (wide - abs(p.x - path)) / radius - 4. * abs(u - h);
}

// 비스듬한 한지의 결을 불길 방향으로 세운다. 밑에서부터 밝은 안료가 올라오고
// 얇은 갈필이 조금 늦게 따라온다. 먼 불꽃에서는 작은 획부터 명암에 합친다.
float flame_brush(vec2 flow) {
	vec2 nib = vec2(.891*flow.y + .454*flow.x, .891*flow.x - .454*flow.y);
	return clamp((texture(paper,nib,.85).r - .57) * 4.2, -1., 1.);
}

void fragment() {
	vec2 p = point;
	float t = TIME + phase;
	float y = max(p.y, 0.);
	float drift = sin(2.2 * t - y*5.) + .47 * sin(5.36*t - y*9.);
	p.x -= .09 * y * drift;
	// 한지 결은 불길과 함께 위로 움직인다. 실루엣을 잘게 쪼개지 않는다.
	float wash = texture(paper, vec2(p.x*1.35,p.y*.75 - .53*t)).r - .57;
	p.x += (.013 + .031*y) * wash;
	p.y += .035 * sin(p.x*23. + 2.8*t) + .024*wash;
	float field = tongue(p, t, -.016, .845, .18, .64);
	field = max(field, tongue(p + vec2(0., .035), t, -.194, .63, .099, 2.7));
	field = max(field, tongue(p + vec2(0., .048), t, .177, .58, .119, 4.2));
	field = max(field, tongue(p + vec2(0., .033), t, .282, .42, .073, 5.6));
	field = max(field, tongue(p + vec2(0., .030), t, -.27, .411, .069, 1.1));
	float belly = 1. - length((p - vec2(0.,.157)) / vec2(.282,.258));
	field = max(field, belly);
	// 실루엣을 바꾸지 않고 속불의 경계에서만 붓끝을 갈라 준다.
	float distance_m = length(VERTEX);
	vec2 flow = vec2(p.x - .043*y*sin(8.*y - 4.1*t), y);
	float wet = flame_brush((flow - vec2(0., .34*t)) * vec2(.68,.32));
	float dry = flame_brush((flow - vec2(.17, .255*t)) * vec2(1.84,.62));
	wet *= 1. - smoothstep(5.,17.,distance_m);
	dry *= 1. - smoothstep(3.,9.,distance_m);
	float load = .73*wet + .27*dry;
	float tooth = .116 * wash;
	float aa = max(.018, .75 * fwidth(field));
	// 밑동은 적갈색 먹으로 잡고 솟는 쪽은 한지 결에 따라 선을 끊는다.
	float root = 1. - smoothstep(.11,.48,p.y + .085*wash);
	float rim = root * clamp(.82 + .77*wash,.36,1.);
	float flame = smoothstep(-aa, .055+aa, field + tooth + .046*rim);
	float body = smoothstep(.027,.255,field + tooth - .077*y);
	float pigment = field - .84*y + tooth;
	float pale = smoothstep(.195,.48,pigment + .134 + .30*load);
	float white = smoothstep(.43,.64,pigment - .044 + .20*wet - .08*dry);
	vec3 fire = mix(vec3(1.,.249,.063), FLAME_GOLD, body);
	fire = mix(fire, vec3(1.,.833,.321), pale);
	fire = mix(fire, min(FLAME_GOLD + FLAME_HEART, vec3(1.)), white);
	// 흰 속불은 남겨 장작 사이로 빛이 비치도록 한다.
	float low = 1. - smoothstep(.07,.37,p.y + .12*wash + .072*body);
	vec3 ember = mix(vec3(.79,.127,.061),vec3(1.,.51,.112),pale);
	fire = mix(fire,ember,low * .88 * (1. - .82*white));
	// 금빛이 꺾이는 면에 주사를 한 번 얹고, 갈필의 밝은 결만 빛으로 남긴다.
	float body_wash = body * (1. - .86*white);
	float shadow = smoothstep(.07,.65,-load) * body_wash;
	float gold = smoothstep(.16,.76,dry + .32*wet) * body_wash;
	fire = mix(fire,fire * vec3(.91,.53,.42),.72*shadow);
	fire = mix(fire,vec3(1.,.945,.61),.65*gold);
	float ink = 1. - smoothstep(.021-aa, .069+aa, field + tooth);
	fire = mix(fire,vec3(.36,.077,.068),rim * ink);
	float heat = max(0., 1. - length((point-vec2(0.,.245)) / vec2(.81,.8)));
	float halo = pow(heat,2.4) * (.79 + .075 * fire_gust(t,.4));
	ALBEDO = mix(FLAME_HALO, fire, flame);
	ALPHA = max(flame, halo) * (1.-smoothstep(80.,128.,distance_m));
}
