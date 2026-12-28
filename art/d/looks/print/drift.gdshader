shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float wind=1.;
void vertex(){
	if(UV.y>.0){
		float t=wind*TIME;
		float rate=.37+.29*UV.y;
		float phase=t*1.14+UV.x;
		VERTEX.y += mod(UV2.x+.1-rate*t,6.1)-.1-UV2.x;
		VERTEX.xz+=wind*vec2(.65*sin(phase)+.42*cos(.52*phase),.32*sin(phase*.75));
	}
}
void fragment(){
    if(length(VERTEX)<1.9) discard;
    vec3 print_ink=COLOR.g>.714?vec3(.99,.78,.28):vec3(.85,.18,.048);
    if(COLOR.b>.46)print_ink=vec3(.99,.79,.64);
    ALBEDO=vec3(0.);
    EMISSION=print_ink;
}
