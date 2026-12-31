// 2스테이지(D–F)의 봄볕. 물감과 붓질은 한낮 그대로 두고 볕이 드는 자리만 가른다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 빈 줄을 하나 두고 swap.gdshaderinc를 부른다(turn.gd).
//
// 지키는 것
//   봄은 밝다. 화면의 큰 덩어리는 볕이고, 그늘은 그 볕을 받치는 몫만 든다. 그늘도 검게 닫지 않고 제 색을 남긴다.
//   그늘은 세 가지다. 산이 드리운 그늘, 구름이 끌고 가는 넓은 그늘, 해를 등진 면. 화면에 어둠 한 장을 씌우지 않는다.
//   역광은 해를 마주 볼 때 얇은 것의 가장자리에만 든다. 길과 풀은 어디서나 색으로 갈린다.
#ifndef SS_BLOOM
#define SS_BLOOM
#include "res://art/shared/season/sansu.gdshaderinc"

uniform vec3 bl_key = vec3(-.386,.734,.559); // 해가 있는 쪽. spring.gd의 SUNS
uniform vec2 bl_reach = vec2(26.,42.);       // 그림자 지도가 끝나는 거리(m). 그 밖의 산 그늘은 vale의 A가 잇는다
uniform vec2 bl_drift = vec2(0.);            // 구름 그늘이 지금까지 흘러간 거리(m). 바람이 가는 쪽이다
#define BL_CLOUD .76                         // 구름 그늘에 남는 볕. 산 그늘보다 옅어 길과 풀의 색이 그대로 읽힌다

// 구름 사이로 드는 볕의 꼴. 해의 길을 따라 땅에 비춘 자리에서 재므로 벼랑과 들의 그늘이 한 덩어리로 이어진다.
// spring.gd의 veiled()와 같은 식이다. 그늘 한 덩어리는 40~90 m이고 가장자리는 20 m에 걸쳐 풀린다. 봄볕이 먼저라 땅의 열에 하나만 덮는다.
float bl_clouds(vec3 at_){
    vec2 q_=at_.xz-bl_key.xz*(at_.y/bl_key.y)-bl_drift;
    vec2 w_=vec2(dot(q_,vec2(.80,.60)),dot(q_,vec2(-.60,.80)));
    return sin(.0247*w_.x+1.3*sin(.0171*w_.y+.9))+.72*sin(.0313*w_.y-1.1*sin(.0203*w_.x)+2.1)+.38*sin(.067*w_.x+.049*w_.y);
}
// 볕의 물감. 미색 바위와 흙만 따뜻하게 데운다. 풀은 노랑으로, 꽃은 살구빛으로 넘기지 않는다.
// leaf_는 풀빛, stone_은 바위와 흙의 몫이다. 꽃과 잎뭉치에서는 stone_이 0이다.
vec3 bl_lit(vec3 c_,float leaf_,float stone_){
    vec3 warm_=c_*vec3(1.085,1.012,.958)+vec3(.048,.026,.014);
    vec3 green_=c_*vec3(1.,.995,.950)+vec3(.018,.012,.0);
    vec3 bloom_=c_*1.012+vec3(.012,.008,.010);
    return min(mix(mix(bloom_,warm_,stone_),green_,leaf_),vec3(1.,.990,.965));
}
// 그늘의 물감. 바위는 쪽빛으로, 풀은 짙은 풀빛으로 한 겹 더 가라앉아 볕과 덩어리로 갈린다. 꽃은 제 분홍을 지킨다.
// 흙길과 줄기는 푸르게 죽지 않는다. 볕 든 색(own_)의 갈색을 남겨 그늘진 숲에서도 길이 먼저 읽힌다.
vec3 bl_shade(vec3 c_,vec3 own_,float leaf_,float stone_){
    vec3 cool_=c_*mix(mix(vec3(.950,.930,.960),vec3(.880),stone_),vec3(.930,.930,.850),leaf_);
    float clay_=smoothstep(.13,.28,own_.r-own_.b)*(1.-leaf_)*stone_;
    return mix(cool_,own_*vec3(.655,.590,.575)+vec3(.018,.018,.034),.70*clay_);
}
// 산 그늘. vale의 A는 그 자리에 볕이 비로소 닿는 높이(m)다. 멀수록 가장자리를 넓게 풀고, 재어 둔 땅 밖의 산은 제 면으로만 가른다.
float bl_lee(vec3 at_,float metres_){
    vec2 v_=(at_.xz-vale_bounds.xy)/vale_bounds.zw;
    vec2 rim_=min(v_,1.-v_);
    float soft_=3.+.055*metres_;
    float open_=smoothstep(-soft_,soft_,at_.y-textureLod(vale,v_,0.).a);
    return mix(1.,open_,smoothstep(.0,.05,min(rim_.x,rim_.y)));
}
// lit_는 볕 든 색, dark_는 그늘 색이다. dark_는 부른 자리의 변수에 남아 EMISSION이 된다. 태양은 화면 값으로 바뀐 뒤에
// 더해지므로 돌려주는 값은 그 역이다. face_: 그 면이 해를 보는 정도 -1..1, thin_: 볕이 비쳐 드는 얇은 가장자리 0..1, stone_: 바위와 흙이면 1.
vec3 bl_ray(vec3 lit_,inout vec3 dark_,float face_,float thin_,float stone_,vec3 at_,vec3 lens_){
    vec3 way_=at_-lens_;
    float metres_=max(length(way_),.01);
    float open_=mix(1.,bl_lee(at_,metres_),smoothstep(bl_reach.x,bl_reach.y,metres_));
    // 그늘의 가장자리는 붓이 지나간 자리처럼 고르지 않다. 결은 땅에 붙어 있고 그늘만 지나간다.
    float torn_=clamp((textureLod(paper,at_.xz*.0113+at_.y*vec2(.007,.011),3.).r-.57)*6.,-1.,1.);
    float clear_=smoothstep(-1.42,-.80,bl_clouds(at_)+.26*torn_);
    open_*=mix(BL_CLOUD,1.,clear_);

    float leaf_=smoothstep(-.02,.12,lit_.g-max(lit_.r,lit_.b));
    vec3 cool_=bl_shade(dark_,lit_,leaf_,stone_);
    vec3 warm_=max(bl_lit(lit_,leaf_,stone_),cool_);
    float sun_=smoothstep(-.16,.30,face_);
    // 해를 마주 본 쪽. 등진 덩어리는 그늘에 앉고 그 둘레의 잎과 풀끝에만 볕이 비쳐 든다.
    float against_=smoothstep(.30,.95,dot(normalize(way_.xz+vec2(.0001)),normalize(bl_key.xz)));
    float through_=thin_*against_*(1.-smoothstep(34.,90.,metres_));
    vec3 glow_=mix(warm_*1.03+vec3(.045,.034,.038),warm_*vec3(1.10,1.08,.84)+vec3(.085,.080,.012),leaf_);
    warm_=mix(warm_,min(glow_,vec3(1.,.990,.960)),.75*through_);
    sun_=max(sun_,.80*through_);

    vec4 air_=ss_veil(at_,metres_);
    dark_=mix(cool_,air_.rgb,air_.a);
    vec3 d_=clamp(mix(mix(cool_,warm_,sun_*open_),air_.rgb,air_.a)-dark_,vec3(0.),vec3(1.));
    return d_*(d_*(d_*.3053+.6822)+.0125)/.195;
}
#endif
