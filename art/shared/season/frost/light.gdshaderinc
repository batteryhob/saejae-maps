// 5스테이지(M–O)의 한겨울. 해의 자리, 붓질, 먹선은 한낮 그대로 두고 눈에 되비친 흰 빛과 얼음만 더한다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 그 다음 줄에서 swap.gdshaderinc를 부른다(turn.gd).
#ifndef SS_STILL
#define SS_STILL
#include "res://art/shared/season/sansu.gdshaderinc"

const vec3 STILL_LUM = vec3(.30,.55,.15);
// 한겨울의 볕. SS_GLOW보다 희어 눈은 순백, 바위는 회갈색으로 선다.
const vec3 STILL_GLOW = vec3(1.230,1.200,1.120);
// 눈밭에 둘러싸인 볕은 희고 차다. 누른 기와 초록 기를 재질마다 정한 만큼 던다. 이미 푸른 먼 산은 그대로다.
vec3 still_pale(vec3 c_,float take_){
    float dyed_=smoothstep(.02,.24,max(c_.r,c_.g)-c_.b);
    return mix(c_,dot(c_,STILL_LUM)*vec3(.985,1.,1.050),take_*dyed_);
}
// 눈 사이로 비치는 땅과 바위. 덜 마른 풀빛은 볏짚으로, 볕 든 벼랑의 미색은 회갈색으로, 먼 벽의 옥색은 청회색으로 돌린다.
vec3 still_ground(vec3 c_,float take_,float metres_){
    float l_=dot(c_,STILL_LUM);
    c_=mix(c_,l_*vec3(1.075,.985,.800),.85*smoothstep(-.01,.09,c_.g-max(c_.r,c_.b)));
    float warm_=c_.r-c_.b;
    // 젖은 길의 갈색은 절반을 남긴다. 흰 골에 하나뿐인 따뜻한 빛이다.
    c_=mix(c_,l_*vec3(.885,.875,.865),take_*smoothstep(.02,.18,warm_)*(1.-.55*smoothstep(.24,.36,warm_)));
    float jade_=smoothstep(.0,.05,c_.g-c_.r)*smoothstep(-.10,.02,c_.g-c_.b);
    return mix(c_,l_*vec3(.930,1.,1.110),smoothstep(60.,200.,metres_)*mix(.55,.85,jade_));
}
// 서리 앉은 마른 풀. 밀짚의 농담은 남기고 빛깔을 은회색으로 반쯤 돌린다.
vec3 still_rime(vec3 c_){
    float l_=dot(c_,STILL_LUM);
    return mix(c_,l_*vec3(.965,.970,.955)+vec3(.085,.090,.100),.70*smoothstep(-.02,.16,max(c_.r,c_.g)-c_.b));
}

// ---- 얼음 --------------------------------------------------------------------
// 물이 섰던 자리를 그대로 굳힌 붓이다. 눈의 흰빛과 바위의 회색 사이에서 옥빛으로 갈려, 걷는 언 개울과 붙을 수
// 없는 빙벽이 멀리서도 읽힌다. 무늬는 모두 물길과 벽의 좌표에 붙어 있다.
const vec3 STILL_WELL = vec3(.225,.440,.640);
const vec3 STILL_ICE = vec3(.470,.715,.865);
const vec3 STILL_GLAZE = vec3(.735,.900,.965);
const vec3 STILL_WHITE = vec3(.978,.994,1.);
vec3 still_ramp(float v_){
    vec3 c_=mix(STILL_WELL,STILL_ICE,smoothstep(.10,.36,v_));
    c_=mix(c_,STILL_GLAZE,smoothstep(.40,.66,v_));
    return mix(c_,STILL_WHITE,smoothstep(.74,.95,v_));
}
#ifdef STILL_LAND
uniform sampler2D ice : hint_default_black,filter_linear,repeat_disable; // R 얼음의 몫, G 물길 가운데에서 옆으로(m), B 물길을 따라(m)
uniform vec4 ice_bounds = vec4(0.,0.,1.,1.);
uniform int rims = 0;   // 빙벽의 가장자리 꼭짓점 수. 0이면 땅이다. 벽의 그물은 UV에 벽 좌표 (u, y)를 싣는다
uniform vec2 rim[32];

