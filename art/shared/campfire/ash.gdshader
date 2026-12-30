shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float heat = 1.;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	float stain = texture(paper,ground*.48).r - .57;
	float grain = texture(paper,ground*vec2(1.7,3.8)).r - .57;
	float r = length(ground) + .119*stain + .037*grain;
	float foot = min(length(vec2(max(0.,abs(ground.x)-.416), abs(ground.y)-.18)),
			length(vec2(max(0.,abs(ground.y)-.334), abs(ground.x)-.16)));
	float contact = 1. - smoothstep(.02,.154,foot+.03*stain);
	float band = 1. - smoothstep(.345,.689,r);
	float ember = 1. - smoothstep(.075,.40,r + .10*grain);
	vec3 soot = mix(vec3(.21,.156,.162),vec3(.058,.034,.069),contact) + .148*stain + .06*grain;
	vec3 coals = vec3(1., .212, .032) * ember * (.82 + .15*sin(TIME*6.2 + 5.*stain));
	vec3 wash = mix(soot,vec3(.376,.147,.068),.63*band);
	ALBEDO = mix(soot,wash+coals,heat);
	ALPHA = max(contact*.88,band*.96) * (1.-smoothstep(23.,49.,length(VERTEX)));
}
