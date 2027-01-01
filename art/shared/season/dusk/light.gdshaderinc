// 4스테이지(J–L)의 해질녘. 게임의 붓질과 물감은 그대로 두고 햇빛, 그늘, 공기만 바꾼다.
// C에서 먼저 시험한 tools/woodland/weather/sunset의 식을 본편으로 옮겼다. 그 시험과 다른 것은 셋이다.
//   그늘은 보라가 아니라 남색이다. 해는 J와 L이 열리는 서쪽에 선다. 산 그늘은 짐작하지 않고 vale.gd가
//   실제 지면에서 재어 vale의 A에 적은 높이로 가른다.
//
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 그 다음 줄에서 swap.gdshaderinc를 부르면
// ss_veil과 ss_direct가 아래 식으로 돈다. 한낮의 볕 색과 그늘 색이 다 나온 다음 한 식으로 물들이므로,
// 풀과 땅처럼 한낮에 이어지던 색은 해질녘에도 이어진다. 태양은 그늘 위에 더해지기만 한다.
#ifndef SS_DUSK
#define SS_DUSK
#include "res://art/shared/season/sansu.gdshaderinc"

uniform float brushed = 0.; // 한쪽 비탈이 남김없이 타서 먹(sumi)으로 다시 칠한 맵이면 1. L뿐이다
uniform float smoke = 0.; // 산불의 연기가 노을에 섞인 정도. J는 0, K에서 옅게, L에서 짙다. 하늘과 먼 산도 같은 값을 받는다
// 방위 254도, 고도 30도. dusk.gd의 SUN과 같은 값이다. 늦가을 새재의 해는 256~245도로 진다(docs/autumn/j.md).
const vec3 DUSK_SUN = vec3(-.8325,.5000,.2387);
const vec2 DUSK_WAY = vec2(-.9613,.2756);
const vec3 DUSK_LUM = vec3(.30,.55,.15);

