// 마루에서 뜯겨 나가는 눈. 바람이 넘어가는 산마루와 벼랑 끝에 붙어 바람 쪽으로 풀리다 가라앉는다.
// 하늘과 벼랑 앞에서 바람의 방향과 세기를 멀리서도 알린다. 걷는 이 가까이에서는 스러진다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D page_depth : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec3 blown = vec3(0.);
uniform vec3 pace = vec3(1.,0.,0.);
uniform float gale = 0.;
#include "res://art/shared/season/wind.gdshaderinc"
varying float tone;
varying flat vec2 own;
varying flat float run;

void vertex(){
    vec3 root=MODEL_MATRIX[3].xyz;
    vec4 dice=INSTANCE_CUSTOM;
    vec3 way=normalize(vec3(pace.x,0.,pace.z)+vec3(.0001,0.,0.));
    vec3 side=vec3(-way.z,0.,way.x);
    float gust=sw_gust(root.xz,TIME);
    float len=mix(10.,30.,dice.x*dice.x)*(.45+.65*gale)*(.80+.40*gust);
    float s=UV.x;
    float high=mix(1.4,4.2,dice.y)*(.22+1.15*s);
    vec3 at=root+way*(len*s-1.6)+side*(dice.z-.5)*(3.+7.*s);
    at.y+=.2+high*(UV.y-.22)+.13*len*s*(1.-s)-.10*len*s*s+.045*len*s*sin(6.*s+17.*dice.z-1.9*TIME);
    float far_=distance(root,CAMERA_POSITION_WORLD);
    tone=smoothstep(.34,1.,gale)*(.55+.45*dice.w)*(.60+.65*gust)*smoothstep(9.,24.,far_)*(1.-smoothstep(240.,420.,far_));
    own=vec2(17.*dice.x-dot(blown,way)*.021,7.*dice.y);
    run=len;
    VERTEX=at-root;
}
// 뒤에 선 것까지의 거리(m). 벼랑이나 땅에 닿는 자리에서 칼로 자른 선이 생기지 않게 풀어 준다
float behind(vec2 at_,float own_,mat4 lens_){
    return lens_[3][2]/(textureLod(page_depth,at_,0.).r*2.-1.+lens_[2][2])-own_;
}
void fragment(){
    float body=sin(3.1416*UV.y);
    vec2 q=vec2(UV.x*run*.021,UV.y*.085)+own;
    float hair=clamp((textureLod(paper,q*vec2(1.,1.6),2.).r-.57)*5.,-1.,1.);
    float puff=clamp((textureLod(paper,q*vec2(.37,.8)+.43,4.).r-.57)*6.,-1.,1.);
    float ends=smoothstep(0.,.06,UV.x)*pow(1.-UV.x,1.35);
    float a=tone*ends*body*smoothstep(-.55,.75,.55*hair+.65*puff);
    ALBEDO=mix(vec3(.760,.825,.888),vec3(.990,.993,.996),smoothstep(-.6,.4,hair+UV.y-.4));
    ALPHA=.78*a*smoothstep(0.,3.,behind(SCREEN_UV,-VERTEX.z,PROJECTION_MATRIX));
    if(ALPHA<.01)discard;
}
