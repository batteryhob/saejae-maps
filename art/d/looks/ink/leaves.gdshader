shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap,repeat_disable;
uniform int species = 0;
uniform bool autumn=false;
uniform float wind = 1.;
uniform float light_wrap = .28;
varying float forsythia;
void vertex(){
	forsythia=sin(MODEL_MATRIX[3].x*1.9+MODEL_MATRIX[3].z);
	local_p=VERTEX;
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	float phase=TIME*1.52+world_p.x*.78+world_p.z*.41;
	float wave=sin(phase+.54*sin(TIME*1.84+world_p.z*.55))+.46*sin(phase*1.9-world_p.y*1.8);
	float rise=(species==3 || species>=6)? clamp(VERTEX.y,0.,1.9)*.053 : (.031+.009*VERTEX.y)*(.74+.26*sin(UV.y*15.));
	VERTEX.xz+=wind*rise*vec2(wave, .35*sin(phase+.33));
}
void fragment(){
	vec4 leaf=texture(sprays,UV,.04);
	ALPHA=leaf.a;
	ALPHA_SCISSOR_THRESHOLD=mix((species==2||species==4)?.51:.33,.186,smoothstep(8.,34.,length(VERTEX)));
	vec2 q=world_p.xy+world_p.z*vec2(.43,.58);
	float layin=dab(q*.108);
	float dry=dab(q*.548+vec2(.13,.41));
	float brush=layin*.123+dry*.058;
	float key=dot(sun,world_n);
	vec3 block=local_p*vec3(1.61,2.4,1.5);
	float clump=.084*sin(block.y+.8*sin(block.x)+.43*block.z)+.065*cos(block.y*.7+block.z*.42);
	float speck=dot(leaf.rgb,vec3(.37,.45,.18))-.55;
	float volume=dot(sun,normalize(vec3(local_p.x,local_p.y-4.9,local_p.z)));
	float level=.456+volume*.239+(key-.4)*light_wrap*.6+brush+clump+speck*.22;
	// Deep pine clusters read as small accumulations of wet ink. Reserve
	// cinnabar for a few maple sprays, leaving more air between the rest.
	vec3 a=ink(22,34,37), b=ink(55,74,73), c=ink(128,142,128);
	float seal=0.;
	if (species==0){
		a=ink(10,21,26); b=ink(24,44,47); c=ink(75,102,98);
		level+=.21*speck+.051;
	} else if (species==3) {
		a=ink(144,105,66); b=ink(207,163,98); c=ink(252,229,177);
		level=.48+speck*.62+brush+.14*key+.35*(local_p.y-1.29);
	} else if (species==6 || species==7){
		level=.23+.75*local_p.y+brush+.18*key+.49*speck;
		a=ink(28,38,38); b=ink(78,93,76); c=ink(167,159,108);
		if(species==6 && leaf.r>leaf.g*1.14)seal=.94;
	} else {
		a=ink(27,39,45); b=ink(76,88,84); c=ink(160,166,141);
		level+=.22*speck+.11*dry;
		if (species==1){
			a=ink(137,101,96); b=ink(222,167,155); c=ink(250,220,201);
			level+=.097;
		} else if (species==4){
			a=ink(80,71,61); b=ink(159,136,97); c=ink(219,201,158);
		} else if(species==5) {
			a=ink(19,44,52); b=ink(55,94,83); c=ink(145,164,132);
		}
		float pool=.52*layin+.38*dry+.22*speck+clump;
		if(species==2 || species==1){
			seal=band(pool+.39*forsythia,.61,.087);
			if(forsythia>.928)seal=max(seal,.92*band(pool,.01,.093));
		}
		ALPHA*=smoothstep(-.65,-.18,pool);
	}
	float dist=length(VERTEX);
	vec3 col=lay(a,b,c,level);
	col=mix(col,mix(a,c,clamp(level,0.,1.)),.155);
	col+=.087*speck+.035*dry+.043*layin;
	col=mix(col,lay(ink(107,25,22),ink(193,43,22),ink(243,76,30),level+.08),seal);
	float air=.33*smoothstep(8.,34.,dist)+.29*smoothstep(29.,81.,dist)+.21*smoothstep(92.,212.,dist);
	float lane=world_p.y+dry*2.+6.*layin;
	float bank=(1.-smoothstep(5.,23.,abs(lane-49.)))*smoothstep(52.,114.,dist);
	vec3 mist=mix(ink(130,152,159),ink(232,227,211),smoothstep(31.,138.,dist));
	mist=mix(mist,ink(250,245,230),bank);
	air+=bank*(1.-air)*.91;
	vec3 shadow=col*vec3(.692,.749,.804)+vec3(.003,.011,.018);
	if(species==3)shadow=col*vec3(.87,.833,.79);
	shadow=mix(shadow,col,.46*seal);
	ALBEDO=vec3(1.);
	EMISSION=mix(shadow,mist,air);
	direct=max(col-shadow,vec3(0.))*(1.-air);
}
void light(){
	DIFFUSE_LIGHT+=direct*.208*band(ATTENUATION,.48,.29);
}
