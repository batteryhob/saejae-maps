// 눈송이 하나가 호분 한 점이다. 바람이 약하면 둥글고, 몰아치면 바람 쪽으로 길게 끌린 붓이 된다.
// 흰 눈밭과 밝은 구름 앞에서는 흰 점이 보이지 않는다. 잔 송이는 다섯에 둘을 청회색으로 찍고, 모양이 보이는 송이는
// 밑에 청회색 그늘을 둔다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform vec3 box = vec3(30.,17.,30.);
uniform vec3 blown = vec3(0.);                // 바람에 실려 온 거리, m
uniform vec3 pace = vec3(0.,-1.,0.);          // m/s
uniform float gale = 0.;
uniform float lead = 9.;                      // 상자를 시선 앞으로 미는 거리, m
uniform float grain = 0.;                     // 렌즈 앞을 스치는 굵은 송이는 1. 크고 묽다
uniform vec3 traveller = vec3(0.,-999.,0.);
uniform vec4 roofs[4];                        // 기도굴의 가운데와 반지름
#include "res://art/shared/season/wind.gdshaderinc"
varying float tone;
varying flat vec2 own;
varying flat vec2 under;                      // 붓 자국에서 땅 쪽
varying flat float body;                      // 모양이 보일 만큼 큰 몫

void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec4 dice=INSTANCE_CUSTOM;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 heart=eye-INV_VIEW_MATRIX[2].xyz*lead;
    // 송이마다 빠르기가 다르고 제 숨으로 맴돈다
    float swift=.78+.46*dice.x;
    float t=TIME*(1.1+1.6*dice.y)+40.*dice.x;
    float reel=mix(.16,.42,dice.z);
    vec3 sway=reel*vec3(sin(t),.30*sin(1.7*t+2.),cos(.83*t+1.));
    vec3 v=pace*swift+reel*vec3(cos(t),.51*cos(1.7*t+2.),-.83*sin(.83*t+1.))*(1.1+1.6*dice.y);
    vec3 root=heart+mod(seed*box+blown*swift+sway-heart+.5*box,box)-.5*box;
    // 눈발도 억새를 눕히는 바람머리에 실린다. 머리가 닿은 송이는 함께 앞으로 쓸리고 잠깐 들린다.
    vec3 cell=root-heart; // 상자 안의 제자리. 사라지고 다시 뜨는 때는 이것으로 잰다
    float gust=sw_gust(root.xz,TIME);
    root.xz+=SW_WAY*(.5+1.1*gale)*sw_carry(root.xz,TIME);
    root.y+=gale*(.9*gust-.45);
    v.xz+=SW_WAY*gale*4.*(gust-.35);
    vec3 look=root-eye;
    float far_=length(look);
    float px=2.*far_/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
    float calm=1.-clamp(gale,0.,1.);
    float size=mix(.028,.084,pow(dice.y,mix(2.,1.5,calm)))*mix(1.,1.45,calm)*(1.+grain); // 바람 없는 눈은 송이가 굵다
    // 단계가 오르면 떠 있는 송이가 늘어난다. 아직 뜨지 않은 송이는 점으로 접어 그리지 않는다
    tone=smoothstep(0.,.10,.23+.93*pow(gale,1.25)*(.74+.52*gust)-dice.z);
    float wide=max(size,1.55*px)*step(.001,tone);
    float len=max(wide,min(length(v)*.040,.56));
    vec3 way=normalize(v);
    vec3 side=normalize(cross(way,look)+vec3(.00001,0.,0.));
    VERTEX=root+way*len*(UV.x-.5)+side*wide*(UV.y-.5)-seed;
    under=-vec2(way.y,side.y);
    body=smoothstep(3.2,6.5,wide/px);
    wide=max(wide,.001);
    // 짙은 점은 잔 송이만 맡는다. 가까운 큰 송이가 짙으면 빗방울로 보인다
    own=vec2(dice.w*step(wide,4.2*px),len/wide);
    tone*=mix(.70,1.,min(1.,size/(1.55*px)));
    tone*=mix(1.,.55,grain)*smoothstep(mix(.9,.5,grain),mix(2.2,1.3,grain),far_);
    // 상자의 한 면을 넘은 송이는 맞은편 면에서 다시 뜬다. 옆면이든 위아래 면이든 닿기 전에 스러져야 튀지 않는다
    tone*=(1.-smoothstep(.36*box.x,.5*box.x,length(cell.xz)))*(1.-smoothstep(.36*box.y,.5*box.y,abs(cell.y)));
    // 눈과 인물 사이는 비워 윤곽을 지킨다
    vec3 arm=traveller+vec3(0.,.95,0.)-eye;
    float along=clamp(dot(look,arm)/max(dot(arm,arm),.001),0.,1.);
    tone*=mix(.12,1.,smoothstep(.30,1.10,length((look-arm*along)*vec3(1.,.6,1.))));
    for(int i=0;i<4;i++){
        if(roofs[i].w>0.)tone*=smoothstep(roofs[i].w-.8,roofs[i].w+.4,distance(root,roofs[i].xyz));
    }
}
void fragment(){
    vec2 q=UV*2.-1.;
    // 머리는 눌리고 꼬리는 붓이 들린다. 둥근 송이는 가장자리만 조금 이지러진다
    float drawn=smoothstep(1.3,4.,own.y);
    float r=length(vec2(q.x,q.y*mix(1.,1.35-.45*q.x,drawn)));
    r+=.20*(textureLod(paper,q*.013+own.x*vec2(.71,.37),1.).r-.57)*3.;
    float a=1.-smoothstep(mix(.60,.05,grain),1.,r);
    // 흰 점은 어두운 벼랑과 나무 앞에서, 청회색 점은 눈밭과 구름 앞에서 읽힌다
    float shade=max(step(.60,own.x)*.84,.80*body*smoothstep(-.15,.85,dot(q,under)));
    ALBEDO=mix(vec3(.990,.993,.996),vec3(.570,.675,.790),shade);
    ALPHA=tone*a*mix(.94,.78,drawn);
    if(ALPHA<.02)discard;
}