// 얼음판. 여러모로 갈라진 조각의 모서리(x)와 조각마다 다른 농담(y). 금은 종이 위에서 굵기가 같고 멀어지면 붓을 거둔다.
vec2 still_plate(vec2 m_,vec2 mx_,vec2 my_,float size_){
    vec2 at_=m_/size_;
    vec2 cell_=floor(at_);
    float first_=9.;
    float second_=9.;
    float own_=.5;
    for(int z_=-1;z_<=1;z_++){
        for(int x_=-1;x_<=1;x_++){
            vec2 g_=cell_+vec2(float(x_),float(z_));
            vec2 h_=ss_hash(g_+71.);
            float r_=distance(at_,g_+.5+.86*(h_-.5));
            if(r_<first_){second_=first_;first_=r_;own_=h_.y;}else if(r_<second_){second_=r_;}
        }
    }
    vec2 step_=(abs(mx_)+abs(my_))/size_;
    float wide_=max(step_.x,step_.y);
    float edge_=(second_-first_)*.5;
    return vec2((1.-smoothstep(.003+.45*wide_,.009+1.25*wide_,edge_))*(1.-smoothstep(.06,.22,wide_)),own_);
}
// 언 개울. 속이 비치는 옥빛 얼음판이고, 조각마다 농담이 다르며 흰 금이 드문드문 지난다. 둑에서는 눈이 붓끝처럼
// 덮어 들어오고, 바람이 쓸다 남긴 눈가루가 비스듬히 눕는다. 둑 밑에는 푸른 그늘이 한 줄 든다.
float still_rink(vec3 at_,vec3 nrm_,float metres_,out vec3 c_,out float bank_){
    vec4 s_=texture(ice,(at_.xz-ice_bounds.xy)/ice_bounds.zw);
    c_=vec3(0.);
    bank_=0.;
    vec2 m_=s_.gb;
    vec2 mx_=dFdx(m_);
    vec2 my_=dFdy(m_);
    if(s_.r<.02)return 0.;
    float wash_=ss_wash(m_,mx_,my_,metres_,3.4);
    float pull_=ss_stroke(m_,mx_,my_,metres_,2.6);
    float slow_=clamp((textureLod(paper,.017*m_+.31,4.).r-.57)*8.,-1.,1.);
    float body_=s_.r+.19*wash_+.08*pull_;
    float cover_=smoothstep(.40,.47,body_)*smoothstep(.55,.80,nrm_.y);
    bank_=smoothstep(.20,.38,body_)*(1.-smoothstep(.42,.60,body_));

    vec2 big_=still_plate(m_,mx_,my_,3.6);
    vec2 small_=still_plate(m_*vec2(1.,.8)+vec2(3.1,7.7),mx_,my_,1.25);
    float deep_=smoothstep(.55,1.,s_.r);
    float v_=.60-.16*deep_+.24*(big_.y-.5)+.13*wash_+.10*pull_;
    c_=mix(vec3(.290,.500,.670),vec3(.465,.695,.845),smoothstep(.12,.42,v_));
    c_=mix(c_,vec3(.690,.855,.935),smoothstep(.46,.74,v_));
    c_=mix(c_,vec3(.880,.960,.985),smoothstep(.80,1.,v_));
    float line_=max(big_.x*smoothstep(-.75,-.15,slow_),.55*small_.x*smoothstep(.10,.60,slow_+.4*wash_));
    c_=mix(c_,vec3(.955,.990,1.),.80*line_);
    // 눈가루
    vec2 lean_=vec2(m_.x*.86+m_.y*.50,m_.y*.86-m_.x*.50);
    float sweep_=ss_stroke(lean_,vec2(mx_.x*.86+mx_.y*.50,mx_.y*.86-mx_.x*.50),vec2(my_.x*.86+my_.y*.50,my_.y*.86-my_.x*.50),metres_,3.2);
    float dust_=smoothstep(.20,.46,.55*sweep_+.45*slow_+.62*(.74-s_.r));
    c_=mix(c_,vec3(.945,.972,.995),.92*dust_);
    c_=mix(c_,c_*vec3(.66,.79,.90),.70*(1.-smoothstep(.46,.60,body_)));
    return cover_;
}
float still_inside(vec2 p_){
    float d_=1e6;
    float s_=-1.;
    int j_=rims-1;
    for(int i_=0;i_<rims;i_++){
        vec2 e_=rim[j_]-rim[i_];
        vec2 w_=p_-rim[i_];
        vec2 b_=w_-e_*clamp(dot(w_,e_)/dot(e_,e_),0.,1.);
        d_=min(d_,dot(b_,b_));
        bvec3 up_=bvec3(p_.y>=rim[i_].y,p_.y<rim[j_].y,e_.x*w_.y>e_.y*w_.x);
        if(all(up_)||!any(up_))s_=-s_;
        j_=i_;
    }
    return s_*sqrt(d_);
}
// 빙벽. 언 물이 턱마다 함께 흘러 굵은 기둥이 되고, 턱 끝에서 크고 작은 고드름으로 끊긴다. 턱의 선은 벽을 따라
// 완만하게 굽고 그 밑은 그늘진 속얼음이다. glaze_: 얼음 둘레까지 푸르게 언 바위의 몫. 붙을 수 없는 면의 넓이와 같다.
const float STILL_TIER = 7.6;
// 멀리서 본 빙벽의 결. 두세 미터 굵기의 획이 벽을 타고 길게 내린다. 종이가 아니라 벽에 맞춘 크기라 한 폭에 대여섯 줄이 선다.
float still_run(vec2 m_,vec2 mx_,vec2 my_,vec2 size_){
    return clamp((textureGrad(paper,ss_nib(m_*size_),ss_nib(mx_*size_),ss_nib(my_*size_)).r-.57)*5.,-1.,1.);
}
float still_fall(vec2 m_,vec3 nrm_,float metres_,out vec3 c_,out float glaze_){
    vec2 mx_=dFdx(m_);
    vec2 my_=dFdy(m_);
    vec2 span_=abs(mx_)+abs(my_);
    float rim_=still_inside(m_);
    float broad_=ss_stroke(m_,mx_,my_,metres_,4.6);
    float pull_=ss_stroke(m_+vec2(3.7,1.9),mx_,my_,metres_,1.7);
    float bend_=clamp((textureLod(paper,vec2(.011,.0065)*m_+.17,5.).r-.57)*8.,-1.,1.);
    float sag_=clamp((textureLod(paper,vec2(.021,.0043)*m_+vec2(.53,.29),4.).r-.57)*7.,-1.,1.);

    float lane_=(m_.x+.42*bend_+.05*broad_)/.74;
    float own_=floor(lane_);
    float x_=fract(lane_)-.5;
    float px_=max(span_.x/.74,.012);
    float fine_=1.-smoothstep(.16,.44,px_);
    float rise_=(m_.y+2.4*sag_)/STILL_TIER;
    // 턱은 벽 앞에 선 사람의 것이다. 멀리서는 같은 간격의 가로줄이 사다리로 읽혀, 턱을 거두고 세로획으로 갈아 준다.
    float afar_=smoothstep(38.,105.,metres_);
    float tier_=(1.-smoothstep(.05,.16,span_.y/STILL_TIER))*(1.-afar_);
    float up_=fract(rise_)*STILL_TIER;   // 제 턱에서 위로
    float down_=STILL_TIER-up_;          // 윗단의 턱에서 아래로
    vec2 pick_=ss_hash(vec2(own_,floor(rise_)+1.));

    float round_=1.-4.*x_*x_;
    float side_=clamp(1.7*dot(normalize(vec2(nrm_.z,-nrm_.x)+vec2(.0001)),SS_SUN.xz),-1.,1.);
    float v_=.56+.21*broad_+.15*pull_+.10*(clamp(dot(nrm_,SS_SUN),-.2,1.)-.3);
    v_+=fine_*(.13*(round_-.62)+.12*side_*x_*2.);
    v_+=afar_*(.27*still_run(m_+vec2(5.,0.),mx_,my_,vec2(.040,.0085))+.15*still_run(m_+vec2(2.3,31.),mx_,my_,vec2(.095,.021)));
    // 턱 밑은 깊고, 그 아래 어깨가 볕을 받아 가장 밝다. 제 턱에 가까울수록 속이 비쳐 옥빛이 돈다.
    v_-=tier_*.40*(1.-smoothstep(.25,2.3,down_));
    v_+=tier_*(.15*smoothstep(1.7,3.1,down_)*(1.-smoothstep(3.6,6.2,down_))-.10*(1.-smoothstep(0.,1.3,up_)));
    if(fine_*tier_>.01){
        float long_=.35+3.3*pick_.x*pick_.x;
        float left_=clamp(1.-down_/long_,0.,1.);
        float half_=(.17+.25*pick_.y)*pow(left_,.50);
        float at_=x_-.22*(pick_.y-.5);
        float spike_=(1.-smoothstep(half_-px_,half_+px_,abs(at_)))*step(.004,left_)*fine_*tier_;
        float lit_=.60+.22*(1.-smoothstep(0.,.75,abs(at_/max(half_,.02)-.35*side_)))+.18*(1.-left_)+.08*pull_;
        v_=mix(v_,lit_,spike_);
    }
    c_=still_ramp(v_);
    // 가장자리의 얼음은 얇다. 기둥 끝마다 뾰족하게 물러나고 그 사이로 언 바위가 드러난다.
    glaze_=smoothstep(-.02,.42,rim_+.16*pull_);
    return smoothstep(0.,.14,rim_-1.05*abs(x_)*(.35+pick_.x)*fine_+.34*broad_-.16);
}
#endif

