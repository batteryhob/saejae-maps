// 2스테이지(D–F)의 낙화. 벚나무에서 떨어진 꽃잎이 골바람을 타고 걷는 이의 곁을 지나간다.
// 자리는 땅에 묶여 있다. 시점을 돌리거나 걸어도 화면에 붙어 따라오지 않는다. 카메라를 둘러싼 상자를 벗어난 꽃잎만
// 건너편에서 다시 들어오며, 상자의 가장자리에서는 이미 오므라들어 있다.
// 상자는 둘이다. 넓은 상자의 꽃잎은 골짜기를 채우는 점이고, 좁은 상자의 꽃잎은 모양과 뒤집힘이 보이는 거리를 지난다.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/sansu.gdshaderinc"

uniform vec3 room = vec3(44.,15.,44.);                     // 넓은 상자(m). blossom.gd의 ROOM
uniform vec3 beside = vec3(20.,9.,20.);                    // 좁은 상자(m). blossom.gd의 BESIDE
uniform int near_count = 0;                                // 앞에서부터 이만큼은 좁은 상자에 든다
uniform sampler2D bloom : filter_linear,repeat_disable;    // 그 자리에 날리는 꽃잎의 몫. 벚나무 둘레에서 짙다
uniform vec4 bloom_bounds;
uniform vec4 roofs[4];                                     // 기도굴의 가운데와 반지름
uniform float wind = 1.;

varying vec3 pigment;
varying vec3 facing;
varying vec3 direct;
varying float edge;

const vec2 WIND = vec2(.904,.427); // 풀이 눕는 쪽과 같다

void vertex(){
    vec4 own=INSTANCE_CUSTOM; // 꽃잎마다의 제 값
    vec3 box=INSTANCE_ID<near_count?beside:room;
    float t=wind*TIME;
    // 바람은 온 골짜기에 함께 불었다 잦아든다. 잦아들어도 멎지는 않는다(0.7~3.3 m/s). 꽃잎마다 실리는 정도만 다르다.
    float blow=2.*t+1.9*sin(.37*t)+.7*sin(.91*t+1.3);
    // 가벼운 잎은 추처럼 흔들리며 내린다. 끝에서 들리고 가운데서 내려앉는다. 절반 남짓은 바람에 구르듯 뒤집힌다.
    float swing=(1.7+1.5*own.z)*t+TAU*own.w;
    vec2 side=vec2(cos(TAU*own.y),sin(TAU*own.y));
    vec3 at=MODEL_MATRIX[3].xyz;
    at.xz+=WIND*blow*mix(.72,1.28,own.x)+side*(.30+.34*own.x)*sin(swing);
    at.y-=mix(.42,.86,own.z)*t+.10*cos(2.*swing);

    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 off=mod(at-eye+.5*box,box)-.5*box;
    at=eye+off;
    vec3 rim=1.-smoothstep(vec3(.40),vec3(.495),abs(off)/box);
    // 바람은 골을 따라 굽이친다. 곁에 있는 꽃잎은 함께 들렸다 내려앉아 바람의 결이 보인다.
    float crest=.62*dot(at.xz,WIND)+.17*dot(at.xz,vec2(-WIND.y,WIND.x))+.5*t;
    at.y+=.34*sin(crest)+.12*sin(2.3*crest+TAU*own.y);
    at.xz+=vec2(-WIND.y,WIND.x)*.26*sin(.71*crest+1.1);
    float d=distance(at,eye);
    float some=fract(own.x*7.31+own.w*3.17);
    float share=textureLod(bloom,(at.xz-bloom_bounds.xy)/bloom_bounds.zw,0.).r;
    // 바람결마다 뭉쳤다 성겨진다. 그 결도 바람을 타고 흘러간다.
    vec2 air=at.xz-WIND*blow;
    share*=.72+.28*sin(dot(air,vec2(.17,.23))+1.7*sin(dot(air,vec2(-.11,.19))));
    float show=rim.x*rim.y*rim.z*smoothstep(1.2,2.8,d)*smoothstep(0.,.08,share-some);
    for(int i=0;i<4;i++){
        if(roofs[i].w>0.)show*=smoothstep(roofs[i].w-.8,roofs[i].w+.4,distance(at,roofs[i].xyz));
    }
    // 멀어도 티끌로 부서지지 않게 화면 높이의 0.9% 길이는 지킨다. 원화의 꽃잎이 1% 안팎이다.
    float size=length(MODEL_MATRIX[0].xyz);
    show*=max(1.,.0090*d/(PROJECTION_MATRIX[1][1]*size));

    vec3 leaf=VERTEX-MODEL_MATRIX[3].xyz;
    vec2 spot=vec2(dot(leaf,MODEL_MATRIX[0].xyz),dot(leaf,MODEL_MATRIX[2].xyz))/(size*size); // 꽃받침에서 끝으로, 옆으로
    float tip=clamp(.5+.5*spot.x,0.,1.);
    // 끝의 홈이 깊으면 비스듬히 볼 때 하트로 보인다. 얕은 홈만 남긴다.
    leaf+=MODEL_MATRIX[0].xyz*(.11+.06*own.x)*step(.6,spot.x)*step(abs(spot.y),.1);
    // 저마다 다르게 기울어 있다. 모두 누워 있으면 옆에서 볼 때 실금이 된다.
    float tilt=2.6*(fract(own.w*5.17+own.y*3.1)-.5)-.95*sin(swing)+step(.45,own.w)*(2.4+2.8*own.x)*t;
    float c=cos(tilt);
    float s=sin(tilt);
    float along=dot(leaf.xz,side);
    vec3 turned=vec3(leaf.xz-side*along,c*leaf.y+s*along).xzy;
    turned.xz+=side*(c*along-s*leaf.y);
    VERTEX=at+turned*show;
    facing=vec3(-s*side.x,c,-s*side.y);
    edge=step(.05*size,length(leaf));
    // 끝은 희고 꽃받침 쪽에 붉은 기가 남는다. 떨어진 꽃잎(petals.gdshader)과 같은 물감이다. 밝은 벼랑 앞에서도
    // 꽃잎으로 읽히게 붉은 쪽을 조금 더 쓴다.
    pigment=mix(vec3(.985,.545,.685),vec3(1.,.930,.930),clamp(own.y*.62+.44*tip-.24,0.,1.));
}

void fragment(){
    // 가까운 꽃잎만 테두리에 물감이 고인다. 작은 꽃잎에는 선이 설 자리가 없다.
    float thin=fwidth(edge);
    float pool=smoothstep(1.-1.9*thin,1.-.4*thin,edge)*(1.-smoothstep(.15,.32,thin));
    vec3 own=pigment*mix(vec3(1.),vec3(.88,.62,.72),pool);
    // 얇은 잎이라 볕이 비쳐 든다. 앞뒤를 가리지 않는다.
    vec3 lit=own*(.87+.13*abs(dot(normalize(facing),SS_SUN)));
    vec3 shade=own*vec3(.800,.665,.860)+vec3(.012,.012,.030);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}

void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.21,.75,ATTENUATION);
}
