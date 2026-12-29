// The two mountain streams of A and F, from the shallow channel over the lip.
// The channel is a clear wash over still stones, with silver strokes running on
// it. The falling sheet is left as paper, with a few hairs of ink where it parts.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float thaw = 0.;

#include "res://art/d/fall/sight.gdshaderinc"
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/hydro/current.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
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
	// The moving pigment follows the strip's physical distance, so it travels
	// downstream through every bend.
	vec2 p = vec2(UV.x*2.,UV.y-TIME*.79);
	float glaze = brush(p*vec2(1.7,.58));
	vec2 stroke = vec2(p.x*3.4+.67*glaze,p.y*1.17);
	float wash = brush(stroke);
	float ink = brush(vec2(stroke.x*1.4,UV.y*5.7-TIME*6.+1.8*glaze));
	float curl = mix(glaze,ink,detail);
	// What belongs to the bed lies still: its tooth, its stones, its pools and riffles.
	float tooth = fibre(world.xz*vec2(.19,.28));
	float bed = fibre(world.xz*vec2(.51,.68)+.016*tooth);
	float swell = clamp((textureLod(paper,vec2(UV.x*.05+.31,UV.y*.029),5.).r-.57)*8.,-1.,1.);
	// Every mark gives way round the walker, so that the rings at the ankle can be read.
	float reach = distance(world,traveller);
	float calm = 1.-smoothstep(.75,2.2,reach);

	// Deep in the thread of the stream, thin towards both banks.
	float body = .74*depth*(1.-.42*smoothstep(.25,1.,edge))+.12*swell+.05*tooth+.04*(glaze-.5);
	vec3 color = ss_water(body,thaw);
	color = mix(color,ss_water(floor(body*7.+.5)/7.,thaw),.36);
	float thin = detail*(1.-smoothstep(.16,.50,body));
	color = mix(color,color*vec3(.62,.84,.88),.50*thin*smoothstep(.10,.48,-bed-.20*tooth));
	color = mix(color,vec3(.885,.935,.815),.30*thin*smoothstep(.30,.62,bed));
	color = ss_gleam(color,normalize(CAMERA_POSITION_WORLD-world).y);

	vec2 course = vec2(UV.x*1.4+.15*sin(UV.y*.83)+.07*tooth,UV.y);
	vec3 hand = ss_galpil(course,TIME,dist,rapid);
	color = ss_stream(color,hand,rapid,thaw,calm);
	// A broken rim of paper at the shoals, foam only where the bed drops.
	float shore = smoothstep(.765,.995,edge+.13*(wash-.5)) * smoothstep(.32,.68,glaze);
	float foam = shore*.44+rapid*(.34*smoothstep(.70,1.,hand.x)+.30*smoothstep(.62,.90,curl));
	foam += .90*ss_glitter(world.xz,TIME,dist,.42)*(.30+.70*hand.z)*(1.-air);
	foam *= 1.-.85*calm;
	foam += pool*smoothstep(.18,.67,.5*curl+.5*wash)*.92;
	// Rings at the ankle: a white line and the dark trough that carries it.
	float splash = running*(1.-smoothstep(.26,1.50,reach));
	float rings = sin(23.*distance(world.xz,traveller.xz)-10.*TIME+glaze);
	color = mix(color,SS_DEEP*vec3(1.,.86,.90),.46*splash*smoothstep(.20,.95,-rings));
	foam += splash*smoothstep(.35,.91,rings);
	if (air < .1) {
		receiving_pool(eddy_pool,world,TIME,tooth,2.*curl-1.,color,foam);
		foot_wash(world,dist,tooth,2.*curl-1.,2.*wash-1.,color,foam);
	}
	float thread = brush(vec2(UV.x*14.+glaze*.53,UV.y*.40-TIME*3.4));
	// Falling water only parts lengthwise. Its course is counted in long units, so
	// a line cannot wander sideways and read as a crack.
	vec2 hair = ss_current(vec2(UV.x*3.1,UV.y*.24),TIME*.72,1.);
	vec3 sheet = mix(vec3(.620,.870,.960),SS_FOAM,smoothstep(.18,.46,.62*thread+.38*wash));
	sheet = mix(sheet,vec3(.260,.600,.780),.40*hair.y);
	color = mix(color,sheet,air);
	color = mix(color,SS_FOAM,clamp(foam*(1.-.7*air),0.,.95));
	vec4 veil = ss_veil(world,dist);
	ALBEDO = mix(color,veil.rgb,veil.a);
	float fade = 1.-smoothstep(.83,.99,edge+.055*(glaze-.5));
	fade *= mix(1.,smoothstep(.04,.44,thread+.29*glaze-.28*edge),air);
	fade *= mix(1.,yeoul_visible(CAMERA_POSITION_WORLD,world),air);
	float fall_fade = mix(.13,.96,smoothstep(.85,4.,dist));
	ALPHA = fade * mix(min(1.,.76+.22*depth+.20*pool),fall_fade*(.80+.20*thread),air);
}
