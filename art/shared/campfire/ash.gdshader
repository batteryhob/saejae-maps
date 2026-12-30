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
	// 폭포 발치처럼 옅은 먹, 중간 먹, 진한 먹을 서로 다른 결에서 푼다.
	// 아랫단 장작을 따라 붓을 눕힌다. 불빛이 흔들려도 발치의 붓자국은 움직이지 않는다.
	vec2 nib = vec2(.891*ground.y + .454*ground.x, .891*ground.x - .454*ground.y);
	float tide = texture(paper,nib * .24 + vec2(.29,.11)).r - .57;
	float stroke = texture(paper,nib * vec2(.93,.39) + vec2(.57,.32)).r - .57;
	float reach = length(ground * vec2(.94,1.10));
	float pale = 1. - smoothstep(.59,1.07,reach + .51*tide + .21*stroke);
	float mid = 1. - smoothstep(.42,.79,reach - .25*tide + .37*stroke + .18*stain);
	float deep = 1. - smoothstep(.31,.60,r + .14*grain - .21*stroke);
	float brush = 1. - smoothstep(1.06,1.25,max(abs(ground.x),abs(ground.y)));
	float spread = heat * brush * (.34*pale + .39*mid + .27*deep);
	vec3 wash = mix(vec3(.64,.315,.142),vec3(.345,.135,.111),mid);
	wash = mix(wash,vec3(.141,.063,.095),max(deep,contact)) + .16*stroke + .09*stain;
	ALBEDO = mix(soot,wash+coals,heat);
	ALPHA = max(max(contact*.94,band*.96),spread) * (1.-smoothstep(23.,49.,length(VERTEX)));
}
