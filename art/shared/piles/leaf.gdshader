shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#define SS_PILE
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 world_p;
varying vec3 local_p;
varying vec3 world_n;
varying vec3 sunlight;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float d = length(VERTEX);
	vec3 n = normalize(world_n);
	if (n.y < 0.) n = -n;
	float key = dot(n, SS_SUN);
	vec2 at = UV.yx * vec2(.113,.39) + local_p.xz;
	float hand = texture(paper,at).r-.57;
	float blot = texture(paper,local_p.xz*.89+vec2(.46,.22)*local_p.y).r-.57;
	float lightness = .805 + .143*smoothstep(.16,.42,key+.5*hand) + .21*blot+.148*hand;
	// 바깥 끝의 비색, 접힌 두 면의 농담. 밑에 깔리는 쪽을 더 진하게 잡는다.
	vec3 c = COLOR.rgb * (lightness + .066*UV2.x);
	c += vec3(.042,.039,.005) * smoothstep(.26,.65,UV.y);
	float shade_line = 1.-smoothstep(.02,.31,UV2.x);
	c = mix(c, c*vec3(.806,.69,.79), shade_line);
	// 서너 픽셀이 안 되는 잎맥은 넓게 번지지 않도록 걷는다.
	float aa = max(.001,fwidth(UV.x));
	float near_ = 1.-smoothstep(.065,.24,aa);
	float stem = 1.-smoothstep(.013,.032+aa,abs(UV.x+.017*hand));
	c = mix(c,mix(c,vec3(1.,.809,.365),.48),near_*stem*smoothstep(-.2,.11,UV.y)*(1.-smoothstep(.48,.84,UV.y)));
	float edge = smoothstep(.88,.998,UV2.x+.083*hand);
	c = ss_hold(c, .65*near_*edge);
	vec4 air = ss_veil(world_p,d);
	vec3 lit = mix(c,air.rgb,air.a);
	vec3 shade = mix(mix(ss_shade(c,0.),c,.51),air.rgb,air.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	sunlight = ss_direct(lit,shade);
}

void light() {
	DIFFUSE_LIGHT += sunlight * .195 * smoothstep(.31,.77,ATTENUATION);
}
