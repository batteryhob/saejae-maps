// 빗줄기. 세상에 붙박인 비를 카메라 둘레의 상자에서만 되풀이해 그린다. 걸으면 비 사이를 지나가고 시점을 돌려도
// 줄기가 따라 돌지 않는다. 밝은 줄기는 바위와 숲 앞에서, 엷은 먹 줄기는 하늘과 폭포 앞에서 읽힌다.
// 깊이는 읽기만 하므로 벽과 나무 뒤의 비는 가려진다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 box = vec3(30.,24.,30.);
uniform vec3 fallen = vec3(0.);       // 지금까지 떨어진 거리, m. 빠르기가 바뀌어도 줄기가 튀지 않게 monsoon.gd가 쌓는다
uniform vec3 pace = vec3(1.,-7.,0.);  // 지금의 빠르기, m/s
uniform float exposure = .05;         // 줄기 하나가 담는 시간, s
uniform float strength = .4;
uniform float pixels = 1.1;           // 720줄 화면에서 가장 가는 폭
uniform float lead = 10.;             // 상자를 시선 앞으로 미는 거리, m
uniform vec2 span = vec2(1.1,17.);    // 그리는 거리의 처음과 끝, m
uniform vec3 traveller = vec3(0.,-999.,0.);
uniform vec3 cave = vec3(0.,-999.,0.); // 비가 들지 않는 굴의 가운데와 반 크기
uniform vec3 cave_half = vec3(0.);
varying float tone;
varying flat float ink;
#include "res://art/shared/season/monsoon/air.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"

void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 heart=eye-INV_VIEW_MATRIX[2].xyz*lead;
    float own=.86+.28*INSTANCE_CUSTOM.x;
    vec3 root=heart+mod(seed*box+fallen*own-heart+.5*box,box)-.5*box;
    vec3 way=normalize(pace);
    vec3 look=root-eye;
    float far_=length(look);
    vec3 side=normalize(cross(way,look)+vec3(.00001,0.,0.));
    float px=2.*far_/(abs(PROJECTION_MATRIX[1][1])*720.);
    float len=length(pace)*own*exposure*(.62+.76*INSTANCE_CUSTOM.y);
    VERTEX=root+way*len*(UV.y-.5)+side*(UV.x-.5)*max(.0048,pixels*px*(.75+.5*INSTANCE_CUSTOM.y))-seed;
    tone=strength*(.45+.55*INSTANCE_CUSTOM.z);
    tone*=smoothstep(span.x,2.2*span.x,far_)*(1.-smoothstep(.66*span.y,span.y,far_));
    // 올려보면 먼 비의 상자 윗면이 화면에 든다. 면을 넘은 줄기는 맞은편에서 다시 떨어지므로 닿기 전에 스러진다.
    tone*=1.-smoothstep(.40*box.y,.5*box.y,abs(root.y-heart.y));
    // 눈과 사람 사이는 비워 윤곽을 지킨다.
    vec3 arm=traveller+vec3(0.,.95,0.)-eye;
    float t=clamp(dot(look,arm)/max(dot(arm,arm),.001),0.,1.);
    tone*=mix(.16,1.,smoothstep(.35,1.05,length((look-arm*t)*vec3(1.,.55,1.))));
    // 굵은 비는 고르지 않다. 바람에 몰린 장막이 골을 훑고 지나간다.
    // 숲과 풀을 누르는 그 바람머리에서 빗발이 짙어진다. 바람이 쉬는 동안에도 폭우는 폭우다.
    float sheet=.62*smoothstep(.28,.70,mon_noise(.075*(root.xz-fallen.xz*1.6)))+.38*sw_gust(root.xz,TIME);
    tone*=mix(1.,mix(.50,1.34,sheet),smoothstep(.35,.90,weather.y));
    vec3 in_=abs(root-cave)-cave_half-vec3(0.,.5*len,0.);
    tone*=step(0.,max(in_.x,max(in_.y,in_.z)));
    ink=step(.66,fract(7.31*INSTANCE_CUSTOM.x+3.17*INSTANCE_CUSTOM.z));
}
void fragment(){
    // 붓을 대며 가늘고 떼기 직전에 가장 굵다.
    float belly=smoothstep(0.,.62,UV.y)*(1.-smoothstep(.80,1.,UV.y));
    // 어두워진 산에서 줄기만 희게 뜨지 않게 하늘빛을 더 섞는다.
    ALBEDO=mix(mix(mon_low(),vec3(.940,.966,.976),.52),vec3(.215,.290,.360),ink);
    ALPHA=min(.95,tone*belly*mix(1.,.66,ink));
}
