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
    vec2 xy=world_p.xz+world_p.y*vec2(.37,.45);
    float plane=.54+.25*sin(1.05*xy.x+.73*xy.y)+.11*dab(xy*.052);
    float key=.42*(v.g-.2)+.18*dot(sun,world_n)+.29*local_p.y+.42*plane;
    vec3 a=ink(18,69,67), b=ink(43,133,98), c=ink(174,184,83);
    if(autumn || v.r>v.g+.045){
        a=ink(35,81,69); b=ink(160,143,54); c=ink(243,182,57);
        key+=.093*local_p.y;
    }
    vec3 field=mix(mix(a,b,band(key,.403,.023)),c,band(key,.65,.025));
    field=mix(field,ink(255,227,150),band(key,.876,.021));
    if((v.b>v.g*.91 && v.r>.6)||(v.r>.88&&v.g>.66&&v.b<.28)||(v.r>.68&&v.b>v.g+.04)){
        field=v.g>.77?ink(255,234,184):ink(237,59,23);
    }
    vec3 shade=mix(field,ink(13,46,57),.34);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=max(field-shade,vec3(0.));
}
void light(){ DIFFUSE_LIGHT+=direct*.48*band(ATTENUATION,.52,.14); }
