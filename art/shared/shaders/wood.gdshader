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
	float chips=texture(bark,UV*vec2(.72,.31),.83).r-.39;
	float marks=dab(UV*vec2(1.04,.117)+.02*chips);
	float grain=dab(world_p.xy*vec2(.67,.094)+world_p.z*.16);
	float key=dot(world_n,sun)+.13*marks+.124*grain+chips*.163;
	float warm=smoothstep(.35,.6,COLOR.r);
	vec3 base=ink(60,57,65);
	vec3 middle=mix(ink(84,68,65),ink(104,75,54),warm);
	vec3 lit=mix(ink(137,91,67),ink(160,109,66),warm);
	vec3 wood=mix(base,middle,band(key,.1,.049));
	wood=mix(wood,lit,band(key,.63,.052));
	wood+=ink(44,36,19)*band(key+.21*marks,.96,.04);
	wood=wood*(.93+.07*smoothstep(-.1,.42,local_p.y))+.034*grain+.021*marks+.07*chips;
	ALBEDO=vec3(1.);
	EMISSION=wood*vec3(.63,.72,.89)+ink(3,10,12);
	direct=max(wood-EMISSION,vec3(0.));
}
void light(){
	DIFFUSE_LIGHT+=direct*.34*band(ATTENUATION,.48,.22);
}
