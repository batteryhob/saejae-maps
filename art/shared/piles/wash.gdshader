shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool snow;
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec2 sweep = mat2(vec2(.904,-.427),vec2(.427,.904))*at;
	float hand = texture(paper,sweep*vec2(.69,1.26)).r-.57;
	float wash = texture(paper,at*.33).r-.57;
	float radius = length((sweep+vec2(.035,.01))*vec2(.90,1.09)) + .09*hand + .13*wash;
	float stain = 1.-smoothstep(.41,1.00,radius);
	float contact = 1.-smoothstep(.40,.79,radius);
	vec3 foot = snow?vec3(.178,.333,.552):vec3(.204,.088,.071);
	vec3 fade = snow?vec3(.487,.664,.83):vec3(.467,.243,.134);
	ALBEDO = mix(fade,foot,contact)+.117*hand;
	ALPHA = (.32*stain + .46*contact)*(1.-smoothstep(27.,58.,length(VERTEX)));
}
