shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool snow;
#define SS_PILE
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 world_p;
varying vec3 local_p;
varying vec3 world_n;
varying vec3 sunlight;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(world_n);
	float d = length(VERTEX);
	vec2 at = mat2(vec2(.904,-.427),vec2(.427,.904))*local_p.xz;
	at.y += .53*local_p.y;
	float key = dot(n, SS_SUN);
	float wash = ss_wash(at, dFdx(at), dFdy(at), d, .41);
	float scuff = texture(paper, at*vec2(.6,2.4)).r-.57;
	float hand = .32*wash + .83*scuff;
	vec3 c;
	if (snow) {
		// 바람받이 아래는 쪽빛, 솟은 등은 한지의 흰 여백으로 남긴다.
		float h = UV.x + .086*hand;
		float face = .57*n.y + .43*key + .16*hand + .12*(h-.45);
		float lightness = smoothstep(.424,.552,face);
		vec3 foot = vec3(.29,.488,.692);
		vec3 half_ = mix(vec3(.522,.682,.84), vec3(.716,.848,.973),smoothstep(.0,.48,face));
		c = mix(foot,half_,smoothstep(.015,.38,h));
		c = mix(c,vec3(.994,.992,.974),lightness*smoothstep(.115,.49,h));
		c += .058*hand;
		// 눈등이 접힌 쪽에만 붓을 짧게 끊는다. 한 바퀴 감는 테두리는 만들지 않는다.
		float fold = h + .09*sin(8.*at.x + 2.3*at.y) + .09*hand;
		float bristle = 1.-smoothstep(.008,.028+fwidth(fold),abs(fold-.51));
		float curve = bristle*smoothstep(.03,.20,scuff+.13*wash)*smoothstep(.36,.50,UV.y);
		c = mix(c,vec3(.30,.514,.754),.55*curve*(1.-lightness));
	} else {
		// 겉잎 틈으로 보이는 눌린 적갈색 속잎.
		float value = .60*(1.-UV.x)+.20*key+.46*hand;
		c = mix(vec3(.476,.185,.049),vec3(.805,.286,.081),clamp(value,0.,1.));
	}
	float edge = ss_contour(n, normalize(CAMERA_POSITION_WORLD-world_p), .9, ss_press(hand,key));
	vec3 colour = ss_hold(c,edge*ss_carry(d)*(snow?.36:.74));
	vec4 air = ss_veil(world_p,d);
	vec3 lit = mix(colour,air.rgb,air.a);
	vec3 shade = mix(mix(ss_shade(colour,snow?1.:0.),colour,.23),air.rgb,air.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	sunlight = ss_direct(lit,shade);
}

void light() {
	DIFFUSE_LIGHT += sunlight * .195 * smoothstep(.31,.77,ATTENUATION);
}
