// D의 길에 떨어져 있는 꽃잎. 공중의 꽃잎은 firstlight/flying_petals.gdshader가 맡는다.
// 바람머리가 지나는 동안만 들썩이고 도로 눕는다. UV.x는 장마다 다른 박자다.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float wind=1.;
#include "res://art/shared/season/wind.gdshaderinc"
void vertex(){
	float stir=wind*smoothstep(.45,1.,sw_gust(VERTEX.xz,TIME));
	VERTEX.y+=.034*stir*abs(sin(6.3*TIME+UV.x));
	VERTEX.xz+=SW_WAY*(.050*stir*(.6+.4*sin(4.1*TIME+2.*UV.x)));
}
void fragment(){
	if(length(VERTEX)<1.9) discard;
	ALBEDO=COLOR.rgb;
	ROUGHNESS=1.;
	EMISSION=COLOR.rgb*.052;
}