// 한낮의 볕 식(ss_direct)에 넘기기 전에 두 색을 이 철의 것으로 고친다. 두 색은 부른 자리의 변수에 그대로 남는다.
vec3 still_ray(inout vec3 lit_,inout vec3 dark_,vec3 at_,vec3 nrm_,vec2 uv_,vec3 lens_){
#if defined(STILL_TURF)
    lit_=still_rime(lit_);
    dark_=still_rime(dark_);
#elif defined(STILL_LAND)
    float metres_=length(at_-lens_);
    lit_=still_ground(lit_,.88,metres_);
    dark_=still_ground(dark_,.75,metres_);
    vec3 c_;
    float bank_=0.;
    float glaze_=0.;
    float cover_=rims>0?still_fall(uv_,nrm_,metres_,c_,glaze_):still_rink(at_,nrm_,metres_,c_,bank_);
    vec3 cool_=mix(vec3(1.),vec3(.62,.79,.93),glaze_)*mix(vec3(1.),vec3(.76,.87,.96),bank_);
    lit_*=cool_;
    dark_*=mix(vec3(1.),cool_,.75);
    if(cover_>.003){
        vec4 air_=ss_veil(at_,metres_);
        lit_=mix(lit_,mix(c_,air_.rgb,.86*air_.a),cover_);
        dark_=mix(dark_,mix(c_*vec3(.660,.790,.930)+vec3(.010,.018,.032),air_.rgb,.86*air_.a),cover_);
    }
#else
    lit_=still_pale(lit_,.46);
    dark_=still_pale(dark_,.30);
#endif
    return ss_direct(lit_,dark_)*(STILL_GLOW/SS_GLOW);
}
#endif
