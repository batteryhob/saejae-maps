// 땅을 기는 눈가루. 바람을 따라 길게 누운 낮은 띠가 땅의 굴곡을 타고 가다 턱에서는 떨어지지 않고 잠깐 뜬다.
// 정강이 아래에서만 흐르고 걷는 이의 발 둘레는 비운다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D page_depth : hint_depth_texture,filter_nearest,repeat_disable;
uniform sampler2D field : filter_nearest,repeat_disable; // 지면 높이, m
uniform vec3 field_map;                                  // 원점 x, z 그리고 1 m당 칸 수
uniform float reach = 54.;
uniform vec3 blown = vec3(0.);
uniform vec3 pace = vec3(1.,0.,0.);
uniform float gale = 0.;
uniform vec3 traveller = vec3(0.,-999.,0.);
#include "res://art/shared/season/wind.gdshaderinc"
varying float tone;
varying flat vec2 own;

// 보이는 땅의 삼각형 위 높이. 칸마다 두 끝의 높이차가 작은 대각선으로 가른다. src/geo/ground.gd의 height()와 같은 규칙이다.
float land(vec2 g_){
    ivec2 last_=textureSize(field,0)-1;
    vec2 at_=clamp((g_-field_map.xy)*field_map.z,vec2(0.),vec2(last_));
    ivec2 i_=min(ivec2(at_),last_-1);
    vec2 f_=at_-vec2(i_);
    float a_=texelFetch(field,i_,0).r;
    float b_=texelFetch(field,i_+ivec2(1,0),0).r;
    float c_=texelFetch(field,i_+ivec2(0,1),0).r;
    float d_=texelFetch(field,i_+ivec2(1,1),0).r;
    if(abs(a_-d_)<=abs(b_-c_))return f_.x>=f_.y?a_+(b_-a_)*f_.x+(d_-b_)*f_.y:a_+(d_-c_)*f_.x+(c_-a_)*f_.y;
    return f_.x+f_.y<=1.?a_+(b_-a_)*f_.x+(c_-a_)*f_.y:d_+(c_-d_)*(1.-f_.x)+(b_-d_)*(1.-f_.y);
}
void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec4 dice=INSTANCE_CUSTOM;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec2 heart=eye.xz-normalize(INV_VIEW_MATRIX[2].xz+vec2(.0001,0.))*.34*reach;
    float swift=.85+.5*dice.x;
    vec2 g=heart+mod(seed.xz*reach+blown.xz*swift-heart+.5*reach,reach)-.5*reach;
    vec2 way=normalize(pace.xz+vec2(.0001,0.));
    vec2 side=vec2(-way.y,way.x);
    float len=mix(3.4,10.5,dice.y);
    float high=mix(.22,.78,dice.z*dice.z);
    float s=UV.x;
    // 띠는 곧지 않고 뱀처럼 굽는다
    float bend=.22*len*(.5-abs(s-.5))*sin(5.*s+31.*seed.y+1.1*TIME);
    vec2 at=g+way*len*(s-.5)+side*(bend+(UV.y-.5)*high*1.3);
    float y=max(land(at),max(land(at-way*1.4)-.30,land(at-way*3.2)-1.05));
    vec3 root=vec3(at.x,y+.10+.26*gale+high*UV.y*.62,at.y);
    float far_=distance(root,eye);
    // 바람머리가 훑는 자리에서만 눈가루가 인다. 지나가면 가라앉는다.
    float gust=sw_gust(g,TIME);
    tone=smoothstep(.26,.96,gale*(.62+.62*gust))*(.55+.45*dice.w);
    tone*=smoothstep(1.6,4.5,far_)*(1.-smoothstep(.30*reach,.46*reach,distance(g,heart)));
    tone*=1.-smoothstep(.45,1.0,abs(land(at)-land(at-way*1.4))); // 벼랑은 타지 않는다
    tone*=mix(.10,1.,smoothstep(.7,2.1,distance(at,traveller.xz)));
    own=vec2(dice.x*7.3+dice.w,len);
    VERTEX=root-seed;
}
// 뒤에 선 것까지의 거리(m). 벼랑이나 땅에 닿는 자리에서 칼로 자른 선이 생기지 않게 풀어 준다
float behind(vec2 at_,float own_,mat4 lens_){
    return lens_[3][2]/(textureLod(page_depth,at_,0.).r*2.-1.+lens_[2][2])-own_;
}
void fragment(){
    float body=sin(3.1416*UV.y);
    float ends=smoothstep(0.,.22,UV.x)*(1.-smoothstep(.62,1.,UV.x));
    vec2 q=vec2(UV.x*own.y*.055+own.x,UV.y*.050+own.x*.37);
    float hair=clamp((textureLod(paper,q*vec2(1.,3.1),1.6).r-.57)*5.,-1.,1.);
    float a=tone*ends*body*smoothstep(-.35,.65,hair+.35*body);
    // 밑은 땅에 지는 그늘, 등은 볕 받은 눈가루다. 흰 눈밭에서는 그늘이, 바위와 길에서는 흰 등이 읽힌다
    ALBEDO=mix(vec3(.590,.690,.795),vec3(.992,.994,.996),smoothstep(-.30,.42,hair+1.1*UV.y-.50));
    ALPHA=.70*a*smoothstep(0.,.30,behind(SCREEN_UV,-VERTEX.z,PROJECTION_MATRIX));
    if(ALPHA<.012)discard;
}
