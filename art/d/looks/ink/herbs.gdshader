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
	vec3 coal=ink(42,49,47), mid=ink(108,105,77), tip=ink(199,175,114);
	if(v.r>v.g+.045 || autumn){
		coal=ink(65,57,46); mid=ink(147,124,80); tip=ink(233,201,133);
		level+=.093*local_p.y;
	}
	vec3 col=lay(coal,mid,tip,level)+.046*streak+.033*traces;
	col=mix(col,ink(247,229,186),.88*smoothstep(.86,1.39,local_p.y+brush*.5));
	bool bloom=(v.b>v.g*.91 && v.r>.6)||(v.r>.88&&v.g>.66&&v.b<.28);
	if(bloom)col=patchiness>.28 ? ink(204,52,24):ink(233,216,179);
	float air=smoothstep(14.,42.,length(VERTEX))*.45;
	vec3 shade=col*vec3(.74,.766,.82)+ink(3,6,9);
	ALBEDO=vec3(1.);
	EMISSION=mix(shade*tint,ink(216,207,181),air);
	direct=max((col-shade)*tint,vec3(0.))*(1.-air);
}
void light(){
	DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.56,.27);
}
