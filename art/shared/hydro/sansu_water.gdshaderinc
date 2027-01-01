// Clear mountain water in sunlight: pale jade over the shoals, jade in the run,
// peacock blue only where it is deep. The brush draws nothing but what moves, long
// dry pulls that run with the current. White water is pure body colour.
// Needs `paper` declared before it. Names end in an underscore, see sansu.
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"

const vec3 SS_FOAM = vec3(.980,.998,.990);
const vec3 SS_BRINK = vec3(.030,.290,.370);
// A trough, in jade and in snow melt. Then the dry grey edge of a silver hair.
const vec3 SS_DEEP = vec3(.025,.535,.640);
const vec3 SS_DEEP_COLD = vec3(.085,.440,.690);
const vec3 SS_SILVER = vec3(.655,.850,.880);

float ss_tide(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*4.1,-1.,1.);
}
// The stream and the curtain meet on one line. Both use the same pigment,
// coverage and brush there, regardless of the two meshes' separate UVs.
// 턱을 넘는 물은 고른 흰 띠가 아니다. 굵은 가닥 몇이 모이고 그 사이로 옥빛 골과 가는 먹이 남으며, 양옆은 가닥째 끊긴다.
// x_: 가운데에서 가로로 잰 거리(m). u_: 그 자리의 가로 -1..1. p_: 옆을 뜯는 붓이 두 그물을 건너 이어지도록 세상의 자리로 읽는다.
vec4 ss_spill(vec3 p_,float x_,float u_,float now_){
    float body_=clamp((textureLod(paper,vec2(x_*.125+.21,.043*now_),2.6).r-.57)*6.5,-1.,1.);
    float hair_=ss_tide(vec2(x_*.40+.37,.29*now_));
    float wash_=clamp((textureLod(paper,p_.xz*.25+vec2(.0,.2*now_),2.).r-.57)*4.1,-1.,1.);
    float gap_=smoothstep(.16,.44,-.72*body_-.50*hair_);
    vec3 c_=mix(SS_SILVER,SS_FOAM,.80+.15*wash_);
    c_=mix(c_,vec3(.430,.745,.835),.62*gap_);
    c_=mix(c_,vec3(.235,.440,.555),.46*smoothstep(.42,.70,-hair_)*smoothstep(-.35,.25,-body_));
    float torn_=clamp((textureLod(paper,p_.xz*.31+p_.y*vec2(.11,.17),2.5).r-.57)*5.5,-1.,1.);
    return vec4(c_,1.-smoothstep(.76,.90,abs(u_)+.13*torn_+.05*hair_));
}
// 물가의 옅은 옥빛, 여울의 청록, 소의 쪽빛. 같은 세 색면을 물속에서도 쓴다.
vec3 ss_water(float depth_,float cold_){
    vec3 light_=mix(vec3(.585,.865,.805),vec3(.740,.894,.940),cold_);
    vec3 jade_=mix(vec3(.234,.704,.716),vec3(.377,.698,.830),cold_);
    vec3 blue_=mix(vec3(.064,.450,.568),vec3(.148,.489,.685),cold_);
    return mix(mix(light_,jade_,smoothstep(.035,.255,depth_)),blue_,smoothstep(.285,.70,depth_));
}

// 소에 닿는 지점의 흰 물은 물속에서 위를 봐도 같은 자리에 남는다.
float ss_bubbles(vec4 pool_,vec3 at_,float wave_){
    vec3 p_=at_-pool_.xyz;
    float reach_=length(p_.xz)/max(.001,pool_.w);
    return (1.-smoothstep(.22,.62,reach_+.12*wave_))*(1.-smoothstep(.75,1.6,abs(p_.y)));
}