// 1이면 해를 마주 본다. 공기와 얇은 잎이 그쪽에서 금빛으로 뜬다.
float dusk_toward(vec3 way_){
    return pow(clamp(dot(normalize(way_.xz+vec2(.0001)),DUSK_WAY),0.,1.),8.);
}
// 원화 12의 풀밭은 올리브빛이다. 봄의 석록을 제 밝기의 황록으로 돌리되 농담은 그대로 둔다. 땅과 풀잎이
// 같은 식을 쓰므로 둘은 이어진다. 흰 꽃과 밀짚은 녹색이 아니라 거의 움직이지 않는다. ripe_는 마른 붓질의 몫.
vec3 dusk_olive(vec3 c_,float ripe_,float take_){
    return mix(c_,dot(c_,DUSK_LUM)*mix(vec3(.965,1.075,.545),vec3(1.090,1.030,.500),ripe_),take_*smoothstep(-.02,.12,c_.g-c_.r));
}
// 볕. 마른 풀과 바위에는 금빛을 얹고 녹색은 황록으로 남긴다. 땅과 풀잎이 같은 식을 쓴다.
// 낮은 해는 누운 땅을 스칠 뿐이므로 조금 낮춰 둔다. 가장 밝은 금빛은 억새와 잎 가장자리의 몫이다.
vec3 dusk_gild(vec3 c_,float toward_){
    float leaf_=smoothstep(-.02,.14,c_.g-c_.r);
    // 원화의 초지는 노을에도 풀빛이다. 금빛은 마른 풀 쪽에만 남기고 잎 쪽은 노랑으로 넘기지 않는다.
    // 마른 풀도 주황이 아니라 밀짚빛에서 멈춘다.
    vec3 g_=c_*mix(vec3(.985,.895,.740),vec3(.930,.880,.720),leaf_)+mix(vec3(.040,.032,.018),vec3(.032,.020,.014),leaf_);
    return min(g_*(1.+.07*toward_),vec3(1.,.955,.850));
}
// 그늘. 밝은 땅과 바위에는 남색 먹이 앉고 짙은 잎은 제 초록을 지킨다. keep_는 수관에서만 1이다.
vec3 dusk_cool(vec3 c_,float keep_){
    float l_=dot(c_,DUSK_LUM);
    float pale_=smoothstep(.20,.42,l_)*(1.-.75*keep_);
    // 흙길과 마른 풀은 그늘에서 붉게 죽지 않고 푸른 잿빛으로 가라앉아, 짙은 풀 사이의 밝은 줄로 남는다.
    float clay_=smoothstep(.02,.14,c_.r-c_.g)*(1.-keep_);
    vec3 own_=c_*mix(vec3(.94,.92,.95),vec3(.80,.76,.96),pale_)*(1.+.14*clay_);
    // 솔잎의 밑색은 쪽빛이다. 그대로 식히면 남색으로 죽으므로 파랑을 던다.
    own_.b*=1.-.28*keep_*smoothstep(-.02,.09,c_.b-c_.g);
    // 연기가 하늘을 덮은 L에서는 그늘에 내려앉는 빛도 덜 푸르다. 마른 풀이 서리 맞은 듯 뜨지 않게 한다.
    return mix(own_,l_*mix(vec3(.56,.70,1.10),vec3(.67,.705,.970),brushed)+vec3(.016,.022,.052),mix(mix(.16,.44,pale_),.62,clay_));
}
// 암벽의 네 단계. tone_은 게임의 준법이 정한 밝기다.
vec3 dusk_cliff(float tone_,vec3 a_,vec3 b_,vec3 c_,vec3 d_){
    vec3 m_=mix(a_,b_,smoothstep(.10,.38,tone_));
    m_=mix(m_,c_,smoothstep(.36,.64,tone_));
    return mix(m_,d_,smoothstep(.66,.94,tone_));
}
// 하늘 가까운 산. 해 쪽에 선 먼 산은 0에서 1로 노을을 머금고, 해에서 멀어질수록 남빛에 남는다.
float dusk_glow(vec3 at_,float metres_,vec3 lens_){
    float near_=dot(normalize(at_.xz-lens_.xz+vec2(.0001)),DUSK_WAY);
    return smoothstep(.62,.97,near_)*smoothstep(40.,105.,metres_);
}
// 산 그늘. vale의 A는 그 자리에서 해가 비로소 보이는 높이(m)다. 그 아래는 서산 그늘에 잠기고 볕은
// 산의 어깨 위에 남는다. 그림자 지도는 44 m까지이므로 가까이서는 그쪽에 맡기고 그 밖을 이것이 잇는다.
// 그늘의 끝은 자로 그은 호가 아니라 붓이 멎은 자리다. 결은 땅에 붙어 있다.
float dusk_lee(vec3 at_){
    float torn_=clamp((textureLod(paper,at_.xz*.0113+at_.y*vec2(.007,.011),3.).r-.57)*6.,-1.,1.);
    return smoothstep(-3.,3.,at_.y+3.6*torn_-textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.).a);
}
float dusk_open(vec3 at_,float metres_){
    return mix(1.,dusk_lee(at_),smoothstep(26.,42.,metres_));
}
// 해를 마주 보고 먼 절벽을 볼 때, 앞면과 턱은 산이 해를 가린다. 그림자 지도가 닿지 않는 거리라 그대로
// 두면 비스듬한 모서리만 볕을 받아 실선으로 뜬다. look_은 면이 눈을 보는 정도다.
float dusk_behind(vec3 at_,float metres_,vec3 lens_,float look_){
    float against_=smoothstep(.55,.90,dot(normalize(at_.xz-lens_.xz+vec2(.0001)),DUSK_WAY));
    return 1.-against_*smoothstep(36.,50.,metres_)*(1.-smoothstep(.16,.46,look_));
}
// ss_veil과 같은 두께의 공기와 물안개. 먼 산은 남빛으로 연해지고 해 쪽 골에는 살구빛이 고인다.
vec4 dusk_veil(vec3 at_,float metres_,vec3 lens_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float h_=at_.y-g_.r+ss_bank(at_);
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.62*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.26*waist_,.88*waist_,h_))*smoothstep(8.,28.,g_.g);
    float air_=.74*(1.-exp(-max(metres_-26.,0.)/290.));
    air_*=1.-.16*smoothstep(24.,90.,h_);
    float toward_=dusk_toward(at_-lens_);
    vec3 far_=mix(vec3(.355,.430,.640),vec3(.585,.610,.780),smoothstep(120.,620.,metres_));
    far_=mix(far_,vec3(.985,.735,.530),.70*toward_);
    vec3 mist_=mix(vec3(.585,.650,.830),vec3(1.,.815,.600),toward_);
    // 연기 섞인 공기는 푸른 기를 잃고 붉은 잿빛으로 뜬다. 해 쪽은 더 붉다.
    far_=mix(far_,mix(vec3(.560,.500,.590),vec3(.985,.620,.420),toward_),.50*smoke);
    mist_=mix(mist_,mix(vec3(.700,.620,.680),vec3(1.,.720,.490),toward_),.60*smoke);
    float a_=1.-(1.-air_)*(1.-low_);
    return vec4((far_*air_*(1.-low_)+mist_*low_)/max(a_,.0001),a_);
}
// 물. 볕을 받지 않는 재질이라 그림자 지도를 모른다. 한낮의 물빛을 다 그린 다음 여기서 한 번에 물들인다.
// 눕혀 볼수록 하늘을 돌려주므로 해 쪽 물은 살구빛, 돌아선 물은 남빛이 된다. 흰 물살은 가장 밝게 남는다.
vec3 dusk_water(vec3 c_,vec3 at_,vec3 lens_){
    vec3 way_=lens_-at_;
    float metres_=max(length(way_),.01);
    float toward_=dusk_toward(-way_);
    float sheer_=1.-clamp(abs(way_.y)/metres_,0.,1.);
    vec3 own_=mix(c_*vec3(.47,.58,.78)+vec3(.020,.024,.060),c_*vec3(.83,.80,.76)+vec3(.050,.030,.020),.70*dusk_lee(at_));
    vec3 sky_=mix(vec3(.520,.570,.780),vec3(1.,.780,.540),toward_);
    float foam_=smoothstep(.80,.96,min(c_.r,c_.g));
    own_=mix(own_,sky_,(.16+.46*sheer_*sheer_*sheer_)*(1.-.6*foam_));
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return mix(own_,air_.rgb,air_.a);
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

// ---- 불탄 자리 ------------------------------------------------------------------
// burn.gd가 잰 한 장을 땅, 풀, 줄기, 수관이 같이 읽는다. J에는 없으므로 검은 기본값(타지 않음)이다.
uniform sampler2D scorch : hint_default_black,filter_linear,repeat_disable; // R 탄 정도, G 오목한 정도
uniform sampler2D reeds : hint_default_black,filter_linear,repeat_disable;  // R 억새 군락, G 가랑잎이 깔린 벌
uniform vec4 land_frame = vec4(0.,0.,1.,1.); // 맵의 자리와 크기. x, z, 너비, 깊이
uniform vec4 blaze = vec4(0.,1.,-9.,-9.);    // burn.gd의 BLAZE
uniform float parch = 0.;                    // 가뭄에 마른 정도. 성한 풀도 이만큼은 밀짚빛이다
// 남김없이 탄 비탈에 그은 먹. R 농묵, G 옅은 먹, B 그 획에 실린 주홍. 획의 꼴과 마름까지 땅의 낙수선을 따라 미리 그려 두었다(tools/woodland/scroll.py)
uniform sampler2D sumi : hint_default_black,filter_linear_mipmap,repeat_disable;

// 맵 밖의 산에도 같은 불이 이어진다. burn.gd의 heat()와 같은 식이다.
float dusk_blaze(vec3 at_){
    float tongue_=(sin(.043*at_.x+.021*at_.z+.6)+.80*sin(.037*at_.z-.029*at_.x+2.1)
        +.55*sin(.093*at_.x+.071*at_.z)+.35*sin(.19*at_.z-.15*at_.x+.9))/2.7;
    return smoothstep(-.16,.16,mix(blaze.z,blaze.w,smoothstep(blaze.x,blaze.y,at_.y))-tongue_);
}
// x 탄 정도, y 오목한 정도(평지는 .5). 맵 밖은 꼴을 모르므로 평지로 본다. 구역째 탄 L은 맵의 끝에서 멎은 값을 그대로 잇는다.
vec2 dusk_scar(vec3 at_){
    if(blaze.w<-8.)return vec2(0.,.5);
    vec2 uv_=(at_.xz-land_frame.xy)/land_frame.zw;
    vec2 off_=abs(uv_-.5);
    return blaze.x>blaze.y || max(off_.x,off_.y)<.5?textureLod(scorch,uv_,0.).rg:vec2(dusk_blaze(at_),.5);
}
float dusk_burnt(vec3 at_){
    return dusk_scar(at_).x;
}
// 숯. 농담만 남기고 태운다. 결과 먹선은 그대로 읽힌다.
vec3 dusk_coal(float tone_){
    return mix(vec3(.105,.085,.100),vec3(.365,.310,.300),smoothstep(.12,.74,tone_));
}
// 불길이 스쳐 마른 풀과 잎. 붉은 갈색에서 밀짚빛까지.
vec3 dusk_sear(float tone_){
    return mix(vec3(.390,.235,.140),vec3(.950,.775,.455),smoothstep(.14,.82,tone_));
}
// 타 버린 땅의 물감. 볕을 받은 화면 값이다. soot_ 그을음, lay_ 재(둘 다 0을 넘으면 앉는다), tone_ 바탕의 농담,
// seam_ 붉은 흙이 비치는 자리, crumb_ 튄 숯, grain_ 종이의 결. 재는 눈처럼 희지 않은 따뜻한 잿빛이다.
vec3 dusk_ember(float soot_,float lay_,float tone_,float seam_,float crumb_,float grain_,float close_){
    // 바탕은 불에 익은 흙이다. 재는 그 위에 마른 붓으로 쓸려 앉아, 결 사이로 숯과 붉은 흙이 비친다. 재의 끝은 번지지 않고 끊긴다.
    vec3 m_=mix(vec3(.262,.204,.190),vec3(.500,.412,.368),clamp(tone_+.22*grain_,0.,1.));
    m_=mix(m_,mix(vec3(.400,.225,.150),vec3(.730,.500,.310),tone_),
        .82*(1.-smoothstep(.04,.38,abs(lay_-.02)))*smoothstep(-.30,.35,seam_));
    float swept_=lay_+.12*grain_-.16*(1.-tone_);
    m_=mix(m_,mix(vec3(.500,.435,.412),vec3(.748,.690,.632),smoothstep(.14,.80,swept_)),.92*smoothstep(.20,.33,swept_));
    m_=mix(m_,mix(vec3(.225,.176,.180),m_,.30),.80*smoothstep(-.06,.20,soot_+.10*grain_));
    vec3 coal_=mix(vec3(.120,.098,.112),vec3(.240,.200,.205),tone_);
    m_=mix(m_,coal_,.93*smoothstep(.24,.38,soot_));
    return mix(m_,vec3(.120,.098,.112),.80*close_*smoothstep(.52,.60,crumb_));
}
// 그 땅의 그늘. 남색 먹에 잠기되 재와 숯의 농담은 남는다.
vec3 dusk_gloam(vec3 c_){
    return mix(c_*vec3(.440,.420,.520),dot(c_,DUSK_LUM)*vec3(.400,.440,.640),.52)+vec3(.020,.023,.046);
}
// 풀잎. 가문 풀은 밀짚빛으로 마르고, 불이 스친 풀은 붉게, 탄 풀은 밑동부터 숯이 된다. high_: 발치에서 잰 높이.
vec3 dusk_blade(vec3 c_,vec3 at_,float high_){
    vec2 uv_=(at_.xz-land_frame.xy)/land_frame.zw;
    float ripe_=max(textureLod(reeds,uv_,0.).r,parch);
    vec3 m_=dusk_olive(c_,mix(.35,1.,ripe_),.66+.24*ripe_);
    float tone_=dot(m_,DUSK_LUM);
    m_=mix(m_,mix(vec3(.455,.345,.165),vec3(.925,.785,.420),smoothstep(.16,.80,tone_)),.62*ripe_*smoothstep(-.02,.30,high_));
    float b_=dusk_burnt(at_);
    if(b_>.01){
        m_=mix(m_,dusk_sear(tone_+.10),.90*smoothstep(.05,.30,b_));
        m_=mix(m_,mix(dusk_coal(tone_),dusk_sear(tone_),.62*smoothstep(.10,.36,high_)),smoothstep(.38,.68,b_));
    }
    return m_;
}
// 산 나무의 줄기. 불이 지나간 쪽은 밑동이 그을렸다.
vec3 dusk_soot(vec3 c_,vec3 at_,float high_){
    float b_=dusk_burnt(at_);
    return b_>.01?mix(c_,dusk_coal(dot(c_,DUSK_LUM)),.88*smoothstep(.10,.45,b_)*(1.-smoothstep(1.2,4.2,high_-1.4*b_))):c_;
}
// 지은 것. 불이 훑고 지나가 기둥 밑만 그을렸다. 서까래와 기와는 제 빛깔로 남는다.
vec3 dusk_lick(vec3 c_,vec3 at_,float high_){
    float b_=dusk_burnt(at_);
    return b_>.01?mix(c_,dusk_coal(dot(c_,DUSK_LUM)),.74*smoothstep(.10,.45,b_)*(1.-smoothstep(.10,1.15,high_))):c_;
}
// 비탈에 앉은 돌. 재와 그을음이 석청의 푸른빛을 덮는다. 농묵이 지나는 자리의 돌은 그 획에 함께 잠긴다.
vec3 dusk_grime(vec3 c_,vec3 at_){
    float b_=dusk_burnt(at_);
    if(b_<=.01)return c_;
    vec3 m_=mix(vec3(.180,.150,.158),vec3(.770,.705,.655),smoothstep(.08,.82,dot(c_,DUSK_LUM)));
    if(brushed>.5)m_*=1.-.70*smoothstep(.40,.62,textureLod(sumi,(at_.xz-land_frame.xy)/land_frame.zw,0.).r);
    return mix(c_,m_,mix(.88,1.,brushed)*smoothstep(.06,.50,b_));
}
// 산 나무의 잎. 불을 쬔 아래쪽부터 갈색으로 마른다.
vec3 dusk_singe(vec3 c_,vec3 at_,float high_){
    float b_=dusk_burnt(at_);
    return b_>.01?mix(c_,mix(vec3(.285,.130,.085),vec3(.800,.520,.250),smoothstep(.10,.66,dot(c_,DUSK_LUM))),
        .84*smoothstep(.10,.55,b_)*(1.-.80*smoothstep(3.6,7.6,high_-1.2*b_))):c_;
}

// 다 탄 비탈에 선 것은 그늘에서 쪽빛을 띠지 않는다. 돌과 탄 가지가 먹과 재의 빛깔 안에 머문다.
vec3 dusk_ashen(vec3 c_,vec3 at_){
    return brushed>.5?mix(c_,dot(c_,DUSK_LUM)*vec3(1.060,.985,1.030),.85*smoothstep(.05,.45,dusk_burnt(at_))):c_;
}
// 그늘진 수관도 해 쪽 층의 윗가장자리는 넘어온 볕을 조금 머금는다.
vec3 dusk_shadow(vec3 dark_,float keep_,float face_,float edge_,float toward_,float metres_){
    float caught_=edge_*smoothstep(-.25,.25,face_)*(.30+.50*toward_)*(1.-smoothstep(46.,96.,metres_));
    return mix(dusk_cool(dark_,keep_),vec3(.740,.730,.280),.32*keep_*caught_);
}
vec3 dusk_base(vec3 dark_,float keep_,float face_,float edge_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return mix(dusk_ashen(dusk_shadow(dark_,keep_,face_,edge_,dusk_toward(at_-lens_),metres_),at_),air_.rgb,air_.a);
}
vec3 dusk_ray(vec3 lit_,vec3 dark_,float keep_,float face_,float edge_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    float toward_=dusk_toward(at_-lens_);
    vec3 cool_=dusk_ashen(dusk_shadow(dark_,keep_,face_,edge_,toward_,metres_),at_);
    vec3 warm_=mix(cool_,dusk_gild(lit_,toward_),smoothstep(-.12,.36,face_));
    warm_=mix(warm_,max(warm_,vec3(1.,.820,.500)),dusk_rim(face_,edge_,toward_,metres_));
    warm_=mix(cool_,warm_,dusk_open(at_,metres_));
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return dusk_add(mix(warm_,air_.rgb,air_.a),mix(cool_,air_.rgb,air_.a));
}
#endif
