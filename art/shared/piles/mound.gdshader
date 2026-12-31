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
	float key = dot(n, SS_SUN);
	vec3 c;
	float hand;
	if (snow) {
		// 푸른 안료는 밑동과 등진 면에 모은다. 위는 희게 비워 눈의 둥근 면을 살린다.
		vec2 grain = vec2(at.x + .28*at.y, local_p.y + .16*at.y);
		float blot = ss_wash(grain, dFdx(grain), dFdy(grain), d, .55);
		float fibre = texture(paper, grain*vec2(.31,2.4)).r-.57;
		hand = .34*blot + .55*fibre;
		float h = UV.x + .065*hand;
		float face = .26*n.y + .28*key + .532*h + .105*hand;
		float lightness = smoothstep(.346,.50,face);
		vec3 blue = mix(vec3(.478,.653,.806), vec3(.754,.876,.97), smoothstep(.01,.58,h+.07*key));
		c = mix(blue,vec3(.992,.99,.978),lightness*smoothstep(.04,.40,h));
		c += .052*hand;
		// 그늘에만 눈의 둥근 면을 따라 짧은 가로 붓결을 둔다.
		float fold = h + .038*sin(7.*at.x + 3.*at.y) + .065*hand;
		float bristle = 1.-smoothstep(.006,.026+fwidth(fold),abs(fold-.353));
		float curve = bristle*smoothstep(.012,.19,fibre+.16*blot)*smoothstep(.36,.52,UV.y);
		c = mix(c,vec3(.43,.64,.826),.42*curve*(1.-lightness));
	} else {
		at.y += .53*local_p.y;
		float wash = ss_wash(at, dFdx(at), dFdy(at), d, .41);
		float scuff = texture(paper, at*vec2(.6,2.4)).r-.57;
		hand = .32*wash + .83*scuff;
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
