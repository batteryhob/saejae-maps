shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D bark:source_color,filter_linear_mipmap_anisotropic;
void vertex(){
	local_p=VERTEX;
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	float chips=texture(bark,UV*vec2(.72,.31),.83).r-.39;
	float marks=dab(UV*vec2(1.04,.117)+.02*chips);
	float grain=dab(world_p.xy*vec2(.67,.094)+world_p.z*.16);
	float key=dot(world_n,sun)+.13*marks+.124*grain+chips*.163;
	float warm=smoothstep(.35,.6,COLOR.r);
	// Broken upright bark strokes, leaving patches of pale paper in the light.
	float split=dab(world_p.xy*vec2(1.39,.14)+.82*world_p.z+chips*.026);
	vec3 wood=lay(ink(16,23,26),ink(44,46,42),ink(106,91,72),.21+.53*key+.21*split);
	wood=mix(wood,ink(185,158,115),.78*band(.74*key+.22*marks+.24*split,.8,.046));
	wood=mix(wood,ink(9,16,19),.82*band(-split-.59*grain-.34*chips,.66,.085));
	wood+=.026*grain+.027*marks+.047*chips;
	float dist=length(VERTEX);
	float air=.53*smoothstep(11.,52.,dist)+.35*smoothstep(42.,113.,dist);
	vec3 shade=wood*vec3(.73,.79,.87);
	ALBEDO=vec3(1.);
	EMISSION=mix(shade,ink(208,209,196),air);
	direct=max(wood-shade,vec3(0.))*(1.-air);
}
void light(){
	DIFFUSE_LIGHT+=direct*.215*band(ATTENUATION,.48,.22);
}
