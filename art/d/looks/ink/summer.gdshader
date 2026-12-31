// Leave paper showing through the upper sky, with a pale wash at the horizon.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float azimuth : hint_range(-3.142,3.142) = 0.0;
uniform float elevation : hint_range(-.15,.2) = 0.0;
void sky(){
    vec3 d=EYEDIR;
    vec2 h=mat2(vec2(cos(azimuth),sin(azimuth)),vec2(-sin(azimuth),cos(azimuth)))*d.xz;
    float y=d.y-elevation;
    vec2 uv=vec2(h.x+h.y*.46,y-.145*h.y+.052*h.x);
    float wet=texture(paper,uv*vec2(.45,1.43)).r-.57;
    float dry=texture(paper,uv*vec2(1.11,4.52)).r-.57;
    float veil=abs(y-.15+.044*sin(h.x*6.+1.8*h.y)+.066*wet+.021*dry);
    float swipe=(1.-smoothstep(.0,.11,veil))*smoothstep(-.12,.19,.52*h.x-.59*h.y+.31*wet);
    vec3 sheet=vec3(.973,.952,.888);
    COLOR=sheet+wet*.036+dry*.029-vec3(.117,.079,.033)*swipe;
}
