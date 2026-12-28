shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float thaw = 0.;

#include "res://art/d/fall/sight.gdshaderinc"
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/hydro/current.gdshaderinc"
uniform vec4 eddy_pool;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

float brush(vec2 p) {
	return clamp(.5+(texture(paper,p*.123).r-.57)*2.65,0.,1.);
}

void fragment() {
	float depth = COLOR.r;
	float air = COLOR.b;
	float pool = COLOR.a;
	float edge = abs(UV.x);
	float dist = length(VERTEX);
	float rapid = smoothstep(.025,.25,COLOR.g);
	float detail = 1.-smoothstep(18.,83.,dist);
	// Along-flow brush strokes. The moving pigment follows the strip's
	// physical distance, so it travels downstream through every bend.
	vec2 p = vec2(UV.x*2.,UV.y-TIME*.79);
	float glaze = brush(p*vec2(1.7,.58));
	vec2 stroke = vec2(p.x*3.4+.67*glaze,p.y*1.17);
	float wash = brush(stroke);
	float ink = brush(vec2(stroke.x*1.4,UV.y*5.7-TIME*6.+1.8*glaze));
	float curl = mix(glaze,ink,detail);
	float glint = smoothstep(.67,.80,curl*.79+.21*wash)*detail;
	vec3 deep = mix(vec3(.048,.421,.481),vec3(.11,.41,.58),thaw);
	vec3 pale = mix(vec3(.421,.838,.723),vec3(.486,.832,.901),thaw);
	vec3 color = mix(pale,deep,smoothstep(.03,.78,depth+.34*(wash-.5)));
	color += .068*(glaze-.5)+.095*(wash-.5)*detail;
	// Thin broken rim and an off-white wash across shoals and plunge pools.
	float shore = smoothstep(.765,.995,edge+.13*(wash-.5)) * smoothstep(.32,.68,glaze);
	float foam = glint*.90+shore*.68+rapid*smoothstep(.47,.81,curl)*.53;
	foam += pool*smoothstep(.18,.67,.5*curl+.5*wash)*.92;
	float wake = running*(1.-smoothstep(.26,1.39,distance(world,traveller)));
	foam += wake*smoothstep(.35,.91,sin(23.*distance(world.xz,traveller.xz)-10.*TIME+glaze));
	if (air < .1) {
		float tooth = fibre(world.xz*vec2(.19,.28));
		receiving_pool(eddy_pool,world,TIME,tooth,2.*curl-1.,color,foam);
		foot_wash(world,dist,tooth,2.*curl-1.,2.*wash-1.,color,foam);
	}
	float thread = brush(vec2(UV.x*14.+glaze*.53,UV.y*.40-TIME*3.4));
	vec3 sheet = mix(vec3(.38,.762,.869),vec3(.96,.996,1.),smoothstep(.27,.76,.62*thread+.38*wash));
	color = mix(color,sheet,air);
	color = mix(color,vec3(.962,1.,1.),clamp(foam,0.,.95));
	float mist = .11*smoothstep(18.,71.,dist)+.35*smoothstep(67.,198.,dist)+.47*smoothstep(150.,366.,dist);
	ALBEDO = mix(color,vec3(.46,.689,.896),mist);
	float fade = 1.-smoothstep(.83,.99,edge+.055*(glaze-.5));
	fade *= mix(1.,smoothstep(.04,.44,thread+.29*glaze-.28*edge),air);
	fade *= mix(1.,yeoul_visible(CAMERA_POSITION_WORLD,world),air);
	float fall_fade = mix(.13,.96,smoothstep(.85,4.,dist));
	ALPHA = fade * mix(min(1.,.72+.25*depth+.22*pool),fall_fade*(.76+.22*thread),air);
}
