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
	vec3 a;vec3 b;vec3 c;
	vec3 shade=vec3(.81,.758,.874);
	float bounce=.0;
	if (species==0){
		a=ink(16,54,77);b=ink(27,92,102);c=ink(87,149,117);
		level+=.21*speck+.075;
		shade=vec3(.67,.75,.9);
	}else if (species==1){
		a=ink(225,100,126); b=ink(254,149,164); c=ink(255,201,211);
		level+=.074+speck*.20;
		shade=vec3(.90,.816,.916);
		bounce=.026;
	}else if (species==2){
		a=ink(177,38,26);b=ink(249,63,18);c=ink(255,134,48);
		level+=.156+.34*speck+.12*dry+.12*sin(world_p.z*1.35+.87*world_p.x);
		shade=vec3(.91,.853,.85);
	}else if (species==4){
		a=ink(211,82,12);b=ink(252,151,35);c=ink(255,212,87);
		level+=.14;
	}else if (species==5){
		a=ink(22,70,87);b=ink(66,128,95);c=ink(167,213,104);
	}else if (species==6){
		a=ink(172,47,63);b=ink(227,58,74);c=ink(246,108,121);
		level=.15+local_p.y*.445+speck*.81+brush+.091*key;
		if(forsythia>.749){a=ink(197,124,3);b=ink(246,180,3);c=ink(251,218,54);}
		if(leaf.g>leaf.r*1.03){
			a=ink(17,77,75);b=ink(57,127,59);c=ink(127,174,68);
		}
	}else if (species==7){
		a=ink(28,92,69);b=ink(62,142,76);c=ink(151,192,74);
		if(autumn){a=ink(53,91,65);b=ink(110,139,57);c=ink(186,187,78);}
		level=.16+local_p.y*.922+brush+.2*key+.52*speck;
	}else{
		a=ink(206,122,52);b=ink(240,191,102);c=ink(255,234,170);
		level=.45+speck*.72+brush*.74+.15*key+.103*sin(world_p.x*3.+world_p.z)+.36*(local_p.y-1.33);
		shade=vec3(.91,.935,.96);
	}
	vec3 col=lay(a,b,c,level);
	col=mix(col, mix(a,c,clamp(level,0.,1.)),.24);
	col+=vec3(.044,.045,.036)*band(level+dry*.18,.942,.052);
	col+=vec3(.089*speck+brush*.148+dry*.012);
	ALBEDO=vec3(1.);
	float dist=length(VERTEX);
    // Air perspective between ridges. Keep colour around the walker.
    float air=.20*smoothstep(9.,42.,dist)+.19*smoothstep(45.,144.,dist)+.35*smoothstep(139.,347.,dist);
    float lane=world_p.y+dry*2.+7.*layin;
    float cloudbank=(1.-smoothstep(3.,16.,abs(lane-49.)))*smoothstep(85.,145.,dist);
    vec3 mist=mix(ink(93,143,172),ink(157,192,216),smoothstep(27.,105.,dist));
    mist=mix(mist,ink(213,236,249),.97*cloudbank);
    air+=cloudbank*(1.-air)*.76;
    if(species==2 || species==4){
        float sparks=band(level+dry*.18+speck*.31,.925,.049);
        col+=vec3(.038,.088,.082)*sparks;
        col=mix(col,ink(253,118,35),.12*smoothstep(24.,65.,dist));
    }
    vec3 shadow=col*vec3(.64,.74,.96)+vec3(.02,.042,.08+bounce);
    if(species==3)shadow=col*vec3(.91,.845,.82)+vec3(.01,.012,.047);
    if(species==2||species==4)shadow=col*vec3(.84,.715,.7)+vec3(.035,.0,.015);
    float rim=band(.43+clump+brush+.43*volume,.71,.055);
    vec3 lit=col+vec3(.056,.026,-.008)*rim;
    EMISSION=mix(shadow,mist,air);
    direct=max(lit-shadow,vec3(0.))*(1.-air);
}
void light(){
	DIFFUSE_LIGHT+=direct*.175*band(ATTENUATION,.48,.29);
}
