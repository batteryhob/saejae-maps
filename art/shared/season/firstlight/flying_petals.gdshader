// 2스테이지(D–F)의 낙화. 벚나무에서 떨어진 꽃잎이 골바람을 타고 걷는 이의 곁을 지나간다.
// 자리는 땅에 묶여 있다. 시점을 돌리거나 걸어도 화면에 붙어 따라오지 않는다. 카메라를 둘러싼 상자를 벗어난 꽃잎만
// 건너편에서 다시 들어오며, 상자의 가장자리에서는 이미 오므라들어 있다.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/sansu.gdshaderinc"

uniform vec3 room = vec3(44.,15.,44.);                     // 상자(m). blossom.gd의 ROOM
uniform sampler2D bloom : filter_linear,repeat_disable;    // 그 자리에 날리는 꽃잎의 몫. 벚나무 둘레에서 짙다
uniform vec4 bloom_bounds;
uniform float wind = 1.;

varying vec3 pigment;
varying vec3 facing;
varying vec3 direct;

const vec2 WIND = vec2(.904,.427); // 풀이 눕는 쪽과 같다

void vertex(){
    vec4 own=INSTANCE_CUSTOM; // 꽃잎마다의 제 값
    float t=wind*TIME;
    // 바람은 온 골짜기에 함께 불었다 잦아든다. 꽃잎마다 실리는 정도만 다르다.
    float blow=1.05*t+1.5*sin(.37*t)+.55*sin(.91*t+1.3);
    // 가벼운 잎은 추처럼 흔들리며 내린다. 끝에서 들리고 가운데서 내려앉는다. 더러는 제자리에서 뒤집힌다.
    float swing=(1.5+1.3*own.z)*t+TAU*own.w;
    vec2 side=vec2(cos(TAU*own.y),sin(TAU*own.y));
    vec3 at=MODEL_MATRIX[3].xyz;
    at.xz+=WIND*blow*mix(.72,1.28,own.x)+side*(.30+.34*own.x)*sin(swing);
    at.y-=mix(.52,1.02,own.z)*t+.10*cos(2.*swing);

    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 off=mod(at-eye+.5*room,room)-.5*room;
    at=eye+off;
    float d=length(off);
    vec3 rim=1.-smoothstep(vec3(.40),vec3(.495),abs(off)/room);
    float some=fract(own.x*7.31+own.w*3.17);
    float share=textureLod(bloom,(at.xz-bloom_bounds.xy)/bloom_bounds.zw,0.).r;
    // 바람결마다 뭉쳤다 성겨진다. 그 결도 바람을 타고 흘러간다.
    vec2 air=at.xz-WIND*blow;
    share*=.66+.34*sin(dot(air,vec2(.17,.23))+1.7*sin(dot(air,vec2(-.11,.19))));
    float show=rim.x*rim.y*rim.z*smoothstep(1.,2.6,d)*smoothstep(0.,.08,share-some);
    // 멀어도 티끌로 부서지지 않게 화면 높이의 0.8% 길이는 지킨다. 원화의 꽃잎이 1% 안팎이다.
    float size=length(MODEL_MATRIX[0].xyz);
    show*=max(1.,.0080*d/(PROJECTION_MATRIX[1][1]*size));

    vec3 leaf=VERTEX-MODEL_MATRIX[3].xyz;
    float tip=clamp(.5+.5*dot(leaf,MODEL_MATRIX[0].xyz)/(size*size),0.,1.);
    float tilt=-.95*sin(swing)+step(.62,own.w)*(2.2+2.*own.x)*t;
    float c=cos(tilt);
    float s=sin(tilt);
    float along=dot(leaf.xz,side);
    vec3 turned=vec3(leaf.xz-side*along,c*leaf.y+s*along).xzy;
    turned.xz+=side*(c*along-s*leaf.y);
    VERTEX=at+turned*show;
    facing=vec3(-s*side.x,c,-s*side.y);
    // 끝은 희고 꽃받침 쪽에 붉은 기가 남는다. 떨어진 꽃잎(petals.gdshader)과 같은 물감이다.
    pigment=mix(vec3(.985,.545,.685),vec3(1.,.930,.930),clamp(own.y*.72+.34*tip-.16,0.,1.));
}

void fragment(){
    // 얇은 잎이라 볕이 비쳐 든다. 앞뒤를 가리지 않는다.
    vec3 lit=pigment*(.87+.13*abs(dot(normalize(facing),SS_SUN)));
    vec3 shade=pigment*vec3(.800,.665,.860)+vec3(.012,.012,.030);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}

void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.21,.75,ATTENUATION);
}
