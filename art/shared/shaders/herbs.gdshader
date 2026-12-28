shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform bool autumn=false;
uniform float wind=1.;
uniform vec3 tint : source_color=vec3(1.);
void vertex(){
	local_p=VERTEX;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 p=world_p;
	float phase=TIME*1.52+p.x*.78+p.z*.41;
	float wave=sin(phase+.54*sin(TIME*1.84+p.z*.55))+.46*sin(phase*1.9-p.y*1.8);
	VERTEX.xz+=wind*.053*clamp(VERTEX.y,0.,1.9)*vec2(wave,.35*sin(phase+.33));
	VERTEX.x+=.23*smoothstep(0.,.56,VERTEX.y)*max(0.,.76-VERTEX.y)*sin(1.35+p.z*.46+p.x*.71);
}
void fragment(){
	vec3 v=COLOR.rgb;
	vec2 q=world_p.xz+world_p.y*vec2(.62,.67);
	float patchiness=dab(q*.061);
	float traces=dab(q*.39+vec2(.35,.2));
	float streak=dab(world_p.xy*vec2(.89,.5)+world_p.z*.23);
	float brush=patchiness*.25+traces*.125+streak*.085;
	float key=dot(sun,world_n);
	float level=.22+.78*(v.g-.3)+.175*(key-.3)+brush+.17*local_p.y;
	vec3 dark=ink(28,92,83);
	vec3 mid=ink(97,183,101);
	vec3 hi=ink(181,222,98);
	if(autumn){
		dark=ink(58,100,75);mid=ink(133,155,81);hi=ink(192,190,101);
        level+=.026+local_p.y*.09;
        if(patchiness+.15*streak>.22){
            dark=ink(88,107,63);mid=ink(164,161,75);hi=ink(233,188,77);
        }
	}
	bool petal=(v.b>v.g*.91 && v.r>.6)||(v.r>.88&&v.g>.66&&v.b<.28);
	bool straw=(v.r>v.g+.045);
	if(straw){
		dark=ink(83,115,67);mid=ink(147,153,76);hi=ink(238,195,102);
		level=.06+.655*v.g+.17*local_p.y+.146*key+brush;
	}
	vec3 actual=lay(dark,mid,hi,level);
	actual=mix(actual,mix(dark,hi,clamp(level,0.,1.)),.34);
	actual+=vec3(.024,.031,.015)*(streak+.59*traces);
	if(petal || (v.r>.68 && v.b>v.g+.04))actual=mix(v,vec3(1.,.945,.84),.095);
	actual=mix(actual,vec3(.98,.87,.61),.65*smoothstep(1.14,1.5,local_p.y));
	ALBEDO=vec3(1.);
	vec3 shade=actual*vec3(.67,.75,.88)+ink(3,14,34);
    if(autumn)shade=actual*vec3(.68,.75,.93)+ink(3,10,19);
    float fringe=smoothstep(.35,.68,local_p.y+brush*.45)*smoothstep(.17,.48,level);
    vec3 lit=actual+vec3(.088,.056,.031)*fringe;
    float air=smoothstep(14.,42.,length(VERTEX))*.32;
    EMISSION=mix(shade,ink(170,189,207),air);
    direct=max(lit-EMISSION,vec3(0.))*(1.-air);
}
void light(){
	DIFFUSE_LIGHT+=direct*.186*band(ATTENUATION,.56,.27);
}
