// 해질녘의 빛. 게임의 붓질과 물감은 그대로 두고 햇빛, 그늘, 공기만 바꾼다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓는다. 게임 셰이더의 사본은 그 다음 줄에서
// dusk_swap.gdshaderinc도 불러 ss_veil과 ss_direct를 아래 식으로 돌린다. 한낮의 볕 색과 그늘 색이 다 나온
// 다음 한 식으로 물들이므로, 풀과 땅처럼 한낮에 이어지던 색은 해질녘에도 이어진다.
//
// 태양은 그늘 위에 더해지기만 한다. 그래서 그늘의 파랑은 볕 든 색의 파랑을 넘지 않게 잡았다.
#ifndef SS_DUSK
#define SS_DUSK
#include "res://art/shared/season/sansu.gdshaderinc"

// 방위는 게임 그림의 해와 같은 214.6도, 고도만 47도에서 17도로 낮췄다. study.gd의 SUN과 같은 값이다.
const vec3 DUSK_SUN = vec3(-.5434,.2924,.7869);
const vec3 DUSK_LUM = vec3(.30,.55,.15);

// 1이면 해를 마주 본다. 공기와 얇은 잎이 그쪽에서 금빛으로 뜬다.
float dusk_toward(vec3 way_){
    return pow(clamp(dot(normalize(way_.xz+vec2(.0001)),vec2(-.5682,.8229)),0.,1.),8.);
}
// 볕. 마른 풀과 바위에는 금빛을 얹고 녹색은 황록으로 남긴다. 땅과 풀잎이 같은 식을 쓴다.
// 낮은 해는 누운 땅을 스칠 뿐이므로 조금 낮춰 둔다. 가장 밝은 금빛은 억새와 잎 가장자리의 몫이다.
vec3 dusk_gild(vec3 c_,float toward_){
    float leaf_=smoothstep(-.02,.14,c_.g-c_.r);
    // 원화의 초지는 노을에도 중간 녹색이다. 금빛은 마른 풀 쪽에만 남기고 잎 쪽은 노랑으로 넘기지 않는다.
    vec3 g_=c_*mix(vec3(1.00,.845,.64),vec3(.890,.865,.74),leaf_)+mix(vec3(.080,.033,.030),vec3(.026,.016,.020),leaf_);
    return min(g_*(1.+.07*toward_),vec3(1.,.955,.870));
}
// 그늘. 밝은 땅과 바위에는 보랏빛 먹이 앉고 짙은 잎은 제 초록을 지킨다. keep_는 수관에서만 1이다.
vec3 dusk_cool(vec3 c_,float keep_){
    float l_=dot(c_,DUSK_LUM);
    float pale_=smoothstep(.20,.42,l_)*(1.-.75*keep_);
    vec3 own_=c_*mix(vec3(1.08,.82,.82),vec3(1.12,.60,.90),pale_);
    // 솔잎의 밑색은 쪽빛이다. 그대로 식히면 남색으로 죽으므로 파랑을 던다.
    own_.b*=1.-.28*keep_*smoothstep(-.02,.09,c_.b-c_.g);
    return mix(own_,l_*vec3(.95,.70,1.03)+vec3(.020,.010,.035),mix(.16,.46,pale_));
}
// 암벽의 네 단계. tone_은 게임의 준법이 정한 밝기다.
vec3 dusk_cliff(float tone_,vec3 a_,vec3 b_,vec3 c_,vec3 d_){
    vec3 m_=mix(a_,b_,smoothstep(.10,.38,tone_));
    m_=mix(m_,c_,smoothstep(.36,.64,tone_));
    return mix(m_,d_,smoothstep(.66,.94,tone_));
}
// 하늘 가까운 산. 해 쪽에 선 먼 산은 0에서 1로 노을을 머금고, 해에서 멀어질수록 자줏빛에 남는다.
float dusk_glow(vec3 at_,float metres_,vec3 lens_){
    float near_=dot(normalize(at_.xz-lens_.xz+vec2(.0001)),vec2(-.5682,.8229));
    return smoothstep(.62,.97,near_)*smoothstep(40.,105.,metres_);
}
// 그림자 지도는 44 m까지다. 그 밖에서는 골의 발치부터 그늘이 차오르고 볕은 산의 어깨 위에만 남는다.
float dusk_open(vec3 at_,float metres_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float up_=(at_.y-g_.r)/max(g_.g,24.);
    return 1.-smoothstep(40.,110.,metres_)*smoothstep(18.,46.,g_.g)*(1.-smoothstep(.14,.52,up_));
}
// 해를 마주 보고 먼 절벽을 볼 때, 앞면과 턱은 산이 해를 가린다. 그림자 지도가 닿지 않는 거리라 그대로
// 두면 비스듬한 모서리만 볕을 받아 실선으로 뜬다. look_은 면이 눈을 보는 정도다.
float dusk_behind(vec3 at_,float metres_,vec3 lens_,float look_){
    float against_=smoothstep(.55,.90,dot(normalize(at_.xz-lens_.xz+vec2(.0001)),vec2(-.5682,.8229)));
    return 1.-against_*smoothstep(36.,50.,metres_)*(1.-smoothstep(.16,.46,look_));
}
// ss_veil과 같은 두께의 공기와 물안개. 먼 산은 자줏빛으로 연해지고 해 쪽 골에는 살구빛이 고인다.
vec4 dusk_veil(vec3 at_,float metres_,vec3 lens_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float stir_=clamp((textureLod(paper,at_.xz*.0027+vec2(.31,.17),5.).r-.57)*8.,-1.,1.);
    float h_=at_.y-g_.r+7.*stir_;
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.62*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.05*waist_,waist_,h_))*smoothstep(8.,28.,g_.g);
    float air_=.74*(1.-exp(-max(metres_-26.,0.)/290.));
    air_*=1.-.16*smoothstep(24.,90.,h_);
    float toward_=dusk_toward(at_-lens_);
    vec3 far_=mix(vec3(.520,.405,.610),vec3(.735,.570,.695),smoothstep(120.,620.,metres_));
    far_=mix(far_,vec3(.985,.715,.530),.70*toward_);
    vec3 mist_=mix(vec3(.700,.580,.735),vec3(1.,.800,.600),toward_);
    float a_=1.-(1.-air_)*(1.-low_);
    return vec4((far_*air_*(1.-low_)+mist_*low_)/max(a_,.0001),a_);
}
// 그늘 base_ 위에 얹어 want_로 보이게 하는 볕. 태양은 화면 값으로 바뀐 뒤에 더해지므로 그 역이다.
vec3 dusk_add(vec3 want_,vec3 base_){
    vec3 d_=clamp(want_-base_,vec3(0.),vec3(1.));
    return d_*(d_*(d_*.3053+.6822)+.0125)/.195;
}
// 역광. 해를 등진 덩어리도 가장자리 한 겹은 금빛으로 뜬다.
// face_: 그 면이 해를 보는 정도 -1..1. edge_: 눈에서 본 가장자리 0..1.
float dusk_rim(float face_,float edge_,float toward_,float metres_){
    return edge_*smoothstep(-.60,.10,face_)*(.30+.50*toward_)*(1.-smoothstep(46.,96.,metres_));
}