vec4 ss_submerged(vec3 at_,float d_,float cold_,bool bed_,float bubbles_){
    float wave_=ss_tide(at_.xz*.11+vec2(.011,.017)*TIME);
    float cross_=ss_tide(at_.xz*.17-vec2(.016,.009)*TIME);
    if(bed_){
        float net_=(1.-smoothstep(.0,.24,abs(wave_+.7*cross_)))*(1.-smoothstep(4.,17.,d_));
        vec3 base_=mix(ss_water(.34,cold_),SS_FOAM,.36*net_);
        return vec4(mix(base_,SS_FOAM,.75*bubbles_),max(1.-.78*exp(-.10*d_),.86*bubbles_));
    }
    float white_=bubbles_*smoothstep(1.2,3.6,d_);
    vec3 sky_=ss_water(.17+.05*wave_,cold_);
    return vec4(mix(sky_,SS_FOAM,.8*white_),max(1.-exp(-(.09+.02*cross_)*d_),.80*white_));
}

// ---- the run of a stream --------------------------------------------------
// Water lies flat, so the page sees it foreshortened and the sheet would blur across
// the split hairs of a stroke. It is read one step sharper here than on a cliff.
float ss_pull(vec2 m_,vec2 dx_,vec2 dy_,vec2 size_,float metres_){
    return ss_mark(ss_nib(m_*size_),ss_nib(dx_*size_),ss_nib(dy_*size_),metres_,.45,1.15);
}
// 은빛 갈필. The sheet of hanji already holds dry strokes with split hairs, pale
// ones and loaded ones. Laid along the current by the same hand that draws the
// cliffs, the pale become silver light on a crest, the loaded the jade of a trough.
// course_: x across and y downstream, about a metre each. metres_: to the eye.
// One long slow pull and one short quick one, each at a single constant pace, so
// nothing is ever sheared apart however long the game has been running.
// Returns x the silver hair, y the trough, z the wet crest that carries the silver.
vec3 ss_galpil(vec2 course_,float now_,float metres_,float rapid_){
    vec2 dx_=dFdx(course_);
    vec2 dy_=dFdy(course_);
    float long_=ss_pull(course_-vec2(0.,.46*now_),dx_,dy_,vec2(.82,1.)/2.1,metres_);
    float short_=ss_pull(course_+vec2(3.,5.3-1.28*now_),dx_,dy_,vec2(1.22,1.)/1.25,metres_);
    float slow_=mix(1.,.70,rapid_);
    float fast_=mix(.55,1.,rapid_);
    float hair_=max(slow_*smoothstep(.50,.74,long_),fast_*smoothstep(.56,.80,short_));
    float sink_=max(slow_*smoothstep(.28,.54,-long_),.8*fast_*smoothstep(.38,.64,-short_));
    float crest_=max(slow_*smoothstep(.20,.50,long_),.8*fast_*smoothstep(.26,.56,short_));
    return vec3(hair_,sink_*(1.-hair_),crest_);
}
// One hand for every stream: the trough, the wet crest over it, the silver last.
// calm_ is 1 beside the walker, where the rings at the ankle are to be read.
vec3 ss_stream(vec3 c_,vec3 hand_,float rapid_,float cold_,float calm_){
    c_=mix(c_,mix(SS_DEEP,SS_DEEP_COLD,cold_),hand_.y*(.68-.50*calm_));
    c_=mix(c_,mix(vec3(.560,.915,.880),vec3(.720,.910,.965),cold_),hand_.z*(.26-.18*calm_));
    return mix(c_,mix(SS_SILVER,SS_FOAM,hand_.x),hand_.x*(.74+.16*rapid_)*(1.-.92*calm_));
}
// 바람결. 바람머리가 지나는 동안에만 수면이 잘게 인다. 물살의 붓은 물길을 따라가고 이 잔물결은 바람을 가로질러 눕는다.
// 곧고 긴 획은 물살과 엇갈려 빗금이 된다. 짧게 휘는 붓점을 몇 군데에만 모은다. 물살이 센 데서는 물살이 먼저다.
// x 하늘이 비치는 등, y 그 앞의 골.
vec2 ss_ruffle(vec2 at_,float now_,float metres_,float rapid_){
    float live_=smoothstep(.36,.84,sw_gust(at_,now_))*(1.-.80*rapid_)*(1.-smoothstep(34.,80.,metres_));
    vec2 m_=vec2(dot(at_,SW_WAY)-.95*now_,dot(at_,SW_SIDE));
    live_*=smoothstep(-.10,.42,ss_tide(m_*vec2(.061,.047)));
    m_.x+=1.10*clamp((textureLod(paper,m_*vec2(.041,.083)+.37,5.).r-.57)*8.,-1.,1.);
    float v_=ss_pull(m_,dFdx(m_),dFdy(m_),vec2(.80,2.),metres_);
    return live_*vec2(smoothstep(.32,.64,v_),smoothstep(.28,.62,-v_));
}
// Seen at a low angle the sheet gives back the bright air above the gorge.
// slant_: height of the eye in the direction of view, 1 straight above.
vec3 ss_gleam(vec3 c_,float slant_){
    float g_=1.-clamp(slant_,0.,1.);
    return mix(c_,vec3(.680,.890,.940),.34*g_*g_*g_*g_*g_);
}
// ---- falling water --------------------------------------------------------
// Where one long pull of the brush touches the sheet and where it is lifted.
float ss_reach(float run_,float pick_){
    return .64*sin(run_*.83+6.2832*pick_)+.36*sin(run_*1.97+17.*pick_);
}
// course_: x across the stream counted in lanes, y metres downstream.
// Returns x a line of bare paper, y a line of ink. In still water the lines are
// long and whole. The dry brush only frays them where the water runs fast.
// Each lane keeps one constant pace and the slow and the fast reading are mixed,
// so the lines are never sheared apart however long the game has been running.
vec2 ss_current(vec2 course_,float now_,float rapid_){
    vec2 at_=vec2(course_.x*.052+.13,course_.y*.043-.019*now_);
    float sway_=clamp((textureLod(paper,at_,5.).r-.57)*8.,-1.,1.);
    float phi_=course_.x+.80*sway_+mix(.04,.60,rapid_)*ss_tide(at_)+.16*sin(course_.y*.71+2.3*sway_);
    float w_=fwidth(phi_);
    float f_=abs(fract(phi_)-.5);
    float lane_=floor(phi_);
    float pick_=fract(sin(lane_*12.9898)*43758.5453);
    float slow_=course_.y-now_*.55*(.75+.5*pick_);
    float fast_=course_.y-now_*2.6*(.75+.5*pick_);
    float dash_=mix(.95*ss_reach(slow_,pick_),
        .42*ss_reach(fast_,pick_)+.70*ss_tide(vec2(lane_*.371+.17,fast_*.081)),rapid_);
    // Even a rapid keeps some of its celadon between two whites.
    float wide_=mix(.032,.160,rapid_)+.045*dash_;
    float white_=(1.-smoothstep(wide_,wide_+.05+1.1*w_,f_))
        *smoothstep(mix(.10,-.28,rapid_),mix(.52,.14,rapid_),dash_);
    // The line of ink lies between two lanes and has a hand of its own.
    float own_=fract(sin(floor(phi_+.5)*78.233)*43758.5453);
    float pace_=.75+.5*own_;
    float lift_=mix(ss_reach(course_.y-now_*.55*pace_+3.1,own_),ss_reach(course_.y-now_*2.6*pace_+3.1,own_),rapid_);
    float nib_=smoothstep(.10,.78,-lift_);
    float dark_=(1.-smoothstep(.004+.026*nib_,.028+.042*nib_+1.1*w_,.5-f_))*smoothstep(0.,.22,nib_);
    float seen_=1.-smoothstep(.22,.62,w_);
    return vec2(white_*mix(mix(.16,.42,rapid_),1.,seen_),dark_*seen_);
}
