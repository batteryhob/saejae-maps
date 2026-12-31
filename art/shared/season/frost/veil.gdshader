// 벼랑 사이를 지나는 눈발의 장막. 넓고 묽은 붓 한 획이 바람 쪽으로 흘러 먼 데의 눈보라를 보인다.
// 가까이 오면 스러져 발밑과 인물, 가까운 벽을 가리지 않는다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D page_depth : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec3 box = vec3(120.,34.,120.);
uniform vec3 blown = vec3(0.);
uniform vec3 pace = vec3(1.,-1.,0.);
uniform float gale = 0.;
#include "res://art/shared/season/wind.gdshaderinc"
varying float tone;
varying flat vec2 own;
varying flat vec2 span;

void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec4 dice=INSTANCE_CUSTOM;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 heart=eye-INV_VIEW_MATRIX[2].xyz*38.;
    float swift=1.05+.45*dice.x;
    // 장막은 내려앉지 않고 거의 가로로 흐른다
    vec3 drift_=blown*vec3(swift,.22,swift);
    vec3 root=heart+mod(seed*box+drift_-heart+.5*box,box)-.5*box;
    vec3 way=normalize(vec3(pace.x,.18*pace.y,pace.z)+vec3(.0001,0.,0.));
    vec3 look=root-eye;
    float far_=length(look);
    vec3 up=normalize(vec3(0.,1.,0.)-way*way.y);
    span=vec2(mix(15.,34.,dice.y),mix(2.4,7.0,dice.z));
    float s=UV.x-.5;
    // 바람을 마주 보거나 등질 때는 옆으로 선 장막이 지나간다
    float broad=smoothstep(.25,.75,length(cross(way,look/far_)));
    vec3 along=normalize(mix(normalize(cross(look,vec3(0.,1.,0.))),way,broad));
    VERTEX=root+along*span.x*mix(.6,1.,broad)*s+up*span.y*(UV.y-.5+.16*sin(4.*s+9.*seed.x+.5*TIME))-seed;
    tone=smoothstep(.30,1.,gale)*(.55+.45*dice.w)*(.55+.75*sw_gust(root.xz,TIME));
    tone*=smoothstep(13.,30.,far_);
    // 상자의 한 면을 넘은 장막은 맞은편 면에서 다시 선다. 옆면이든 위아래 면이든 닿기 전에 스러져야 튀지 않는다
    tone*=(1.-smoothstep(.34*box.x,.5*box.x,length(root.xz-heart.xz)))*(1.-smoothstep(.34*box.y,.5*box.y,abs(root.y-heart.y)));
    own=vec2(dice.x*5.7+dice.w,dice.z*3.1);
}
// 뒤에 선 것까지의 거리(m). 벼랑이나 땅에 닿는 자리에서 칼로 자른 선이 생기지 않게 풀어 준다
float behind(vec2 at_,float own_,mat4 lens_){
    return lens_[3][2]/(textureLod(page_depth,at_,0.).r*2.-1.+lens_[2][2])-own_;
}
void fragment(){
    float body=sin(3.1416*UV.y);
    float ends=smoothstep(0.,.34,UV.x)*(1.-smoothstep(.50,1.,UV.x));
    vec2 q=vec2(UV.x*span.x*.011,UV.y*span.y*.034)+own;
    float hair=clamp((textureLod(paper,q,2.).r-.57)*4.6,-1.,1.);
    float broom=clamp((textureLod(paper,q*vec2(.45,1.7)+.31,3.).r-.57)*5.,-1.,1.);
    float a=tone*ends*body*body*smoothstep(-.55,.85,.6*hair+.6*broom);
    ALBEDO=mix(vec3(.745,.815,.880),vec3(.990,.993,.996),smoothstep(-.6,.5,broom));
    ALPHA=.50*a*smoothstep(0.,5.,behind(SCREEN_UV,-VERTEX.z,PROJECTION_MATRIX));
    if(ALPHA<.008)discard;
}