// 그늘진 수관도 해 쪽 층의 윗가장자리는 넘어온 볕을 조금 머금는다.
vec3 dusk_shadow(vec3 dark_,float keep_,float face_,float edge_,float toward_,float metres_){
    float caught_=edge_*smoothstep(-.25,.25,face_)*(.30+.50*toward_)*(1.-smoothstep(46.,96.,metres_));
    return mix(dusk_cool(dark_,keep_),vec3(.740,.730,.280),.32*keep_*caught_);
}
vec3 dusk_base(vec3 dark_,float keep_,float face_,float edge_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return mix(dusk_shadow(dark_,keep_,face_,edge_,dusk_toward(at_-lens_),metres_),air_.rgb,air_.a);
}
vec3 dusk_ray(vec3 lit_,vec3 dark_,float keep_,float face_,float edge_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    float toward_=dusk_toward(at_-lens_);
    vec3 cool_=dusk_shadow(dark_,keep_,face_,edge_,toward_,metres_);
    vec3 warm_=mix(cool_,dusk_gild(lit_,toward_),smoothstep(-.12,.36,face_));
    warm_=mix(warm_,max(warm_,vec3(1.,.820,.500)),dusk_rim(face_,edge_,toward_,metres_));
    warm_=mix(cool_,warm_,dusk_open(at_,metres_));
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return dusk_add(mix(warm_,air_.rgb,air_.a),mix(cool_,air_.rgb,air_.a));
}
#endif
