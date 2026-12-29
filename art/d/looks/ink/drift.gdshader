shader_type spatial;
render_mode cull_disabled, unshaded;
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
	ALBEDO=mix(vec3(.76,.14,.059),vec3(.80,.57,.26),smoothstep(.19,.62,COLOR.g));
}
