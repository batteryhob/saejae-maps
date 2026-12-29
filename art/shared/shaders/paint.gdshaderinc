// Display-referred pigment colours for Godot GL Compatibility.
uniform sampler2D paper: filter_linear_mipmap,repeat_enable;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 local_p;
varying vec3 direct;
const vec3 sun = vec3(-.386,.734,.559);
float dab(vec2 place){
	return clamp((texture(paper,place).r-.57)*3.9,-1.05,1.05);
}
float band(float x,float edge,float width){
	return smoothstep(edge-width,edge+width,x);
}
vec3 lay(vec3 a,vec3 b,vec3 c,float value){
	return mix(mix(a,b,band(value,.355,.052)),c,band(value,.725,.052));
}
vec3 ink(float r,float g,float b){return vec3(r,g,b)/255.;}
