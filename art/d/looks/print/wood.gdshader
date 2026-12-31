shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D bark:source_color,filter_linear_mipmap_anisotropic;
void vertex(){
	local_p=VERTEX;
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
    float grain=texture(bark,UV*vec2(.86,.27),1.2).r;
    float key=dot(world_n,sun)+.16*(grain-.42)+.09*dab(UV*vec2(.69,.09));
    vec3 wood=mix(ink(21,31,44),ink(88,47,37),band(key,.19,.018));
    wood=mix(wood,ink(180,82,32),band(key,.685,.019));
    float gouge=UV.x*14.+.16*sin(UV.y*19.+UV.x*7.)+.39*grain;
    float aa=clamp(fwidth(gouge),.01,.5);
    float scratch=(1.-smoothstep(.042,.042+aa,abs(fract(gouge)-.5)))*(1.-smoothstep(.1,.41,aa));
    wood=mix(wood,ink(248,191,93),scratch*band(key,.34,.08)*.82);
    ALBEDO=vec3(1.);
    EMISSION=wood*.76;
    direct=wood*.24;
}
void light(){ DIFFUSE_LIGHT+=direct*.41*band(ATTENUATION,.48,.14); }
